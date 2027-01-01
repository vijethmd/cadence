import 'dart:async';

import 'package:cadence/core/hlc.dart';
import 'package:cadence/data/database.dart';
import 'package:cadence/data/kv_store.dart';
import 'package:cadence/data/sync/sync_backend.dart';
import 'package:cadence/services/notifications/reminder.dart';

/// An in-memory stand-in for the remote document, shared by fake devices.
class FakeRemote implements SyncBackend {
  String content = '';
  int version = 0;
  int pulls = 0;
  int fullPulls = 0;
  int pushes = 0;
  Object? failWith;

  @override
  Future<RemoteDoc?> pull({String? etag}) async {
    if (failWith != null) throw failWith!;
    pulls++;
    if (etag == '$version') return null;
    fullPulls++;
    return RemoteDoc(content, etag: '$version');
  }

  @override
  Future<void> push(String content) async {
    if (failWith != null) throw failWith!;
    pushes++;
    version++;
    this.content = content;
  }
}

/// One simulated device: its own storage and its own clock.
Database device(String id, {int Function()? wallClock}) =>
    Database(MemoryKvStore(), HlcClock(id, wallClock: wallClock));

class RecordingSink implements ReminderSink {
  final shown = <Reminder>[];
  List<Reminder> scheduled = const [];
  var permissionState = NotificationPermission.granted;
  final _fired = StreamController<Reminder>.broadcast();

  @override
  Stream<Reminder> get fired => _fired.stream;

  @override
  Future<void> init() async {}

  @override
  Future<NotificationPermission> permission() async => permissionState;

  @override
  Future<NotificationPermission> requestPermission() async =>
      permissionState = NotificationPermission.granted;

  @override
  Future<void> schedule(List<Reminder> reminders) async =>
      scheduled = reminders;

  @override
  Future<void> showNow(Reminder reminder) async {
    shown.add(reminder);
    _fired.add(reminder);
  }
}
