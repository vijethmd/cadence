import 'dart:async';

import 'reminder.dart';

/// Fires reminders from a timer while the app is running.
///
/// Used where the platform cannot hold a schedule for us (the browser), and
/// as the base for in-app reminder banners. [present] shows the reminder
/// outside the app, e.g. as a browser notification.
class TimerSink implements ReminderSink {
  TimerSink({
    DateTime Function()? clock,
    Future<void> Function(Reminder)? present,
    Future<NotificationPermission> Function()? permission,
    Future<NotificationPermission> Function()? requestPermission,
  }) : _clock = clock ?? DateTime.now,
       _present = present,
       _permission = permission,
       _requestPermission = requestPermission;

  final DateTime Function() _clock;
  final Future<void> Function(Reminder)? _present;
  final Future<NotificationPermission> Function()? _permission;
  final Future<NotificationPermission> Function()? _requestPermission;
  final _fired = StreamController<Reminder>.broadcast();
  List<Reminder> _pending = const [];
  Timer? _timer;

  /// Timers can be delayed by a sleeping laptop or a throttled tab. Anything
  /// that became due within this window still fires; older ones are dropped
  /// rather than shown hours late.
  static const lateTolerance = Duration(minutes: 10);

  @override
  Stream<Reminder> get fired => _fired.stream;

  @override
  Future<void> init() async {}

  @override
  Future<NotificationPermission> permission() async =>
      await _permission?.call() ?? NotificationPermission.granted;

  @override
  Future<NotificationPermission> requestPermission() async =>
      await _requestPermission?.call() ?? NotificationPermission.granted;

  @override
  Future<void> schedule(List<Reminder> reminders) async {
    _pending = [...reminders]..sort((a, b) => a.when.compareTo(b.when));
    _arm();
  }

  @override
  Future<void> showNow(Reminder reminder) async {
    _fired.add(reminder);
    await _present?.call(reminder);
  }

  /// Delivers anything due. Also called when the app returns to the
  /// foreground, since timers do not run reliably in the background.
  void tick() {
    final now = _clock();
    final due = [
      for (final r in _pending)
        if (!r.when.isAfter(now)) r,
    ];
    if (due.isNotEmpty) {
      _pending = [
        for (final r in _pending)
          if (r.when.isAfter(now)) r,
      ];
      for (final r in due) {
        if (now.difference(r.when) <= lateTolerance) showNow(r);
      }
    }
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    if (_pending.isEmpty) return;
    var wait = _pending.first.when.difference(_clock());
    if (wait.isNegative) wait = Duration.zero;
    // Long timers drift and browsers clamp them, so re-check at least hourly.
    if (wait > const Duration(hours: 1)) wait = const Duration(hours: 1);
    _timer = Timer(wait, tick);
  }

  void dispose() {
    _timer?.cancel();
    _fired.close();
  }
}
