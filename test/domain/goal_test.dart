import 'dart:convert';

import 'package:cadence/core/hlc.dart';
import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/goal_pace.dart';
import 'package:flutter_test/flutter_test.dart';

Goal steps({List<GoalLog> logs = const [], int every = 1}) => Goal(
  id: 'g',
  title: 'Walk 30,000 steps',
  target: 30000,
  unit: 'steps',
  startDate: DateTime(2027, 1, 1),
  deadline: DateTime(2027, 1, 31),
  createdAt: DateTime(2027, 1, 1),
  logs: logs,
  remindEveryDays: every,
);

GoalLog log(String id, double amount, [int day = 1]) =>
    GoalLog(id: id, amount: amount, at: DateTime(2027, 1, day, 12));

void main() {
  test('progress sums the log and is achieved at the target', () {
    final g = steps(logs: [log('a', 12000), log('b', 6400)]);
    expect(g.progress, 18400);
    expect(g.isAchieved, isFalse);
    expect(g.addLog(log('c', 11600)).isAchieved, isTrue);
    expect(g.fraction, closeTo(0.6133, 0.001));
  });

  group('pace', () {
    test('reports days left and the daily rate needed', () {
      final pace = GoalPace(
        steps(logs: [log('a', 18400)]),
        DateTime(2027, 1, 19),
      );
      expect(pace.daysLeft, 12);
      expect(pace.remaining, 11600);
      // 13 usable days, counting today.
      expect(pace.perDay, closeTo(892.3, 0.1));
      expect(
        pace.reminderBody,
        '12 days left · 18,400 of 30,000 steps · 893 steps a day to finish on time',
      );
    });

    test('labels the deadline day and overdue goals', () {
      expect(
        GoalPace(steps(), DateTime(2027, 1, 31)).daysLeftLabel,
        'Due today',
      );
      expect(
        GoalPace(steps(), DateTime(2027, 1, 30)).daysLeftLabel,
        '1 day left',
      );
      final late = GoalPace(steps(), DateTime(2027, 2, 2));
      expect(late.daysLeftLabel, '2 days overdue');
      expect(late.status, PaceStatus.overdue);
    });

    test('status compares progress with a steady pace', () {
      final day16 = DateTime(2027, 1, 16);
      expect(
        GoalPace(steps(logs: [log('a', 15000)]), day16).status,
        PaceStatus.onTrack,
      );
      expect(
        GoalPace(steps(logs: [log('a', 5000)]), day16).status,
        PaceStatus.behind,
      );
      expect(
        GoalPace(steps(logs: [log('a', 30000)]), day16).status,
        PaceStatus.achieved,
      );
    });
  });

  group('reminder days', () {
    test('every day covers each day up to the deadline', () {
      final days = goalReminderDays(
        steps(),
        DateTime(2027, 1, 29),
        DateTime(2027, 2, 10),
      );
      expect(days, [
        DateTime(2027, 1, 29),
        DateTime(2027, 1, 30),
        DateTime(2027, 1, 31),
      ]);
    });

    test('every N days is anchored so the last lands on the deadline', () {
      final days = goalReminderDays(
        steps(every: 7),
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 31),
      );
      expect(days.last, DateTime(2027, 1, 31));
      expect(days.map((d) => d.day), [3, 10, 17, 24, 31]);
    });

    test('none when off or already achieved', () {
      final from = DateTime(2027, 1, 1), to = DateTime(2027, 1, 31);
      expect(goalReminderDays(steps(every: 0), from, to), isEmpty);
      expect(
        goalReminderDays(steps(logs: [log('a', 30000)]), from, to),
        isEmpty,
      );
    });
  });

  group('merge', () {
    test('progress logged offline on two devices adds up', () {
      final base = steps(
        logs: [log('a', 1000)],
      ).copyWith(hlc: const Hlc(1, 0, 'a'));
      final phone = base
          .addLog(log('p', 500, 2))
          .copyWith(hlc: const Hlc(10, 0, 'p'));
      final laptop = base
          .addLog(log('l', 700, 3))
          .copyWith(hlc: const Hlc(20, 0, 'l'));
      final a = phone.mergeWith(laptop), b = laptop.mergeWith(phone);
      expect(a.progress, 2200);
      expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
    });

    test('a removed entry stays removed after merging with a stale copy', () {
      final stale = steps(
        logs: [log('a', 1000), log('b', 500)],
      ).copyWith(hlc: const Hlc(1, 0, 'a'));
      final edited = stale.removeLog('b').copyWith(hlc: const Hlc(5, 0, 'b'));
      expect(edited.mergeWith(stale).progress, 1000);
      expect(stale.mergeWith(edited).progress, 1000);
    });
  });

  test('survives a JSON round trip', () {
    final original = steps(logs: [log('a', 1200.5)])
        .removeLog('zzz')
        .copyWith(
          achievedAt: DateTime.utc(2027, 1, 20).toLocal(),
          colorIndex: 2,
          hlc: const Hlc(9, 1, 'd'),
        );
    final copy = Goal.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    expect(jsonEncode(copy.toJson()), jsonEncode(original.toJson()));
  });
}
