import 'reminder.dart';

Future<NotificationPermission> webNotificationPermission() async =>
    NotificationPermission.unsupported;

Future<NotificationPermission> requestWebNotificationPermission() async =>
    NotificationPermission.unsupported;

Future<void> showWebNotification(Reminder reminder) async {}
