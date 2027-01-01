import 'package:cadence/core/hlc.dart';
import 'package:cadence/data/database.dart';
import 'package:cadence/data/kv_store.dart';
import 'package:cadence/data/sync/sync_backend.dart';
import 'package:cadence/data/sync/sync_engine.dart';
import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/place.dart';
import 'package:cadence/domain/task.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Task task(String id, String title) => Task(
  id: id,
  title: title,
  createdAt: DateTime(2027),
  date: DateTime(2027, 1, 1),
);

void main() {
  late FakeRemote remote;
  late Database phone, laptop;
  late SyncEngine phoneSync, laptopSync;

  setUp(() {
    remote = FakeRemote();
    phone = device('phone');
    laptop = device('laptop');
    phoneSync = SyncEngine(phone, remote);
    laptopSync = SyncEngine(laptop, remote);
  });

  test('a task created on the phone appears on the laptop', () async {
    await phone.tasks.upsert(task('1', 'Buy milk'));
    final up = await phoneSync.sync();
    expect(up.pushed, isTrue);

    final down = await laptopSync.sync();
    expect(down.pulled, isTrue);
    expect(down.pushed, isFalse, reason: 'nothing new to send back');
    expect(laptop.tasks.get('1')!.title, 'Buy milk');
  });

  test('goals and places sync too', () async {
    await phone.goals.upsert(
      Goal(
        id: 'g',
        title: 'Steps',
        target: 30000,
        startDate: DateTime(2027, 1, 1),
        deadline: DateTime(2027, 1, 31),
        createdAt: DateTime(2027),
      ),
    );
    await phone.places.upsert(
      const Place(id: 'p', name: 'Gym', lat: 12.9, lng: 77.6),
    );
    await phoneSync.sync();
    await laptopSync.sync();
    expect(laptop.goals.get('g')!.target, 30000);
    expect(laptop.places.get('p')!.name, 'Gym');
  });

  test('deleting on one device removes it on the other', () async {
    await phone.tasks.upsert(task('1', 'Temp'));
    await phoneSync.sync();
    await laptopSync.sync();

    await laptop.tasks.remove('1');
    await laptopSync.sync();
    await phoneSync.sync();
    expect(phone.tasks.get('1'), isNull);
    expect(phone.tasks.live, isEmpty);
  });

  test('a stale device cannot resurrect a deleted task', () async {
    await phone.tasks.upsert(task('1', 'Temp'));
    await phoneSync.sync();
    await laptopSync.sync();
    await phone.tasks.remove('1');
    await phoneSync.sync();
    // The laptop still holds the live copy and syncs afterwards.
    await laptopSync.sync();
    await phoneSync.sync();
    expect(phone.tasks.live, isEmpty);
    expect(laptop.tasks.live, isEmpty);
  });

  test('offline edits on both devices converge to the same data', () async {
    await phone.tasks.upsert(task('shared', 'Original'));
    await phoneSync.sync();
    await laptopSync.sync();

    // Both go offline and change things.
    await phone.tasks.upsert(task('p1', 'From phone'));
    await phone.tasks.upsert(
      phone.tasks.get('shared')!.copyWith(title: 'Phone edit'),
    );
    await laptop.tasks.upsert(task('l1', 'From laptop'));
    final shared = laptop.tasks.get('shared')!;
    await laptop.tasks.upsert(
      shared.withMark(
        shared.date,
        TaskStatus.done,
        const Hlc(9999999999999, 0, 'laptop'),
      ),
    );

    await phoneSync.sync();
    await laptopSync.sync();
    await phoneSync.sync();

    expect(phone.encode(), laptop.encode());
    expect(phone.tasks.live.map((t) => t.id).toSet(), {'shared', 'p1', 'l1'});
    // The laptop's write was later, so its version of the fields wins,
    // and the completion mark survives either way.
    expect(
      phone.tasks.get('shared')!.statusOn(DateTime(2027, 1, 1)),
      TaskStatus.done,
    );
  });

  test(
    'a lost update from simultaneous pushes heals on the next pass',
    () async {
      await phone.tasks.upsert(task('p', 'Phone'));
      await laptop.tasks.upsert(task('l', 'Laptop'));
      // Simulate the race: the laptop's push lands, then the phone's push
      // overwrites it without having seen it.
      await laptopSync.sync();
      remote
        ..content = phone.encode()
        ..version += 1;

      await laptopSync.sync(); // notices its task is missing and re-sends
      await phoneSync.sync();
      expect(phone.tasks.live.length, 2);
      expect(phone.encode(), laptop.encode());
    },
  );

  test('an idle device polls cheaply and never pushes', () async {
    await phone.tasks.upsert(task('1', 'A'));
    await phoneSync.sync();
    final pushes = remote.pushes;
    await phoneSync.sync(); // re-reads once after its own write
    final fullPulls = remote.fullPulls;
    await phoneSync.sync();
    await phoneSync.sync();
    expect(remote.pushes, pushes);
    expect(remote.fullPulls, fullPulls, reason: 'unchanged polls use the etag');
  });

  test('concurrent calls share one pass', () async {
    await phone.tasks.upsert(task('1', 'A'));
    await Future.wait([phoneSync.sync(), phoneSync.sync(), phoneSync.sync()]);
    expect(remote.pushes, 1);
  });

  test('refuses data written by a newer app version', () async {
    remote.content = '{"v": 99, "tasks": {}}';
    expect(
      phoneSync.sync,
      throwsA(
        isA<SyncException>().having(
          (e) => e.kind,
          'kind',
          SyncFailure.incompatible,
        ),
      ),
    );
  });

  test('treats an empty or corrupt remote as empty and repairs it', () async {
    remote.content = 'not json';
    await phone.tasks.upsert(task('1', 'A'));
    await phoneSync.sync();
    expect(Database.decode(remote.content)['tasks'], contains('1'));
  });

  test(
    'a failed pass leaves local data intact and the next one recovers',
    () async {
      await phone.tasks.upsert(task('1', 'A'));
      remote.failWith = const SyncException(SyncFailure.network, 'offline');
      await expectLater(phoneSync.sync(), throwsA(isA<SyncException>()));
      expect(phone.tasks.get('1'), isNotNull);
      remote.failWith = null;
      await phoneSync.sync();
      await laptopSync.sync();
      expect(laptop.tasks.get('1'), isNotNull);
    },
  );

  test('old tombstones are purged, recent ones kept', () async {
    var now = DateTime(2027, 1, 1).millisecondsSinceEpoch;
    final db = device('d', wallClock: () => now);
    await db.tasks.upsert(task('old', 'Old'));
    await db.tasks.remove('old');
    now = DateTime(2027, 5, 1).millisecondsSinceEpoch;
    await db.tasks.upsert(task('new', 'New'));
    await db.tasks.remove('new');
    await db.tasks.purgeTombstones(now: DateTime(2027, 5, 2));
    expect(db.tasks.snapshot().keys, ['new']);
  });

  test('data survives a restart of the app', () async {
    final store = MemoryKvStore();
    final first = Database(store, HlcClock('d'));
    await first.tasks.upsert(task('1', 'Persisted'));
    final second = Database(store, HlcClock('d'));
    expect(second.tasks.get('1')!.title, 'Persisted');
  });
}
