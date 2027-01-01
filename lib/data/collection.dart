import 'dart:async';
import 'dart:convert';

import '../core/hlc.dart';
import '../domain/syncable.dart';
import 'kv_store.dart';

/// A persisted, mergeable set of records of one type.
///
/// Deleted records are kept as tombstones so the deletion propagates to
/// other devices; [live] hides them from the rest of the app.
class Collection<T extends Syncable<T>> {
  Collection({
    required this.name,
    required KvStore store,
    required HlcClock clock,
    required T Function(Map<String, dynamic>) fromJson,
  }) : _store = store,
       _clock = clock,
       _fromJson = fromJson {
    for (final entry in store.readAll(name).entries) {
      try {
        final record = fromJson(
          jsonDecode(entry.value) as Map<String, dynamic>,
        );
        _records[record.id] = record;
        _clock.observe(record.hlc);
      } catch (_) {
        // A corrupt row must not take the whole app down; skip it.
      }
    }
  }

  static const tombstoneLifetime = Duration(days: 90);

  final String name;
  final KvStore _store;
  final HlcClock _clock;
  final T Function(Map<String, dynamic>) _fromJson;
  final _records = <String, T>{};
  final _changes = StreamController<void>.broadcast();

  /// Fires after any local or merged change.
  Stream<void> get changes => _changes.stream;

  List<T> get live => [
    for (final r in _records.values)
      if (!r.deleted) r,
  ];

  T? get(String id) {
    final r = _records[id];
    return r == null || r.deleted ? null : r;
  }

  Future<T> upsert(T record) async {
    final stamped = record.stamped(_clock.now(), deleted: false);
    await _put(stamped);
    _changes.add(null);
    return stamped;
  }

  Future<void> remove(String id) async {
    final existing = _records[id];
    if (existing == null || existing.deleted) return;
    await _put(existing.stamped(_clock.now(), deleted: true));
    _changes.add(null);
  }

  /// Folds remote records in. Returns true if anything changed locally.
  Future<bool> mergeAll(Iterable<T> remote) async {
    var changed = false;
    for (final incoming in remote) {
      _clock.observe(incoming.hlc);
      final mine = _records[incoming.id];
      final merged = mine == null ? incoming : mine.mergeWith(incoming);
      if (mine == null ||
          jsonEncode(merged.toJson()) != jsonEncode(mine.toJson())) {
        await _put(merged);
        changed = true;
      }
    }
    if (changed) _changes.add(null);
    return changed;
  }

  /// Drops tombstones old enough that every device has surely seen them.
  Future<void> purgeTombstones({DateTime? now}) async {
    final cutoff = (now ?? DateTime.now())
        .subtract(tombstoneLifetime)
        .millisecondsSinceEpoch;
    final stale = [
      for (final r in _records.values)
        if (r.deleted && r.hlc.millis < cutoff) r.id,
    ];
    for (final id in stale) {
      _records.remove(id);
      await _store.delete(name, id);
    }
  }

  /// Every record including tombstones, keyed by id, in a stable order.
  Map<String, dynamic> snapshot() => {
    for (final id in _records.keys.toList()..sort()) id: _records[id]!.toJson(),
  };

  List<T> decodeSnapshot(Map<String, dynamic>? raw) => [
    for (final value in (raw ?? const {}).values)
      if (value is Map) _fromJson(value.cast<String, dynamic>()),
  ];

  Future<void> replaceAll(Iterable<T> records) async {
    _records.clear();
    await _store.clear(name);
    for (final r in records) {
      await _put(r);
    }
    _changes.add(null);
  }

  Future<void> _put(T record) async {
    _records[record.id] = record;
    await _store.write(name, record.id, jsonEncode(record.toJson()));
  }

  void dispose() => _changes.close();
}
