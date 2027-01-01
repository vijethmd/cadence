import 'icon_keys.dart';
import '../core/dates.dart';
import '../core/hlc.dart';
import 'syncable.dart';

/// One logged step toward a goal.
class GoalLog {
  const GoalLog({
    required this.id,
    required this.amount,
    required this.at,
    this.note = '',
    this.source,
  });

  final String id;
  final double amount;
  final DateTime at;
  final String note;

  /// Set when the log was created by completing a linked task occurrence.
  final String? source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'at': at.toUtc().toIso8601String(),
    if (note.isNotEmpty) 'note': note,
    if (source != null) 'source': source,
  };

  factory GoalLog.fromJson(Map<String, dynamic> json) => GoalLog(
    id: json['id'] as String,
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    at:
        DateTime.tryParse(json['at'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    note: json['note'] as String? ?? '',
    source: json['source'] as String?,
  );
}

/// A measurable target with a deadline, e.g. 30,000 steps by 31 January.
class Goal implements Syncable<Goal> {
  const Goal({
    required this.id,
    required this.title,
    required this.target,
    required this.startDate,
    required this.deadline,
    required this.createdAt,
    this.icon = defaultGoalIcon,
    this.unit = '',
    this.logs = const [],
    this.removedLogIds = const {},
    this.remindEveryDays = 1,
    this.remindAtMinutes = 9 * 60,
    this.colorIndex = 0,
    this.achievedAt,
    this.hlc = Hlc.zero,
    this.deleted = false,
  });

  @override
  final String id;
  final String title;

  /// Name of the icon, see `icon_keys.dart`.
  final String icon;
  final double target;
  final String unit;
  final DateTime startDate;
  final DateTime deadline;
  final List<GoalLog> logs;

  /// Tombstones so a log deleted on one device is not resurrected by a merge.
  final Set<String> removedLogIds;

  /// 0 turns reminders off; otherwise remind every N days at [remindAtMinutes].
  final int remindEveryDays;
  final int remindAtMinutes;
  final int colorIndex;
  final DateTime? achievedAt;
  final DateTime createdAt;
  @override
  final Hlc hlc;
  @override
  final bool deleted;

  double get progress {
    var sum = 0.0;
    for (final log in logs) {
      sum += log.amount;
    }
    return sum < 0 ? 0 : sum;
  }

  double get fraction => target <= 0 ? 0 : (progress / target).clamp(0.0, 1.0);
  bool get isAchieved => target > 0 && progress >= target;

  Goal addLog(GoalLog log) => copyWith(logs: [...logs, log]);

  Goal removeLog(String logId) => copyWith(
    logs: [
      for (final l in logs)
        if (l.id != logId) l,
    ],
    removedLogIds: {...removedLogIds, logId},
  );

  Goal removeLogsFrom(String source) {
    var next = this;
    for (final l in logs) {
      if (l.source == source) next = next.removeLog(l.id);
    }
    return next;
  }

  Goal copyWith({
    String? title,
    String? icon,
    double? target,
    String? unit,
    DateTime? startDate,
    DateTime? deadline,
    List<GoalLog>? logs,
    Set<String>? removedLogIds,
    int? remindEveryDays,
    int? remindAtMinutes,
    int? colorIndex,
    Object? achievedAt = unset,
    Hlc? hlc,
    bool? deleted,
  }) => Goal(
    id: id,
    createdAt: createdAt,
    title: title ?? this.title,
    icon: icon ?? this.icon,
    target: target ?? this.target,
    unit: unit ?? this.unit,
    startDate: startDate ?? this.startDate,
    deadline: deadline ?? this.deadline,
    logs: logs ?? this.logs,
    removedLogIds: removedLogIds ?? this.removedLogIds,
    remindEveryDays: remindEveryDays ?? this.remindEveryDays,
    remindAtMinutes: remindAtMinutes ?? this.remindAtMinutes,
    colorIndex: colorIndex ?? this.colorIndex,
    achievedAt: identical(achievedAt, unset)
        ? this.achievedAt
        : achievedAt as DateTime?,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
  );

  @override
  Goal stamped(Hlc hlc, {bool? deleted}) =>
      copyWith(hlc: hlc, deleted: deleted);

  /// Field edits are last-writer-wins; the progress log is a set union, so
  /// progress recorded offline on two devices is never lost.
  @override
  Goal mergeWith(Goal other) {
    final winner = other.hlc > hlc ? other : this;
    final removed = {...removedLogIds, ...other.removedLogIds};
    final byId = <String, GoalLog>{};
    for (final log in [...logs, ...other.logs]) {
      if (!removed.contains(log.id)) byId[log.id] = log;
    }
    final merged = byId.values.toList()
      ..sort((a, b) {
        final c = a.at.compareTo(b.at);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return winner.copyWith(logs: merged, removedLogIds: removed);
  }

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'icon': icon,
    'target': target,
    'unit': unit,
    'start': dayKey(startDate),
    'deadline': dayKey(deadline),
    'logs': [for (final l in logs) l.toJson()],
    if (removedLogIds.isNotEmpty) 'removed': removedLogIds.toList()..sort(),
    'every': remindEveryDays,
    'at': remindAtMinutes,
    if (colorIndex != 0) 'color': colorIndex,
    if (achievedAt != null) 'achieved': achievedAt!.toUtc().toIso8601String(),
    'created': createdAt.toUtc().toIso8601String(),
    'hlc': hlc.toString(),
    if (deleted) 'deleted': true,
  };

  factory Goal.fromJson(Map<String, dynamic> json) {
    final created =
        DateTime.tryParse(json['created'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return Goal(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      icon: readIconKey(json, defaultGoalIcon),
      target: (json['target'] as num?)?.toDouble() ?? 0,
      unit: json['unit'] as String? ?? '',
      startDate: parseDayKey(json['start'] as String?) ?? dateOnly(created),
      deadline: parseDayKey(json['deadline'] as String?) ?? dateOnly(created),
      logs: [
        for (final l in json['logs'] as List? ?? const [])
          GoalLog.fromJson((l as Map).cast<String, dynamic>()),
      ],
      removedLogIds: {...(json['removed'] as List? ?? const []).cast<String>()},
      remindEveryDays: (json['every'] as num?)?.toInt() ?? 1,
      remindAtMinutes: (json['at'] as num?)?.toInt() ?? 9 * 60,
      colorIndex: (json['color'] as num?)?.toInt() ?? 0,
      achievedAt: DateTime.tryParse(
        json['achieved'] as String? ?? '',
      )?.toLocal(),
      createdAt: created,
      hlc: Hlc.parse(json['hlc'] as String?),
      deleted: json['deleted'] == true,
    );
  }
}
