import 'package:cadence/data/kv_store.dart';
import 'package:cadence/data/sync/sync_backend.dart';
import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/task.dart';
import 'package:cadence/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// A whole app instance minus the widgets: its own storage, one shared remote.
ProviderContainer appOn(FakeRemote remote, {RecordingSink? sink}) {
  final container = ProviderContainer(
    overrides: [
      kvStoreProvider.overrideWithValue(MemoryKvStore()),
      reminderSinkProvider.overrideWithValue(sink ?? RecordingSink()),
      syncBackendFactoryProvider.overrideWithValue((token, prefs) => remote),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('sync is off until a token is connected', () {
    final app = appOn(FakeRemote());
    expect(app.read(syncProvider).status, SyncStatus.off);
    expect(app.read(syncProvider).enabled, isFalse);
  });

  test('two app instances sharing a token see each other\'s changes', () async {
    final remote = FakeRemote();
    final phone = appOn(remote), laptop = appOn(remote);
    // Keep the providers alive the way the running app does.
    phone.listen(syncProvider, (_, _) {});
    laptop.listen(syncProvider, (_, _) {});
    laptop.listen(tasksProvider, (_, _) {});
    laptop.listen(goalsProvider, (_, _) {});

    await phone.read(syncProvider.notifier).connect('token');
    await laptop.read(syncProvider.notifier).connect('token');
    expect(await phone.read(syncProvider.notifier).syncNow(), isNull);
    expect(phone.read(syncProvider).status, SyncStatus.idle);
    expect(phone.read(syncProvider).lastSynced, isNotNull);

    final today = DateTime.now();
    await phone
        .read(tasksProvider.notifier)
        .save(Task(id: 't', title: 'Buy milk', createdAt: today, date: today));
    await phone
        .read(goalsProvider.notifier)
        .save(
          Goal(
            id: 'g',
            title: 'Steps',
            target: 100,
            startDate: today,
            deadline: today.add(const Duration(days: 10)),
            createdAt: today,
          ),
        );
    await phone.read(syncProvider.notifier).syncNow();
    await laptop.read(syncProvider.notifier).syncNow();

    // The laptop's UI state updates from the merge, not just its storage.
    expect(laptop.read(tasksProvider).single.title, 'Buy milk');
    expect(laptop.read(goalsProvider).single.title, 'Steps');

    // Completing it on the laptop shows up on the phone.
    final occ = Occurrence(laptop.read(tasksProvider).single, today);
    await laptop.read(tasksProvider.notifier).setStatus(occ, TaskStatus.done);
    await laptop.read(syncProvider.notifier).syncNow();
    await phone.read(syncProvider.notifier).syncNow();
    expect(phone.read(tasksProvider).single.statusOn(today), TaskStatus.done);
  });

  test(
    'a failure is reported in state and clears on the next good pass',
    () async {
      final remote = FakeRemote();
      final app = appOn(remote);
      app.listen(syncProvider, (_, _) {});
      await app.read(syncProvider.notifier).connect('token');
      await app.read(syncProvider.notifier).syncNow();

      remote.failWith = const SyncException(SyncFailure.auth, 'Bad token');
      expect(await app.read(syncProvider.notifier).syncNow(), 'Bad token');
      expect(app.read(syncProvider).status, SyncStatus.error);
      expect(app.read(syncProvider).message, 'Bad token');

      remote.failWith = null;
      expect(await app.read(syncProvider.notifier).syncNow(), isNull);
      expect(app.read(syncProvider).status, SyncStatus.idle);
    },
  );

  test('disconnecting turns sync off and keeps local data', () async {
    final app = appOn(FakeRemote());
    app.listen(syncProvider, (_, _) {});
    await app.read(syncProvider.notifier).connect('token');
    await app
        .read(tasksProvider.notifier)
        .save(Task(id: 't', title: 'Keep me', createdAt: DateTime.now()));
    await app.read(syncProvider.notifier).disconnect();
    expect(app.read(syncProvider).status, SyncStatus.off);
    expect(app.read(tasksProvider).single.title, 'Keep me');
  });

  test(
    'a goal reached on one device does not replay its celebration elsewhere',
    () async {
      final remote = FakeRemote();
      final phone = appOn(remote), laptop = appOn(remote);
      for (final c in [phone, laptop]) {
        c.listen(syncProvider, (_, _) {});
        c.listen(goalsProvider, (_, _) {});
        await c.read(syncProvider.notifier).connect('token');
      }
      final today = DateTime.now();
      await phone
          .read(goalsProvider.notifier)
          .save(
            Goal(
              id: 'g',
              title: 'Steps',
              target: 100,
              startDate: today,
              deadline: today.add(const Duration(days: 10)),
              createdAt: today,
            ),
          );
      await phone.read(goalsProvider.notifier).addProgress('g', 100);
      expect(phone.read(celebrationProvider)?.id, 'g');

      await phone.read(syncProvider.notifier).syncNow();
      await laptop.read(syncProvider.notifier).syncNow();
      expect(laptop.read(goalsProvider).single.isAchieved, isTrue);
      expect(laptop.read(celebrationProvider), isNull);
    },
  );
}
