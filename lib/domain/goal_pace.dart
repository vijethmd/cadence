import '../core/dates.dart';
import 'goal.dart';

enum PaceStatus { achieved, onTrack, behind, overdue }

/// Where a goal stands on a given day: time left, what is left to do, and the
/// daily rate needed to finish on time.
class GoalPace {
  GoalPace(Goal goal, DateTime onDay)
    : daysLeft = daysBetween(dateOnly(onDay), goal.deadline),
      remaining = (goal.target - goal.progress)
          .clamp(0, double.infinity)
          .toDouble(),
      _goal = goal,
      _day = dateOnly(onDay);

  final Goal _goal;
  final DateTime _day;

  /// Whole days until the deadline; 0 on the deadline day, negative after it.
  final int daysLeft;
  final double remaining;

  /// Days that can still be used, counting today.
  int get workingDays => daysLeft < 0 ? 0 : daysLeft + 1;

  double get perDay => workingDays == 0 ? remaining : remaining / workingDays;

  /// Progress a steady pace would have reached by the end of today.
  double get expected {
    final total = daysBetween(_goal.startDate, _goal.deadline) + 1;
    if (total <= 0) return _goal.target;
    final elapsed = (daysBetween(_goal.startDate, _day) + 1).clamp(0, total);
    return _goal.target * elapsed / total;
  }

  PaceStatus get status {
    if (_goal.isAchieved) return PaceStatus.achieved;
    if (daysLeft < 0) return PaceStatus.overdue;
    // A day's worth of slack keeps "behind" from flickering on before the
    // user has had a chance to log today.
    final total = daysBetween(_goal.startDate, _goal.deadline) + 1;
    final slack = total > 0 ? _goal.target / total : 0;
    return _goal.progress + slack >= expected
        ? PaceStatus.onTrack
        : PaceStatus.behind;
  }

  String get daysLeftLabel {
    if (_goal.isAchieved) return 'Achieved';
    if (daysLeft < 0) {
      final n = -daysLeft;
      return '$n day${n == 1 ? '' : 's'} overdue';
    }
    if (daysLeft == 0) return 'Due today';
    if (daysLeft == 1) return '1 day left';
    return '$daysLeft days left';
  }

  String get unitSuffix => _goal.unit.isEmpty ? '' : ' ${_goal.unit}';

  String get progressLabel =>
      '${formatNumber(_goal.progress)} of ${formatNumber(_goal.target)}$unitSuffix';

  String get paceLabel {
    if (_goal.isAchieved) return 'Done';
    if (daysLeft < 0) return '${formatNumber(remaining)}$unitSuffix to go';
    return '${formatNumber(_roundUp(perDay))}$unitSuffix a day to finish on time';
  }

  /// Notification body, e.g. "12 days left · 18,400 of 30,000 steps · 967
  /// steps a day to finish on time".
  String get reminderBody {
    if (_goal.isAchieved) return 'You reached this goal. Nice work.';
    return '$daysLeftLabel · $progressLabel · $paceLabel';
  }

  static double _roundUp(double v) => v >= 10 ? v.ceilToDouble() : v;
}

/// Days within [from]..[to] on which a goal's reminder fires.
///
/// Reminders are anchored to the deadline, so the last one always lands on
/// the deadline day itself.
List<DateTime> goalReminderDays(Goal goal, DateTime from, DateTime to) {
  if (goal.remindEveryDays <= 0 || goal.isAchieved || goal.deleted) {
    return const [];
  }
  final start = dateOnly(from).isBefore(goal.startDate)
      ? goal.startDate
      : dateOnly(from);
  final end = dateOnly(to).isAfter(goal.deadline)
      ? goal.deadline
      : dateOnly(to);
  final days = <DateTime>[];
  for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
    if (daysBetween(d, goal.deadline) % goal.remindEveryDays == 0) days.add(d);
  }
  return days;
}
