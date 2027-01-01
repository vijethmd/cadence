import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'reminder.dart';

bool get _supported => globalContext.has('Notification');

NotificationPermission _map(String value) => switch (value) {
  'granted' => NotificationPermission.granted,
  'denied' => NotificationPermission.denied,
  _ => NotificationPermission.notDetermined,
};

Future<NotificationPermission> webNotificationPermission() async => _supported
    ? _map(web.Notification.permission)
    : NotificationPermission.unsupported;

/// Must be called from a user gesture or browsers will refuse to prompt.
Future<NotificationPermission> requestWebNotificationPermission() async {
  if (!_supported) return NotificationPermission.unsupported;
  final result = await web.Notification.requestPermission().toDart;
  return _map(result.toDart);
}

Future<void> showWebNotification(Reminder reminder) async {
  if (!_supported || web.Notification.permission != 'granted') return;
  try {
    web.Notification(
      reminder.title,
      web.NotificationOptions(
        body: reminder.body,
        tag: reminder.key,
        icon: 'icons/Icon-192.png',
      ),
    );
  } catch (_) {
    // Some mobile browsers only allow notifications from a service worker;
    // the in-app banner still shows.
  }
}
