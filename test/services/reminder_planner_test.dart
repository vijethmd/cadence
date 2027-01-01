import 'package:cadence/core/dates.dart';
import 'package:cadence/core/hlc.dart';
import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/place.dart';
import 'package:cadence/domain/task.dart';
import 'package:cadence/services/notifications/reminder.dart';
import 'package:cadence/services/notifications/reminder_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 1, 12);

  Task task({
    String id = 't',
    DateTime? date,
    int? start,
    int? remind = 10,
    RepeatRule repeat = RepeatRule.none,
    String? placeId,
  }) => Task(
    id: id,
    title: 'Gym',
    createdAt: DateTime(2027),
    date: date ?? DateTime(2027, 1, 1),
    startMinutes: start,
    reminderMinutes: remind,
    repeat: repeat,
    placeId: placeId,
  );

  List<Reminder> plan({
    List<Task> tasks = const [],
    List<Goal> goals = const [],
    int limit = 48,
  }) => planReminders(
    tasks: tasks,
    goals: goals,
    places: const [Place(id: 'p', name: 'Fitness First', lat: 0, lng: 0)],
    now: now,
    limit: limit,
  );

  test('reminds the chosen number of minutes before the start', () {
    final r = plan(tasks: [task(start: 18 * 60)]).single;
    expect(r.when, DateTime(2027, 1, 1, 17, 50));
    expect(r.title, 'Gym');
    // intl puts a narrow no-break space before AM/PM, so build the time the
    // same way the app does.
    expect(r.body, 'In 10 minutes · ${formatMinutes(18 * 60)}');
  });

  test('mentions the place when the task has one', () {
    final r = plan(
      tasks: [task(start: 18 * 60, remind: 0, placeId: 'p')],
    ).single;
    expect(r.body, 'Now · ${formatMinutes(18 * 60)} · Fitness First');
  });

  test('skips reminders whose time has already passed', () {
    expect(plan(tasks: [task(start: 9 * 60)]), isEmpty);
  });

  test('skips tasks without a reminder, done tasks and deleted tasks', () {
    final done = task(
      id: 'd',
      start: 18 * 60,
    ).withMark(DateTime(2027, 1, 1), TaskStatus.done, const Hlc(1, 0, 'a'));
    final deleted = task(id: 'x', start: 18 * 60).copyWith(deleted: true);
    expect(
      plan(
        tasks: [
          task(start: 18 * 60, remind: null),
          done,
          deleted,
        ],
      ),
      isEmpty,
    );
  });

  test('all-day tasks remind at 9 in the morning', () {
    final r = plan(tasks: [task(date: DateTime(2027, 1, 2), remind: 0)]).single;
    expect(r.when, DateTime(2027, 1, 2, 9));
    expect(r.body, 'Today');
  });

  test('recurring tasks get one reminder per upcoming occurrence', () {
    final reminders = plan(
      tasks: [task(start: 18 * 60, repeat: RepeatRule.daily)],
      limit: 500,
    );
    expect(reminders.length, 31);
    expect(
      reminders.map((r) => r.id).toSet().length,
      31,
      reason: 'ids must not collide',
    );
    // Completing one day removes only that day's reminder.
    final oneDone = task(
      start: 18 * 60,
      repeat: RepeatRule.daily,
    ).withMark(DateTime(2027, 1, 3), TaskStatus.done, const Hlc(1, 0, 'a'));
    expect(plan(tasks: [oneDone], limit: 500).length, 30);
  });

  test('goal reminders count down the days and state the pace', () {
    final goal = Goal(
      id: 'g',
      title: 'Walk 30,000 steps',
      icon: 'walk',
      target: 30000,
      unit: 'steps',
      startDate: DateTime(2027, 1, 1),
      deadline: DateTime(2027, 1, 31),
      createdAt: DateTime(2027),
      remindAtMinutes: 20 * 60,
      logs: [GoalLog(id: 'a', amount: 6000, at: DateTime(2027, 1, 1))],
    );
    final reminders = plan(goals: [goal], limit: 500);
    expect(reminders.length, 31);
    expect(reminders.first.when, DateTime(2027, 1, 1, 20));
    expect(reminders.first.title, 'Walk 30,000 steps');
    expect(
      reminders.first.body,
      '30 days left · 6,000 of 30,000 steps · 775 steps a day to finish on time',
    );
    expect(reminders[1].body, startsWith('29 days left'));
    expect(reminders.last.body, startsWith('Due today'));
  });

  test('keeps only the soonest reminders when over the platform limit', () {
    final reminders = plan(
      tasks: [
        for (var i = 0; i < 10; i++)
          task(id: 't$i', start: 18 * 60, repeat: RepeatRule.daily),
      ],
      limit: 48,
    );
    expect(reminders.length, 48);
    expect(reminders.last.when.isBefore(DateTime(2027, 1, 6)), isTrue);
  });

  test('ids are stable across runs', () {
    final a = plan(tasks: [task(start: 18 * 60)]).single;
    final b = plan(tasks: [task(start: 18 * 60)]).single;
    expect(a.id, b.id);
    expect(a.id, inInclusiveRange(0, 0x7fffffff));
  });
}
