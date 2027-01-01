import 'package:cadence/app.dart';
import 'package:cadence/data/kv_store.dart';
import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/task.dart';
import 'package:cadence/services/notifications/reminder.dart';
import 'package:cadence/state/providers.dart';
import 'package:cadence/ui/goals/celebration.dart';
import 'package:cadence/ui/widgets/task_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  late RecordingSink sink;
  late ProviderContainer container;

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1200, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    sink = RecordingSink();
    // The scope is owned by the widget tree, so its timers are torn down
    // with it before the test framework checks for leaks.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kvStoreProvider.overrideWithValue(MemoryKvStore()),
          reminderSinkProvider.overrideWithValue(sink),
        ],
        child: const CadenceApp(),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(CadenceApp)),
    );
    await tester.pump();
  }

  /// Lets debounce timers and animations finish.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('quick add creates a task with a reminder and schedules it', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Nothing planned for today'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Stretch at 11:59pm');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);

    final task = container.read(tasksProvider).single;
    expect(task.title, 'Stretch');
    expect(task.startMinutes, 23 * 60 + 59);
    expect(task.reminderMinutes, 10);
    expect(find.text('Stretch'), findsOneWidget);
    expect(find.text('0 of 1 done'), findsOneWidget);
    // Unless the test happens to run in the last minutes of the day, the
    // reminder is in the future and must have reached the platform.
    if (DateTime.now().hour < 23) {
      expect(sink.scheduled.single.title, 'Stretch');
    }
  });

  testWidgets('ticking a task marks it done and updates the summary', (
    tester,
  ) async {
    await pumpApp(tester);
    await container
        .read(tasksProvider.notifier)
        .save(
          Task(
            id: 't',
            title: 'Water plants',
            createdAt: DateTime.now(),
            date: DateTime.now(),
          ),
        );
    await settle(tester);

    await tester.tap(find.byType(CheckCircle));
    await settle(tester);
    expect(
      container.read(tasksProvider).single.statusOn(DateTime.now()),
      TaskStatus.done,
    );
    expect(find.text('All done'), findsOneWidget);

    await tester.tap(find.byType(CheckCircle));
    await settle(tester);
    expect(
      container.read(tasksProvider).single.statusOn(DateTime.now()),
      TaskStatus.pending,
    );
  });

  testWidgets('a task can be skipped from its menu', (tester) async {
    await pumpApp(tester);
    await container
        .read(tasksProvider.notifier)
        .save(
          Task(
            id: 't',
            title: 'Water plants',
            createdAt: DateTime.now(),
            date: DateTime.now(),
          ),
        );
    await settle(tester);
    await tester.tap(find.byTooltip('More'));
    await settle(tester);
    await tester.tap(find.text("Won't do"));
    await settle(tester);
    expect(
      container.read(tasksProvider).single.statusOn(DateTime.now()),
      TaskStatus.skipped,
    );
  });

  testWidgets('timed tasks are drawn as blocks and can be ticked there', (
    tester,
  ) async {
    await pumpApp(tester);
    final now = DateTime.now();
    await container
        .read(tasksProvider.notifier)
        .save(
          Task(
            id: 't',
            title: 'Design review',
            createdAt: now,
            date: now,
            startMinutes: 14 * 60,
            durationMinutes: 60,
          ),
        );
    await settle(tester);
    expect(find.text('Design review'), findsOneWidget);
    expect(find.textContaining('2:00'), findsOneWidget);

    await tester.ensureVisible(find.byType(CheckCircle));
    await settle(tester);
    await tester.tap(find.byType(CheckCircle));
    await settle(tester);
    expect(container.read(tasksProvider).single.statusOn(now), TaskStatus.done);
  });

  testWidgets('tapping an empty slot starts a task at that time', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(390, 844));
    expect(find.text('Day'), findsOneWidget);
    await tester.tap(find.text('3 days'));
    await settle(tester);
    await tester.tap(find.text('Day'));
    await settle(tester);

    final grid = find.byType(SingleChildScrollView).last;
    await tester.tapAt(tester.getCenter(grid));
    await settle(tester);
    expect(find.text('New task'), findsWidgets);
  });

  testWidgets('completing a linked task reaches the goal and celebrates', (
    tester,
  ) async {
    await pumpApp(tester);
    final today = DateTime.now();
    await container
        .read(goalsProvider.notifier)
        .save(
          Goal(
            id: 'g',
            title: 'Run 5 km',
            target: 5,
            unit: 'km',
            startDate: today,
            deadline: today.add(const Duration(days: 7)),
            createdAt: today,
          ),
        );
    await container
        .read(tasksProvider.notifier)
        .save(
          Task(
            id: 't',
            title: 'Morning run',
            createdAt: today,
            date: today,
            goalId: 'g',
            goalAmount: 5,
          ),
        );
    await settle(tester);
    expect(find.text('GOAL ACHIEVED'), findsNothing);

    await tester.tap(find.byType(CheckCircle));
    await settle(tester);
    expect(container.read(goalsProvider).single.isAchieved, isTrue);
    expect(container.read(goalsProvider).single.achievedAt, isNotNull);
    expect(find.text('GOAL ACHIEVED'), findsOneWidget);
    expect(find.text('Keep going'), findsOneWidget);
    // Let the card finish springing in before pressing its button.
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Keep going'));
    await settle(tester);
    expect(find.byType(CelebrationOverlay), findsOneWidget);
    expect(find.text('GOAL ACHIEVED'), findsNothing);

    // Un-ticking takes the progress back out again.
    await tester.tap(find.byType(CheckCircle));
    await settle(tester);
    expect(container.read(goalsProvider).single.progress, 0);
    expect(container.read(goalsProvider).single.achievedAt, isNull);
  });

  testWidgets('phone layout uses a bottom bar and can reach every page', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);
    for (final label in ['Calendar', 'Goals', 'Places', 'Settings', 'Today']) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
      );
      await settle(tester);
      expect(
        tester.takeException(),
        isNull,
        reason: '$label page should lay out cleanly',
      );
    }
  });

  testWidgets('desktop layout shows the sidebar and every page renders', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('New task'), findsOneWidget);
    for (final label in ['Calendar', 'Goals', 'Places', 'Settings']) {
      await tester.tap(find.text(label).first);
      await settle(tester);
      expect(
        tester.takeException(),
        isNull,
        reason: '$label page should lay out cleanly',
      );
    }
    expect(find.text('Sync across devices'), findsOneWidget);
  });

  testWidgets('a reminder that fires while the app is open shows a banner', (
    tester,
  ) async {
    await pumpApp(tester);
    await container
        .read(reminderSinkProvider)
        .showNow(
          Reminder(
            key: 'k',
            title: 'Standup',
            body: 'In 10 minutes',
            when: DateTime.now(),
          ),
        );
    await settle(tester);
    expect(find.text('Standup'), findsOneWidget);
    expect(find.text('In 10 minutes'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await settle(tester);
    expect(find.text('Standup'), findsNothing);
  });
}
