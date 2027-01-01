import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/kv_store.dart';

/// Settings and bookkeeping that belong to this device only and are never
/// synced: appearance, the sync token, geofence state.
class DevicePrefs {
  DevicePrefs(this._store);

  final KvStore _store;
  static const _box = Database.deviceBox;

  String? _get(String key) => _store.read(_box, key);

  Future<void> _set(String key, String? value) =>
      value == null ? _store.delete(_box, key) : _store.write(_box, key, value);

  /// Random id that makes this device's clock stamps unique.
  String get deviceId {
    final existing = _get('deviceId');
    if (existing != null) return existing;
    final id = const Uuid().v4().substring(0, 8);
    _store.write(_box, 'deviceId', id);
    return id;
  }

  String get themeMode => _get('theme') ?? 'system';
  Future<void> setThemeMode(String mode) => _set('theme', mode);

  String? get syncToken => _get('syncToken');
  Future<void> setSyncToken(String? token) => _set('syncToken', token);

  String? get gistId => _get('gistId');
  Future<void> setGistId(String? id) => _set('gistId', id);

  DateTime? get lastSynced => DateTime.tryParse(_get('lastSynced') ?? '');
  Future<void> setLastSynced(DateTime at) =>
      _set('lastSynced', at.toIso8601String());

  bool get placeReminders => _get('placeReminders') == '1';
  Future<void> setPlaceReminders(bool on) =>
      _set('placeReminders', on ? '1' : '0');

  Map<String, bool> get geofenceState {
    try {
      return (jsonDecode(_get('geofence') ?? '{}') as Map).cast<String, bool>();
    } catch (_) {
      return {};
    }
  }

  Future<void> setGeofenceState(Map<String, bool> state) =>
      _set('geofence', jsonEncode(state));

  /// Keys of place reminders already shown, limited to [day] so the set
  /// resets itself each morning.
  Set<String> firedPlaceKeys(String day) {
    try {
      final raw = jsonDecode(_get('placeFired') ?? '{}') as Map;
      if (raw['day'] != day) return {};
      return {...(raw['keys'] as List).cast<String>()};
    } catch (_) {
      return {};
    }
  }

  Future<void> setFiredPlaceKeys(String day, Set<String> keys) =>
      _set('placeFired', jsonEncode({'day': day, 'keys': keys.toList()}));
}
