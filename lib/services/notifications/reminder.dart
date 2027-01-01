/// A notification to deliver at a point in time.
class Reminder {
  const Reminder({
    required this.key,
    required this.title,
    required this.body,
    required this.when,
  });

  /// Stable identity, e.g. `task:<id>@2027-01-31`. Doubles as the payload.
  final String key;
  final String title;
  final String body;
  final DateTime when;

  /// A 31-bit id derived from [key] (FNV-1a), as the OS APIs want integers
  /// and the id has to be the same every time the schedule is rebuilt.
  int get id {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}

enum NotificationPermission { granted, denied, notDetermined, unsupported }

/// Delivers reminders through whatever the platform offers.
abstract interface class ReminderSink {
  Future<void> init();
  Future<NotificationPermission> permission();
  Future<NotificationPermission> requestPermission();

  /// Replaces everything previously scheduled with [reminders].
  Future<void> schedule(List<Reminder> reminders);

  Future<void> showNow(Reminder reminder);

  /// Reminders that fired while the app was open, for in-app display.
  Stream<Reminder> get fired;
}
