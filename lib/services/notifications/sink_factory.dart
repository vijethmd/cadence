import 'package:flutter/foundation.dart';

import 'local_sink.dart';
import 'reminder.dart';
import 'timer_sink.dart';
import 'web_notify_stub.dart'
    if (dart.library.js_interop) 'web_notify_web.dart';

/// Picks the delivery mechanism for the current platform.
ReminderSink createReminderSink() {
  if (kIsWeb) {
    return TimerSink(
      present: showWebNotification,
      permission: webNotificationPermission,
      requestPermission: requestWebNotificationPermission,
    );
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      return LocalNotificationSink();
    default:
      return TimerSink();
  }
}
