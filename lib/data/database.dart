import 'dart:async';
import 'dart:convert';

import '../core/hlc.dart';
import '../domain/goal.dart';
import '../domain/place.dart';
import '../domain/task.dart';
import 'collection.dart';
import 'kv_store.dart';

/// Raised when a snapshot was written by a newer app version than this one.
class UnsupportedSchema implements Exception {
  const UnsupportedSchema(this.version);
  final int version;
}

/// All synced data: the three collections plus snapshot import/export.
class Database {
  Database(KvStore store, HlcClock clock)
    : tasks = Collection(
        name: tasksBox,
        store: store,
        clock: clock,
        fromJson: Task.fromJson,
      ),
      goals = Collection(
        name: goalsBox,
        store: store,
        clock: clock,
        fromJson: Goal.fromJson,
      ),
      places = Collection(
        name: placesBox,
        store: store,
        clock: clock,
        fromJson: Place.fromJson,
      );

  static const schemaVersion = 1;
  static const tasksBox = 'tasks';
  static const goalsBox = 'goals';
  static const placesBox = 'places';
  static const deviceBox = 'device';
  static const boxes = [tasksBox, goalsBox, placesBox, deviceBox];

  final Collection<Task> tasks;
  final Collection<Goal> goals;
  final Collection<Place> places;

  Stream<void> get changes {
    late StreamController<void> controller;
    final subs = <StreamSubscription<void>>[];
    controller = StreamController<void>.broadcast(
      onListen: () {
        for (final s in [tasks.changes, goals.changes, places.changes]) {
          subs.add(s.listen(controller.add));
        }
      },
      onCancel: () {
        for (final s in subs) {
          s.cancel();
        }
        subs.clear();
      },
    );
    return controller.stream;
  }

  Map<String, dynamic> snapshot() => {
    'v': schemaVersion,
    'tasks': tasks.snapshot(),
    'goals': goals.snapshot(),
    'places': places.snapshot(),
  };

  String encode() => jsonEncode(snapshot());

  /// Parses snapshot text. Empty or unreadable content is an empty snapshot.
  static Map<String, dynamic> decode(String content) {
    if (content.trim().isEmpty) return const {};
    try {
      final raw = jsonDecode(content);
      if (raw is! Map) return const {};
      final map = raw.cast<String, dynamic>();
      final version = (map['v'] as num?)?.toInt() ?? 1;
      if (version > schemaVersion) throw UnsupportedSchema(version);
      return map;
    } on FormatException {
      return const {};
    }
  }

  /// Re-encodes a snapshot the way this device would write it, so two
  /// snapshots can be compared for equality as strings.
  String canonical(Map<String, dynamic> raw) {
    Map<String, dynamic> section<T>(Collection c, String key) {
      final records = c.decodeSnapshot(_section(raw, key));
      final byId = {for (final r in records) r.id: r.toJson()};
      return {for (final id in byId.keys.toList()..sort()) id: byId[id]};
    }

    return jsonEncode({
      'v': schemaVersion,
      'tasks': section(tasks, 'tasks'),
      'goals': section(goals, 'goals'),
      'places': section(places, 'places'),
    });
  }

  /// Merges a snapshot into local data. Returns true if local data changed.
  Future<bool> merge(Map<String, dynamic> raw) async {
    final a = await tasks.mergeAll(
      tasks.decodeSnapshot(_section(raw, 'tasks')),
    );
    final b = await goals.mergeAll(
      goals.decodeSnapshot(_section(raw, 'goals')),
    );
    final c = await places.mergeAll(
      places.decodeSnapshot(_section(raw, 'places')),
    );
    return a || b || c;
  }

  Future<void> purgeTombstones() async {
    await tasks.purgeTombstones();
    await goals.purgeTombstones();
    await places.purgeTombstones();
  }

  static Map<String, dynamic>? _section(Map<String, dynamic> raw, String key) {
    final value = raw[key];
    return value is Map ? value.cast<String, dynamic>() : null;
  }
}
