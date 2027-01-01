import 'package:cadence/services/notifications/reminder.dart';
import 'package:cadence/services/notifications/timer_sink.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Reminder at(String key, DateTime when) =>
      Reminder(key: key, title: key, body: '', when: when);

  test('fires each reminder at its time, in order', () {
    fakeAsync((async) {
      final start = DateTime(2027, 1, 1, 12);
      final presented = <String>[];
      final sink = TimerSink(
        clock: () => start.add(async.elapsed),
        present: (r) async => presented.add(r.key),
      );
      final inApp = <String>[];
      sink.fired.listen((r) => inApp.add(r.key));
      sink.schedule([
        at('later', start.add(const Duration(hours: 3))),
        at('soon', start.add(const Duration(minutes: 5))),
      ]);

      async.elapse(const Duration(minutes: 4));
      expect(presented, isEmpty);
      async.elapse(const Duration(minutes: 2));
      expect(presented, ['soon']);
      async.elapse(const Duration(hours: 3));
      expect(presented, ['soon', 'later']);
      expect(inApp, ['soon', 'later']);
      sink.dispose();
    });
  });

  test('rescheduling replaces what was pending', () {
    fakeAsync((async) {
      final start = DateTime(2027, 1, 1, 12);
      final presented = <String>[];
      final sink = TimerSink(
        clock: () => start.add(async.elapsed),
        present: (r) async => presented.add(r.key),
      );
      sink.schedule([at('old', start.add(const Duration(minutes: 5)))]);
      sink.schedule([at('new', start.add(const Duration(minutes: 10)))]);
      async.elapse(const Duration(minutes: 11));
      expect(presented, ['new']);
      sink.dispose();
    });
  });

  test(
    'after a long sleep, stale reminders are dropped and recent ones shown',
    () {
      var now = DateTime(2027, 1, 1, 12);
      final presented = <String>[];
      final sink = TimerSink(
        clock: () => now,
        present: (r) async => presented.add(r.key),
      );
      sink.schedule([
        at('hours-ago', now.add(const Duration(minutes: 1))),
        at('just-now', now.add(const Duration(hours: 5))),
      ]);
      // The laptop slept; no timers ran. The app resumes and ticks once.
      now = now.add(const Duration(hours: 5, minutes: 2));
      sink.tick();
      expect(presented, ['just-now']);
      sink.dispose();
    },
  );
}
