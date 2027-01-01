import 'dart:convert';

import 'package:cadence/core/hlc.dart';
import 'package:cadence/domain/task.dart';
import 'package:flutter_test/flutter_test.dart';

Task task({
  DateTime? date,
  RepeatRule repeat = RepeatRule.none,
  DateTime? until,
  int? start,
}) => Task(
  id: 't',
  title: 'Test',
  createdAt: DateTime(2027),
  date: date,
  repeat: repeat,
  repeatUntil: until,
  startMinutes: start,
);

void main() {
  group('occursOn', () {
    test('a one-off task occurs only on its day', () {
      final t = task(date: DateTime(2027, 1, 10));
      expect(t.occursOn(DateTime(2027, 1, 10, 15)), isTrue);
      expect(t.occursOn(DateTime(2027, 1, 11)), isFalse);
    });

    test('an anytime task never lands on the calendar', () {
      expect(task().occursOn(DateTime(2027, 1, 10)), isFalse);
    });

    test('daily repeats from the start date until the end date', () {
      final t = task(
        date: DateTime(2027, 1, 10),
        repeat: RepeatRule.daily,
        until: DateTime(2027, 1, 12),
      );
      expect(t.occursOn(DateTime(2027, 1, 9)), isFalse);
      expect(t.occursOn(DateTime(2027, 1, 12)), isTrue);
      expect(t.occursOn(DateTime(2027, 1, 13)), isFalse);
    });

    test('weekdays skips the weekend', () {
      // 4 Jan 2027 is a Monday.
      final t = task(date: DateTime(2027, 1, 4), repeat: RepeatRule.weekdays);
      expect(t.occursOn(DateTime(2027, 1, 8)), isTrue);
      expect(t.occursOn(DateTime(2027, 1, 9)), isFalse);
      expect(t.occursOn(DateTime(2027, 1, 10)), isFalse);
      expect(t.occursOn(DateTime(2027, 1, 11)), isTrue);
    });

    test('weekly keeps the weekday', () {
      final t = task(date: DateTime(2027, 1, 4), repeat: RepeatRule.weekly);
      expect(t.occursOn(DateTime(2027, 1, 11)), isTrue);
      expect(t.occursOn(DateTime(2027, 1, 12)), isFalse);
    });

    test('monthly on the 31st falls back to the last day of short months', () {
      final t = task(date: DateTime(2027, 1, 31), repeat: RepeatRule.monthly);
      expect(t.occursOn(DateTime(2027, 2, 28)), isTrue);
      expect(t.occursOn(DateTime(2027, 2, 27)), isFalse);
      expect(t.occursOn(DateTime(2027, 3, 31)), isTrue);
      expect(t.occursOn(DateTime(2027, 4, 30)), isTrue);
    });
  });

  group('status', () {
    test('recurring tasks track each day separately', () {
      var t = task(date: DateTime(2027, 1, 1), repeat: RepeatRule.daily);
      t = t.withMark(
        DateTime(2027, 1, 2),
        TaskStatus.done,
        const Hlc(1, 0, 'a'),
      );
      expect(t.statusOn(DateTime(2027, 1, 2)), TaskStatus.done);
      expect(t.statusOn(DateTime(2027, 1, 3)), TaskStatus.pending);
    });

    test('streak counts back from today and forgives an unfinished today', () {
      var t = task(date: DateTime(2027, 1, 1), repeat: RepeatRule.daily);
      for (final d in [1, 2, 3]) {
        t = t.withMark(DateTime(2027, 1, d), TaskStatus.done, Hlc(d, 0, 'a'));
      }
      expect(t.streak(DateTime(2027, 1, 3)), 3);
      expect(t.streak(DateTime(2027, 1, 4)), 3, reason: 'today still open');
      expect(t.streak(DateTime(2027, 1, 5)), 0, reason: 'missed the 4th');
    });
  });

  group('merge', () {
    test('marks made on different days on two devices are both kept', () {
      final base = task(
        date: DateTime(2027, 1, 1),
        repeat: RepeatRule.daily,
      ).copyWith(hlc: const Hlc(1, 0, 'a'));
      final phone = base
          .withMark(
            DateTime(2027, 1, 1),
            TaskStatus.done,
            const Hlc(10, 0, 'p'),
          )
          .copyWith(hlc: const Hlc(10, 0, 'p'));
      final laptop = base
          .withMark(
            DateTime(2027, 1, 2),
            TaskStatus.skipped,
            const Hlc(20, 0, 'l'),
          )
          .copyWith(title: 'Renamed', hlc: const Hlc(20, 0, 'l'));

      final a = phone.mergeWith(laptop);
      final b = laptop.mergeWith(phone);
      expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
      expect(a.title, 'Renamed');
      expect(a.statusOn(DateTime(2027, 1, 1)), TaskStatus.done);
      expect(a.statusOn(DateTime(2027, 1, 2)), TaskStatus.skipped);
    });

    test('the later mark for the same day wins', () {
      final base = task(date: DateTime(2027, 1, 1));
      final done = base.withMark(
        base.date,
        TaskStatus.done,
        const Hlc(10, 0, 'a'),
      );
      final undone = base.withMark(
        base.date,
        TaskStatus.pending,
        const Hlc(20, 0, 'b'),
      );
      expect(done.mergeWith(undone).statusOn(base.date), TaskStatus.pending);
      expect(undone.mergeWith(done).statusOn(base.date), TaskStatus.pending);
    });
  });

  test('survives a JSON round trip', () {
    final original = Task(
      id: 'x',
      title: 'Gym',
      notes: 'Leg day',
      createdAt: DateTime.utc(2027, 1, 1, 8).toLocal(),
      date: DateTime(2027, 1, 5),
      startMinutes: 18 * 60,
      durationMinutes: 45,
      repeat: RepeatRule.weekly,
      repeatUntil: DateTime(2027, 6, 1),
      reminderMinutes: 10,
      placeId: 'p1',
      placeTrigger: PlaceTrigger.leave,
      colorIndex: 3,
      goalId: 'g1',
      goalAmount: 2.5,
      hlc: const Hlc(123, 4, 'dev'),
    ).withMark(DateTime(2027, 1, 5), TaskStatus.done, const Hlc(200, 0, 'dev'));
    final copy = Task.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    expect(jsonEncode(copy.toJson()), jsonEncode(original.toJson()));
    expect(copy.placeTrigger, PlaceTrigger.leave);
    expect(copy.statusOn(DateTime(2027, 1, 5)), TaskStatus.done);
  });

  group('lists', () {
    test('occurrences sort timed first by start, then all-day', () {
      final tasks = [
        Task(
          id: 'a',
          title: 'All day',
          createdAt: DateTime(2027),
          date: DateTime(2027, 1, 1),
        ),
        Task(
          id: 'b',
          title: 'Late',
          createdAt: DateTime(2027),
          date: DateTime(2027, 1, 1),
          startMinutes: 900,
        ),
        Task(
          id: 'c',
          title: 'Early',
          createdAt: DateTime(2027),
          date: DateTime(2027, 1, 1),
          startMinutes: 480,
        ),
      ];
      expect(occurrencesOn(tasks, DateTime(2027, 1, 1)).map((o) => o.task.id), [
        'c',
        'b',
        'a',
      ]);
    });

    test('overdue holds unmarked one-offs from the past only', () {
      final past = DateTime(2027, 1, 1);
      final tasks = [
        Task(id: 'open', title: '', createdAt: past, date: past),
        Task(
          id: 'done',
          title: '',
          createdAt: past,
          date: past,
        ).withMark(past, TaskStatus.done, const Hlc(1, 0, 'a')),
        Task(
          id: 'habit',
          title: '',
          createdAt: past,
          date: past,
          repeat: RepeatRule.daily,
        ),
        Task(
          id: 'future',
          title: '',
          createdAt: past,
          date: DateTime(2027, 2, 1),
        ),
      ];
      expect(
        overdueOccurrences(tasks, DateTime(2027, 1, 10)).map((o) => o.task.id),
        ['open'],
      );
    });
  });
}
