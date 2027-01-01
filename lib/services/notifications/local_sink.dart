import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder.dart';

/// Hands the schedule to the operating system, so reminders arrive even
/// when the app is closed. Used on Android, iOS and macOS.
class LocalNotificationSink implements ReminderSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _fired = StreamController<Reminder>.broadcast();
  bool _ready = false;

  static const _android = AndroidNotificationDetails(
    'reminders',
    'Reminders',
    channelDescription: 'Event, task and goal reminders',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
  );
  static const _darwin = DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
  );
  static const _details = NotificationDetails(
    android: _android,
    iOS: _darwin,
    macOS: _darwin,
  );

  AndroidFlutterLocalNotificationsPlugin? get _androidImpl => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Stream<Reminder> get fired => _fired.stream;

  @override
  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Unknown zone name: fall back to UTC maths, which is still correct
      // because reminders are converted from absolute instants.
    }
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: darwin,
        macOS: darwin,
      ),
    );
    _ready = true;
  }

  @override
  Future<NotificationPermission> permission() async {
    if (!_ready) return NotificationPermission.notDetermined;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final enabled = await _androidImpl?.areNotificationsEnabled();
        return enabled ?? false
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      case TargetPlatform.iOS:
        final o = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return o?.isEnabled ?? false
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      case TargetPlatform.macOS:
        final o = await _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return o?.isEnabled ?? false
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      default:
        return NotificationPermission.unsupported;
    }
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    if (!_ready) return NotificationPermission.notDetermined;
    bool? granted;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        granted = await _androidImpl?.requestNotificationsPermission();
      case TargetPlatform.iOS:
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      case TargetPlatform.macOS:
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      default:
        return NotificationPermission.unsupported;
    }
    return granted ?? false
        ? NotificationPermission.granted
        : NotificationPermission.denied;
  }

  @override
  Future<void> schedule(List<Reminder> reminders) async {
    if (!_ready) return;
    await _plugin.cancelAllPendingNotifications();
    // Exact delivery needs a permission the user can revoke; fall back to
    // inexact alarms rather than failing to schedule at all.
    final exact =
        defaultTargetPlatform != TargetPlatform.android ||
        (await _androidImpl?.canScheduleExactNotifications() ?? false);
    for (final r in reminders) {
      try {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.key,
          scheduledDate: tz.TZDateTime.from(r.when, tz.local),
          notificationDetails: _details,
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (e) {
        debugPrint('Could not schedule ${r.key}: $e');
      }
    }
  }

  @override
  Future<void> showNow(Reminder reminder) async {
    if (!_ready) return;
    await _plugin.show(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      payload: reminder.key,
      notificationDetails: _details,
    );
  }
}
