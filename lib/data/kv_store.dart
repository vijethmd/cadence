import 'package:hive_ce_flutter/hive_flutter.dart';

/// Minimal string key-value storage, grouped into named boxes. Everything the
/// app persists goes through this, which keeps storage swappable and lets
/// tests run entirely in memory.
abstract interface class KvStore {
  Map<String, String> readAll(String box);
  String? read(String box, String key);
  Future<void> write(String box, String key, String value);
  Future<void> delete(String box, String key);
  Future<void> clear(String box);
}

class MemoryKvStore implements KvStore {
  final _boxes = <String, Map<String, String>>{};

  Map<String, String> _box(String name) => _boxes.putIfAbsent(name, () => {});

  @override
  Map<String, String> readAll(String box) => Map.of(_box(box));

  @override
  String? read(String box, String key) => _box(box)[key];

  @override
  Future<void> write(String box, String key, String value) async =>
      _box(box)[key] = value;

  @override
  Future<void> delete(String box, String key) async => _box(box).remove(key);

  @override
  Future<void> clear(String box) async => _box(box).clear();
}

class HiveKvStore implements KvStore {
  HiveKvStore._(this._boxes);

  final Map<String, Box<String>> _boxes;

  static Future<HiveKvStore> open(List<String> boxes) async {
    await Hive.initFlutter('cadence');
    return HiveKvStore._({
      for (final name in boxes) name: await Hive.openBox<String>(name),
    });
  }

  Box<String> _box(String name) => _boxes[name]!;

  @override
  Map<String, String> readAll(String box) => {
    for (final key in _box(box).keys) key as String: _box(box).get(key)!,
  };

  @override
  String? read(String box, String key) => _box(box).get(key);

  @override
  Future<void> write(String box, String key, String value) =>
      _box(box).put(key, value);

  @override
  Future<void> delete(String box, String key) => _box(box).delete(key);

  @override
  Future<void> clear(String box) => _box(box).clear();
}
