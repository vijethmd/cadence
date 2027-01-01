import '../core/dates.dart';
import '../core/hlc.dart';
import 'syncable.dart';

enum TaskStatus { pending, done, skipped }

enum RepeatRule { none, daily, weekdays, weekly, monthly }

enum PlaceTrigger { arrive, leave }

extension RepeatRuleLabel on RepeatRule {
  String get label => switch (this) {
    RepeatRule.none => 'Does not repeat',
    RepeatRule.daily => 'Every day',
    RepeatRule.weekdays => 'Every weekday',
    RepeatRule.weekly => 'Every week',
    RepeatRule.monthly => 'Every month',
  };
}

/// The done/skipped state of one occurrence, stamped so that marks made on
/// different devices merge per day instead of overwriting each other.
class Mark {
  const Mark(this.status, this.hlc);

  final TaskStatus status;
  final Hlc hlc;

  Map<String, dynamic> toJson() => {'s': status.name, 't': hlc.toString()};

  factory Mark.fromJson(Map<String, dynamic> json) => Mark(
    TaskStatus.values.asNameMap()[json['s']] ?? TaskStatus.pending,
    Hlc.parse(json['t'] as String?),
  );
}

/// An event or to-do. With a [date] it lives on the calendar; without one it
/// is an "anytime" task, which is what place-based reminders usually are.
class Task implements Syncable<Task> {
  const Task({
    required this.id,
    required this.title,
    required this.createdAt,
    this.notes = '',
    this.date,
    this.startMinutes,
    this.durationMinutes,
    this.repeat = RepeatRule.none,
    this.repeatUntil,
    this.reminderMinutes,
    this.placeId,
    this.placeTrigger = PlaceTrigger.arrive,
    this.colorIndex = 0,
    this.goalId,
    this.goalAmount,
    this.marks = const {},
    this.hlc = Hlc.zero,
    this.deleted = false,
  });

  static const anytimeKey = 'anytime';

  @override
  final String id;
  final String title;
  final String notes;

  /// Local calendar day, or null for an anytime task.
  final DateTime? date;

  /// Minutes after midnight; null means all day.
  final int? startMinutes;
  final int? durationMinutes;
  final RepeatRule repeat;
  final DateTime? repeatUntil;

  /// Minutes before the start to notify; null means no time reminder.
  final int? reminderMinutes;

  final String? placeId;
  final PlaceTrigger placeTrigger;
  final int colorIndex;

  /// Completing this task adds [goalAmount] to the linked goal.
  final String? goalId;
  final double? goalAmount;

  final Map<String, Mark> marks;
  final DateTime createdAt;
  @override
  final Hlc hlc;
  @override
  final bool deleted;

  bool get isAnytime => date == null;
  bool get isRecurring => repeat != RepeatRule.none && date != null;
  bool get hasPlace => placeId != null;

  bool occursOn(DateTime day) {
    final start = date;
    if (start == null) return false;
    final d = dateOnly(day);
    if (repeat == RepeatRule.none) return sameDay(start, d);
    if (d.isBefore(start)) return false;
    final until = repeatUntil;
    if (until != null && d.isAfter(until)) return false;
    switch (repeat) {
      case RepeatRule.none:
        return false;
      case RepeatRule.daily:
        return true;
      case RepeatRule.weekdays:
        return d.weekday <= DateTime.friday;
      case RepeatRule.weekly:
        return d.weekday == start.weekday;
      case RepeatRule.monthly:
        final lastDay = DateTime(d.year, d.month + 1, 0).day;
        return d.day == (start.day > lastDay ? lastDay : start.day);
    }
  }

  String markKey(DateTime? day) =>
      isAnytime || day == null ? anytimeKey : dayKey(day);

  TaskStatus statusOn(DateTime? day) =>
      marks[markKey(day)]?.status ?? TaskStatus.pending;

  Task withMark(DateTime? day, TaskStatus status, Hlc stamp) =>
      copyWith(marks: {...marks, markKey(day): Mark(status, stamp)});

  /// Consecutive completed occurrences ending at [today] (or the occurrence
  /// before it, so a habit not yet done today keeps its streak).
  int streak(DateTime today) {
    if (!isRecurring) return 0;
    var count = 0;
    var day = dateOnly(today);
    var first = true;
    for (var guard = 0; guard < 800 && !day.isBefore(date!); guard++) {
      if (occursOn(day)) {
        final status = statusOn(day);
        if (status == TaskStatus.done) {
          count++;
        } else if (!(first && status == TaskStatus.pending)) {
          break;
        }
        first = false;
      }
      day = addDays(day, -1);
    }
    return count;
  }

  Task copyWith({
    String? title,
    String? notes,
    Object? date = unset,
    Object? startMinutes = unset,
    Object? durationMinutes = unset,
    RepeatRule? repeat,
    Object? repeatUntil = unset,
    Object? reminderMinutes = unset,
    Object? placeId = unset,
    PlaceTrigger? placeTrigger,
    int? colorIndex,
    Object? goalId = unset,
    Object? goalAmount = unset,
    Map<String, Mark>? marks,
    Hlc? hlc,
    bool? deleted,
  }) => Task(
    id: id,
    createdAt: createdAt,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    date: identical(date, unset) ? this.date : date as DateTime?,
    startMinutes: identical(startMinutes, unset)
        ? this.startMinutes
        : startMinutes as int?,
    durationMinutes: identical(durationMinutes, unset)
        ? this.durationMinutes
        : durationMinutes as int?,
    repeat: repeat ?? this.repeat,
    repeatUntil: identical(repeatUntil, unset)
        ? this.repeatUntil
        : repeatUntil as DateTime?,
    reminderMinutes: identical(reminderMinutes, unset)
        ? this.reminderMinutes
        : reminderMinutes as int?,
    placeId: identical(placeId, unset) ? this.placeId : placeId as String?,
    placeTrigger: placeTrigger ?? this.placeTrigger,
    colorIndex: colorIndex ?? this.colorIndex,
    goalId: identical(goalId, unset) ? this.goalId : goalId as String?,
    goalAmount: identical(goalAmount, unset)
        ? this.goalAmount
        : goalAmount as double?,
    marks: marks ?? this.marks,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
  );

  @override
  Task stamped(Hlc hlc, {bool? deleted}) =>
      copyWith(hlc: hlc, deleted: deleted);

  @override
  Task mergeWith(Task other) {
    final winner = other.hlc > hlc ? other : this;
    final merged = <String, Mark>{...marks};
    other.marks.forEach((key, mark) {
      final mine = merged[key];
      if (mine == null || mark.hlc > mine.hlc) merged[key] = mark;
    });
    return winner.copyWith(marks: merged);
  }

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (notes.isNotEmpty) 'notes': notes,
    if (date != null) 'date': dayKey(date!),
    if (startMinutes != null) 'start': startMinutes,
    if (durationMinutes != null) 'duration': durationMinutes,
    if (repeat != RepeatRule.none) 'repeat': repeat.name,
    if (repeatUntil != null) 'until': dayKey(repeatUntil!),
    if (reminderMinutes != null) 'remind': reminderMinutes,
    if (placeId != null) 'place': placeId,
    if (placeId != null) 'trigger': placeTrigger.name,
    if (colorIndex != 0) 'color': colorIndex,
    if (goalId != null) 'goal': goalId,
    if (goalAmount != null) 'goalAmount': goalAmount,
    if (marks.isNotEmpty)
      'marks': {
        for (final key in marks.keys.toList()..sort())
          key: marks[key]!.toJson(),
      },
    'created': createdAt.toUtc().toIso8601String(),
    'hlc': hlc.toString(),
    if (deleted) 'deleted': true,
  };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    date: parseDayKey(json['date'] as String?),
    startMinutes: (json['start'] as num?)?.toInt(),
    durationMinutes: (json['duration'] as num?)?.toInt(),
    repeat: RepeatRule.values.asNameMap()[json['repeat']] ?? RepeatRule.none,
    repeatUntil: parseDayKey(json['until'] as String?),
    reminderMinutes: (json['remind'] as num?)?.toInt(),
    placeId: json['place'] as String?,
    placeTrigger:
        PlaceTrigger.values.asNameMap()[json['trigger']] ?? PlaceTrigger.arrive,
    colorIndex: (json['color'] as num?)?.toInt() ?? 0,
    goalId: json['goal'] as String?,
    goalAmount: (json['goalAmount'] as num?)?.toDouble(),
    marks: {
      for (final e
          in (json['marks'] as Map? ?? const {})
              .cast<String, dynamic>()
              .entries)
        e.key: Mark.fromJson((e.value as Map).cast<String, dynamic>()),
    },
    createdAt:
        DateTime.tryParse(json['created'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    hlc: Hlc.parse(json['hlc'] as String?),
    deleted: json['deleted'] == true,
  );
}

/// One concrete appearance of a task on a day (or in the anytime list).
class Occurrence {
  const Occurrence(this.task, this.day);

  final Task task;
  final DateTime? day;

  TaskStatus get status => task.statusOn(day);
  bool get isDone => status == TaskStatus.done;
  bool get isPending => status == TaskStatus.pending;

  DateTime? get start => day == null || task.startMinutes == null
      ? null
      : atMinutes(day!, task.startMinutes!);

  String get key => '${task.id}@${task.markKey(day)}';
}

/// Tasks that fall on [day], timed ones first in start order, then all-day.
List<Occurrence> occurrencesOn(Iterable<Task> tasks, DateTime day) {
  final list = [
    for (final t in tasks)
      if (!t.deleted && t.occursOn(day)) Occurrence(t, dateOnly(day)),
  ];
  list.sort(compareOccurrences);
  return list;
}

int compareOccurrences(Occurrence a, Occurrence b) {
  final sa = a.task.startMinutes, sb = b.task.startMinutes;
  if (sa != null && sb != null && sa != sb) return sa.compareTo(sb);
  if (sa != null && sb == null) return -1;
  if (sa == null && sb != null) return 1;
  return a.task.createdAt.compareTo(b.task.createdAt);
}

/// One-off tasks from before [today] that were never marked.
List<Occurrence> overdueOccurrences(Iterable<Task> tasks, DateTime today) {
  final t0 = dateOnly(today);
  final list = [
    for (final t in tasks)
      if (!t.deleted &&
          t.date != null &&
          t.repeat == RepeatRule.none &&
          t.date!.isBefore(t0) &&
          t.statusOn(t.date) == TaskStatus.pending)
        Occurrence(t, t.date),
  ];
  list.sort((a, b) => a.day!.compareTo(b.day!));
  return list;
}

List<Occurrence> anytimeOccurrences(Iterable<Task> tasks) {
  final list = [
    for (final t in tasks)
      if (!t.deleted && t.isAnytime) Occurrence(t, null),
  ];
  list.sort((a, b) => a.task.createdAt.compareTo(b.task.createdAt));
  return list;
}
