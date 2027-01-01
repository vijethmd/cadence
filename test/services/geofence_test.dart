import 'package:cadence/core/geo.dart';
import 'package:cadence/core/hlc.dart';
import 'package:cadence/domain/place.dart';
import 'package:cadence/domain/task.dart';
import 'package:cadence/services/location/geofence.dart';
import 'package:flutter_test/flutter_test.dart';

// Roughly 111 m per 0.001 degrees of latitude.
const gym = Place(
  id: 'gym',
  name: 'Gym',
  emoji: '🏋️',
  lat: 12.9700,
  lng: 77.5900,
  radius: 150,
);
const far = (lat: 12.9800, lng: 77.5900); // ~1.1 km north
const edge = (
  lat: 12.97145,
  lng: 77.5900,
); // ~161 m: outside, inside the margin
const inside = (lat: 12.9704, lng: 77.5900); // ~44 m

void main() {
  test('haversine matches a known distance', () {
    // Bengaluru to Mysuru is about 127 km in a straight line.
    final km = haversineMeters(12.9716, 77.5946, 12.2958, 76.6394) / 1000;
    expect(km, closeTo(127, 3));
  });

  group('engine', () {
    List<GeofenceEvent> at(
      GeofenceEngine e,
      ({double lat, double lng}) p, {
      double accuracy = 10,
    }) => e.update(
      lat: p.lat,
      lng: p.lng,
      accuracy: accuracy,
      places: const [gym],
    );

    test('the first fix only establishes position', () {
      final e = GeofenceEngine();
      expect(at(e, inside), isEmpty);
      expect(e.inside['gym'], isTrue);
    });

    test('walking in fires arrive, walking out fires leave', () {
      final e = GeofenceEngine();
      at(e, far);
      final arrive = at(e, inside);
      expect(arrive.single.entered, isTrue);
      expect(arrive.single.place.id, 'gym');
      expect(at(e, inside), isEmpty, reason: 'staying put is not an event');
      expect(at(e, far).single.entered, isFalse);
    });

    test('jitter at the boundary does not bounce in and out', () {
      final e = GeofenceEngine();
      at(e, far);
      at(e, inside);
      expect(at(e, edge), isEmpty, reason: 'still within the exit margin');
      expect(at(e, inside), isEmpty);
    });

    test('a vague fix is ignored', () {
      final e = GeofenceEngine();
      at(e, far);
      expect(at(e, inside, accuracy: 900), isEmpty);
      expect(e.inside['gym'], isFalse);
    });

    test(
      'restored state means a restart at the place is not a new arrival',
      () {
        final e = GeofenceEngine(inside: {'gym': true});
        expect(at(e, inside), isEmpty);
      },
    );

    test('forgets places that no longer exist', () {
      final e = GeofenceEngine(inside: {'gone': true});
      at(e, far);
      expect(e.inside.keys, ['gym']);
    });
  });

  group('reminders', () {
    final now = DateTime(2027, 1, 5, 18);
    const arrive = GeofenceEvent(gym, entered: true);
    const leave = GeofenceEvent(gym, entered: false);

    Task t(
      String id, {
      DateTime? date,
      PlaceTrigger trigger = PlaceTrigger.arrive,
      String place = 'gym',
      RepeatRule repeat = RepeatRule.none,
    }) => Task(
      id: id,
      title: 'Leg day',
      createdAt: DateTime(2027),
      date: date,
      placeId: place,
      placeTrigger: trigger,
      repeat: repeat,
    );

    test('arriving prompts for anytime tasks tied to the place', () {
      final r = locationReminders(
        event: arrive,
        tasks: [t('a')],
        now: now,
      ).single;
      expect(r.title, 'Leg day');
      expect(r.body, '🏋️ You arrived at Gym');
    });

    test('only the matching trigger fires', () {
      final tasks = [t('a'), t('b', trigger: PlaceTrigger.leave)];
      expect(
        locationReminders(event: arrive, tasks: tasks, now: now).single.key,
        startsWith('place:a@'),
      );
      final out = locationReminders(
        event: leave,
        tasks: tasks,
        now: now,
      ).single;
      expect(out.key, startsWith('place:b@'));
      expect(out.body, '🏋️ You left Gym');
    });

    test('dated tasks prompt on their day or when overdue, not before', () {
      final tasks = [
        t('today', date: DateTime(2027, 1, 5)),
        t('overdue', date: DateTime(2027, 1, 2)),
        t('future', date: DateTime(2027, 1, 9)),
        t('habit', date: DateTime(2027, 1, 1), repeat: RepeatRule.daily),
      ];
      final keys = locationReminders(
        event: arrive,
        tasks: tasks,
        now: now,
      ).map((r) => r.key.split('@').first);
      expect(keys, ['place:today', 'place:overdue', 'place:habit']);
    });

    test(
      'finished tasks, other places and repeats the same day stay quiet',
      () {
        final done = t(
          'done',
        ).withMark(null, TaskStatus.done, const Hlc(1, 0, 'a'));
        final first = locationReminders(
          event: arrive,
          tasks: [
            done,
            t('other', place: 'office'),
            t('a'),
          ],
          now: now,
        );
        expect(first.map((r) => r.key), ['place:a@2027-01-05']);
        final again = locationReminders(
          event: arrive,
          tasks: [t('a')],
          now: now,
          alreadyFired: {first.single.key},
        );
        expect(again, isEmpty);
      },
    );
  });
}
