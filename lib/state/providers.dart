import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/dates.dart';
import '../core/hlc.dart';
import '../data/collection.dart';
import '../data/database.dart';
import '../data/kv_store.dart';
import '../data/sync/gist_backend.dart';
import '../data/sync/sync_backend.dart';
import '../data/sync/sync_engine.dart';
import '../domain/goal.dart';
import '../domain/place.dart';
import '../domain/syncable.dart';
import '../domain/task.dart';
import '../services/location/geofence.dart';
import '../services/location/location_service.dart';
import '../services/notifications/reminder.dart';
import '../services/notifications/reminder_planner.dart';
import '../services/notifications/timer_sink.dart';
import 'device_prefs.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

// ── Infrastructure (overridden in main and in tests) ───────────────────────

final kvStoreProvider = Provider<KvStore>(
  (ref) => throw UnimplementedError('kvStoreProvider must be overridden'),
);

final reminderSinkProvider = Provider<ReminderSink>(
  (ref) => throw UnimplementedError('reminderSinkProvider must be overridden'),
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(),
);

final syncBackendFactoryProvider =
    Provider<SyncBackend Function(String token, DevicePrefs prefs)>(
      (ref) =>
          (token, prefs) => GistBackend(
            token: token,
            gistId: prefs.gistId,
            onGistResolved: prefs.setGistId,
          ),
    );

final devicePrefsProvider = Provider<DevicePrefs>(
  (ref) => DevicePrefs(ref.watch(kvStoreProvider)),
);

final databaseProvider = Provider<Database>((ref) {
  final prefs = ref.watch(devicePrefsProvider);
  return Database(ref.watch(kvStoreProvider), HlcClock(prefs.deviceId));
});

// ── Today ─────────────────────────────────────────────────────────────────

/// The current calendar day; updates itself when midnight passes.
class TodayController extends Notifier<DateTime> {
  @override
  DateTime build() {
    final timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
    ref.onDispose(timer.cancel);
    return dateOnly(DateTime.now());
  }

  void refresh() {
    final now = dateOnly(DateTime.now());
    if (!sameDay(now, state)) state = now;
  }
}

final todayProvider = NotifierProvider<TodayController, DateTime>(
  TodayController.new,
);

// ── Collections ───────────────────────────────────────────────────────────

/// Mirrors one [Collection] into provider state.
abstract class CollectionController<T extends Syncable<T>>
    extends Notifier<List<T>> {
  Collection<T> collection(Database db);

  Collection<T> get _c => collection(ref.read(databaseProvider));

  @override
  List<T> build() {
    final c = collection(ref.watch(databaseProvider));
    final sub = c.changes.listen((_) => state = c.live);
    ref.onDispose(sub.cancel);
    return c.live;
  }

  Future<T> save(T record) => _c.upsert(record);
  Future<void> delete(String id) => _c.remove(id);
}

class TasksController extends CollectionController<Task> {
  @override
  Collection<Task> collection(Database db) => db.tasks;

  /// Marks one occurrence done, skipped or pending again, and keeps any
  /// linked goal's progress in step.
  Future<void> setStatus(Occurrence occ, TaskStatus status) async {
    final db = ref.read(databaseProvider);
    final task = db.tasks.get(occ.task.id);
    if (task == null || task.statusOn(occ.day) == status) return;
    // The mark's own stamp only has to order it against other marks for the
    // same day; the record stamp is applied by upsert.
    final stamp = Hlc(
      DateTime.now().millisecondsSinceEpoch,
      0,
      ref.read(devicePrefsProvider).deviceId,
    );
    await db.tasks.upsert(task.withMark(occ.day, status, stamp));

    final goalId = task.goalId;
    final amount = task.goalAmount;
    if (goalId == null || amount == null || amount == 0) return;
    final goals = ref.read(goalsProvider.notifier);
    if (status == TaskStatus.done) {
      await goals.addProgress(
        goalId,
        amount,
        note: task.title,
        source: occ.key,
      );
    } else {
      await goals.removeProgressFrom(goalId, occ.key);
    }
  }

  Future<void> toggleDone(Occurrence occ) => setStatus(
    occ,
    occ.status == TaskStatus.done ? TaskStatus.pending : TaskStatus.done,
  );

  /// Moves an overdue one-off task to [day].
  Future<void> reschedule(Task task, DateTime day) =>
      save(task.copyWith(date: dateOnly(day)));
}

final tasksProvider = NotifierProvider<TasksController, List<Task>>(
  TasksController.new,
);

class GoalsController extends CollectionController<Goal> {
  @override
  Collection<Goal> collection(Database db) => db.goals;

  Future<void> addProgress(
    String goalId,
    double amount, {
    String note = '',
    String? source,
    DateTime? at,
  }) async {
    final goal = _c.get(goalId);
    if (goal == null) return;
    var next = goal.addLog(
      GoalLog(
        id: newId(),
        amount: amount,
        at: at ?? DateTime.now(),
        note: note,
        source: source,
      ),
    );
    final justAchieved = !goal.isAchieved && next.isAchieved;
    next = _withAchievement(next);
    final saved = await save(next);
    if (justAchieved) ref.read(celebrationProvider.notifier).celebrate(saved);
  }

  Future<void> removeLog(String goalId, String logId) async {
    final goal = _c.get(goalId);
    if (goal == null) return;
    await save(_withAchievement(goal.removeLog(logId)));
  }

  Future<void> removeProgressFrom(String goalId, String source) async {
    final goal = _c.get(goalId);
    if (goal == null) return;
    await save(_withAchievement(goal.removeLogsFrom(source)));
  }

  Goal _withAchievement(Goal g) {
    if (g.isAchieved && g.achievedAt == null) {
      return g.copyWith(achievedAt: DateTime.now());
    }
    if (!g.isAchieved && g.achievedAt != null) {
      return g.copyWith(achievedAt: null);
    }
    return g;
  }
}

final goalsProvider = NotifierProvider<GoalsController, List<Goal>>(
  GoalsController.new,
);

class PlacesController extends CollectionController<Place> {
  @override
  Collection<Place> collection(Database db) => db.places;
}

final placesProvider = NotifierProvider<PlacesController, List<Place>>(
  PlacesController.new,
);

/// The goal whose achievement should be celebrated right now, if any.
class CelebrationController extends Notifier<Goal?> {
  @override
  Goal? build() => null;

  void celebrate(Goal goal) => state = goal;
  void dismiss() => state = null;
}

final celebrationProvider = NotifierProvider<CelebrationController, Goal?>(
  CelebrationController.new,
);

// ── Appearance ────────────────────────────────────────────────────────────

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => switch (ref.watch(devicePrefsProvider).themeMode) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void set(ThemeMode mode) {
    ref.read(devicePrefsProvider).setThemeMode(mode.name);
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

// ── Sync ──────────────────────────────────────────────────────────────────

enum SyncStatus { off, idle, syncing, error }

class SyncState {
  const SyncState(this.status, {this.message, this.lastSynced});
  final SyncStatus status;
  final String? message;
  final DateTime? lastSynced;

  bool get enabled => status != SyncStatus.off;
}

/// Owns the sync loop: a pass shortly after every local change, a periodic
/// pass to pick up other devices' changes, and one on demand.
class SyncController extends Notifier<SyncState> {
  static const pollInterval = Duration(seconds: 40);
  static const debounce = Duration(seconds: 2);

  SyncEngine? _engine;
  Timer? _debounce;

  @override
  SyncState build() {
    final prefs = ref.watch(devicePrefsProvider);
    final db = ref.watch(databaseProvider);
    final token = prefs.syncToken;
    _engine = null;
    if (token == null || token.isEmpty) return const SyncState(SyncStatus.off);

    _engine = SyncEngine(
      db,
      ref.watch(syncBackendFactoryProvider)(token, prefs),
    );
    final sub = db.changes.listen((_) {
      _debounce?.cancel();
      _debounce = Timer(debounce, syncNow);
    });
    final poll = Timer.periodic(pollInterval, (_) => syncNow());
    ref.onDispose(() {
      sub.cancel();
      poll.cancel();
      _debounce?.cancel();
    });
    Future.microtask(syncNow);
    return SyncState(SyncStatus.idle, lastSynced: prefs.lastSynced);
  }

  /// Runs one pass. Returns null on success or a message describing why it
  /// failed.
  Future<String?> syncNow() async {
    final engine = _engine;
    if (engine == null) return 'Sync is not set up.';
    final prefs = ref.read(devicePrefsProvider);
    if (state.status != SyncStatus.syncing) {
      state = SyncState(SyncStatus.syncing, lastSynced: state.lastSynced);
    }
    try {
      await engine.sync();
      if (!ref.mounted || engine != _engine) return null;
      final now = DateTime.now();
      await prefs.setLastSynced(now);
      state = SyncState(SyncStatus.idle, lastSynced: now);
      return null;
    } on SyncException catch (e) {
      if (!ref.mounted || engine != _engine) return e.message;
      state = SyncState(
        SyncStatus.error,
        message: e.message,
        lastSynced: state.lastSynced,
      );
      return e.message;
    } catch (e) {
      if (!ref.mounted || engine != _engine) return '$e';
      state = SyncState(
        SyncStatus.error,
        message: 'Sync failed unexpectedly.',
        lastSynced: state.lastSynced,
      );
      return 'Sync failed unexpectedly.';
    }
  }

  Future<void> connect(String token) async {
    final prefs = ref.read(devicePrefsProvider);
    await prefs.setGistId(null);
    await prefs.setSyncToken(token.trim());
    ref.invalidateSelf();
  }

  Future<void> disconnect() async {
    final prefs = ref.read(devicePrefsProvider);
    await prefs.setSyncToken(null);
    await prefs.setGistId(null);
    ref.invalidateSelf();
  }
}

final syncProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);

// ── Reminders ─────────────────────────────────────────────────────────────

/// Keeps the platform's notification schedule equal to what the data says
/// it should be. Watching this provider is what switches reminders on.
final reminderCoordinatorProvider = Provider<ReminderCoordinator>((ref) {
  final coordinator = ReminderCoordinator(ref);
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

class ReminderCoordinator {
  ReminderCoordinator(this._ref) {
    _ref.listen(tasksProvider, (_, _) => _queue());
    _ref.listen(goalsProvider, (_, _) => _queue());
    _ref.listen(placesProvider, (_, _) => _queue());
    _ref.listen(todayProvider, (_, _) => _queue());
    _queue();
  }

  final Ref _ref;
  Timer? _debounce;

  void _queue() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), refresh);
  }

  Future<void> refresh() async {
    final sink = _ref.read(reminderSinkProvider);
    final reminders = planReminders(
      tasks: _ref.read(tasksProvider),
      goals: _ref.read(goalsProvider),
      places: _ref.read(placesProvider),
      now: DateTime.now(),
    );
    try {
      await sink.schedule(reminders);
    } catch (e) {
      debugPrint('Reminder scheduling failed: $e');
    }
  }

  /// Called when the app returns to the foreground.
  void onResume() {
    final sink = _ref.read(reminderSinkProvider);
    if (sink is TimerSink) sink.tick();
    _queue();
  }

  void dispose() => _debounce?.cancel();
}

// ── Place reminders ───────────────────────────────────────────────────────

class PlaceWatchState {
  const PlaceWatchState({
    required this.enabled,
    required this.access,
    required this.watching,
  });
  final bool enabled;
  final LocationAccess access;
  final bool watching;
}

/// Watches the device's position while there is at least one pending task
/// tied to a place, and raises a reminder on arriving or leaving.
class PlaceWatchController extends Notifier<PlaceWatchState> {
  StreamSubscription<Fix>? _sub;
  late GeofenceEngine _engine;

  @override
  PlaceWatchState build() {
    final prefs = ref.watch(devicePrefsProvider);
    _engine = GeofenceEngine(inside: prefs.geofenceState);
    ref.listen(tasksProvider, (_, _) => _reconcile());
    ref.listen(placesProvider, (_, _) => _reconcile());
    ref.onDispose(() => _sub?.cancel());
    Future.microtask(_refreshAccess);
    return PlaceWatchState(
      enabled: prefs.placeReminders,
      access: LocationAccess.unknown,
      watching: false,
    );
  }

  bool get _needed {
    final placeIds = {for (final p in ref.read(placesProvider)) p.id};
    return ref
        .read(tasksProvider)
        .any((t) => t.placeId != null && placeIds.contains(t.placeId));
  }

  Future<void> _refreshAccess() async {
    final access = await ref.read(locationServiceProvider).access();
    if (!ref.mounted) return;
    state = PlaceWatchState(
      enabled: state.enabled,
      access: access,
      watching: state.watching,
    );
    _reconcile();
  }

  /// Turns place reminders on, asking for location access if needed.
  Future<LocationAccess> enable() async {
    final access = await ref.read(locationServiceProvider).request();
    final ok =
        access == LocationAccess.always || access == LocationAccess.whileInUse;
    await ref.read(devicePrefsProvider).setPlaceReminders(ok);
    if (!ref.mounted) return access;
    state = PlaceWatchState(
      enabled: ok,
      access: access,
      watching: state.watching,
    );
    _reconcile();
    return access;
  }

  Future<void> disable() async {
    await ref.read(devicePrefsProvider).setPlaceReminders(false);
    state = PlaceWatchState(
      enabled: false,
      access: state.access,
      watching: state.watching,
    );
    _reconcile();
  }

  void _reconcile() {
    final granted =
        state.access == LocationAccess.always ||
        state.access == LocationAccess.whileInUse;
    final shouldWatch = state.enabled && granted && _needed;
    if (shouldWatch && _sub == null) {
      _sub = ref
          .read(locationServiceProvider)
          .watch()
          .listen(onFix, onError: (_) {});
    } else if (!shouldWatch && _sub != null) {
      _sub?.cancel();
      _sub = null;
    }
    if (state.watching != shouldWatch) {
      state = PlaceWatchState(
        enabled: state.enabled,
        access: state.access,
        watching: shouldWatch,
      );
    }
  }

  @visibleForTesting
  Future<void> onFix(Fix fix) async {
    final prefs = ref.read(devicePrefsProvider);
    final events = _engine.update(
      lat: fix.lat,
      lng: fix.lng,
      accuracy: fix.accuracy,
      places: ref.read(placesProvider),
    );
    await prefs.setGeofenceState(_engine.inside);
    if (events.isEmpty) return;
    final now = DateTime.now();
    final day = dayKey(now);
    final fired = prefs.firedPlaceKeys(day);
    final sink = ref.read(reminderSinkProvider);
    for (final event in events) {
      final reminders = locationReminders(
        event: event,
        tasks: ref.read(tasksProvider),
        now: now,
        alreadyFired: fired,
      );
      for (final r in reminders) {
        fired.add(r.key);
        await sink.showNow(r);
      }
    }
    await prefs.setFiredPlaceKeys(day, fired);
  }
}

final placeWatchProvider =
    NotifierProvider<PlaceWatchController, PlaceWatchState>(
      PlaceWatchController.new,
    );
