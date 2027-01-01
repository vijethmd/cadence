import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../../domain/place.dart';
import '../../domain/task.dart';
import 'reminder.dart';

/// Hour used for reminders on all-day tasks.
const allDayReminderMinutes = 9 * 60;

/// Works out every time-based reminder due after [now].
///
/// Pure and deterministic, so the whole schedule can simply be recomputed
/// and replaced whenever data changes. Operating systems cap how many
/// notifications an app may have pending (64 on iOS), hence [limit]; the
/// schedule is rebuilt each time the app opens, so the window rolls forward.
List<Reminder> planReminders({
  required Iterable<Task> tasks,
  required Iterable<Goal> goals,
  required DateTime now,
  Iterable<Place> places = const [],
  int horizonDays = 30,
  int limit = 48,
}) {
  final today = dateOnly(now);
  final placeNames = {for (final p in places) p.id: p.name};
  final out = <Reminder>[];

  for (final task in tasks) {
    final lead = task.reminderMinutes;
    if (task.deleted || lead == null || task.date == null) continue;
    for (var i = 0; i <= horizonDays; i++) {
      final day = addDays(today, i);
      if (!task.occursOn(day)) continue;
      if (task.statusOn(day) != TaskStatus.pending) continue;
      final start = atMinutes(day, task.startMinutes ?? allDayReminderMinutes);
      final when = start.subtract(Duration(minutes: lead));
      if (!when.isAfter(now)) continue;
      out.add(
        Reminder(
          key: 'task:${task.id}@${dayKey(day)}',
          title: task.title,
          body: _taskBody(task, lead, placeNames[task.placeId]),
          when: when,
        ),
      );
    }
  }

  for (final goal in goals) {
    for (final day in goalReminderDays(
      goal,
      today,
      addDays(today, horizonDays),
    )) {
      final when = atMinutes(day, goal.remindAtMinutes);
      if (!when.isAfter(now)) continue;
      out.add(
        Reminder(
          key: 'goal:${goal.id}@${dayKey(day)}',
          title: '${goal.emoji} ${goal.title}',
          body: GoalPace(goal, day).reminderBody,
          when: when,
        ),
      );
    }
  }

  out.sort((a, b) {
    final c = a.when.compareTo(b.when);
    return c != 0 ? c : a.key.compareTo(b.key);
  });
  return out.length > limit ? out.sublist(0, limit) : out;
}

String _taskBody(Task task, int lead, String? placeName) {
  final parts = <String>[];
  final start = task.startMinutes;
  if (start == null) {
    parts.add(lead >= 24 * 60 ? 'Tomorrow' : 'Today');
  } else if (lead == 0) {
    parts.add('Now · ${formatMinutes(start)}');
  } else {
    parts.add('In ${_leadLabel(lead)} · ${formatMinutes(start)}');
  }
  if (placeName != null) parts.add(placeName);
  return parts.join(' · ');
}

String _leadLabel(int minutes) {
  if (minutes % (24 * 60) == 0) {
    final d = minutes ~/ (24 * 60);
    return d == 1 ? '1 day' : '$d days';
  }
  if (minutes % 60 == 0) {
    final h = minutes ~/ 60;
    return h == 1 ? '1 hour' : '$h hours';
  }
  return '$minutes minutes';
}

/// Lead time given to a new timed task unless the user picks another.
const defaultReminderLead = 10;

/// Choices offered in the editor.
const reminderLeadOptions = <int?, String>{
  null: 'No reminder',
  0: 'At start time',
  5: '5 minutes before',
  10: '10 minutes before',
  30: '30 minutes before',
  60: '1 hour before',
  1440: '1 day before',
};
