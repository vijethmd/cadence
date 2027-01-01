import '../../core/dates.dart';
import '../../core/geo.dart';
import '../../domain/place.dart';
import '../../domain/task.dart';
import '../notifications/reminder.dart';

class GeofenceEvent {
  const GeofenceEvent(this.place, {required this.entered});
  final Place place;
  final bool entered;
}

/// Turns a stream of position fixes into enter/exit events for saved places.
///
/// Pure state machine with no plugin dependencies. A fix only counts as an
/// exit once it is clearly outside the radius (hysteresis), so GPS jitter at
/// the boundary does not produce a burst of arrive/leave reminders.
class GeofenceEngine {
  GeofenceEngine({Map<String, bool>? inside}) : inside = {...?inside};

  /// Last known inside/outside state per place id; persist between runs so
  /// restarting the app while at a place does not count as arriving again.
  final Map<String, bool> inside;

  static const exitMargin = 1.2;

  /// Fixes vaguer than this cannot tell us which side of a fence we are on.
  static const maxUsefulAccuracy = 250.0;

  List<GeofenceEvent> update({
    required double lat,
    required double lng,
    required Iterable<Place> places,
    double accuracy = 0,
  }) {
    if (accuracy > maxUsefulAccuracy) return const [];
    final events = <GeofenceEvent>[];
    final seen = <String>{};
    for (final place in places) {
      seen.add(place.id);
      final distance = haversineMeters(lat, lng, place.lat, place.lng);
      final was = inside[place.id];
      final bool now;
      if (distance <= place.radius) {
        now = true;
      } else if (distance > place.radius * exitMargin) {
        now = false;
      } else {
        now = was ?? false;
      }
      inside[place.id] = now;
      // The first fix for a place only establishes where we are.
      if (was != null && was != now) {
        events.add(GeofenceEvent(place, entered: now));
      }
    }
    inside.removeWhere((id, _) => !seen.contains(id));
    return events;
  }
}

/// Reminders to show for a geofence [event]: pending tasks tied to that
/// place with a matching trigger that are relevant today.
///
/// [alreadyFired] holds reminder keys shown earlier, so each task prompts at
/// most once a day per place however often the fence is crossed.
List<Reminder> locationReminders({
  required GeofenceEvent event,
  required Iterable<Task> tasks,
  required DateTime now,
  Set<String> alreadyFired = const {},
}) {
  final today = dateOnly(now);
  final wanted = event.entered ? PlaceTrigger.arrive : PlaceTrigger.leave;
  final out = <Reminder>[];
  for (final task in tasks) {
    if (task.deleted || task.placeId != event.place.id) continue;
    if (task.placeTrigger != wanted) continue;
    final bool relevant;
    if (task.isAnytime) {
      relevant = task.statusOn(null) == TaskStatus.pending;
    } else if (task.occursOn(today)) {
      relevant = task.statusOn(today) == TaskStatus.pending;
    } else {
      // An overdue one-off is still worth prompting for.
      relevant =
          task.repeat == RepeatRule.none &&
          task.date!.isBefore(today) &&
          task.statusOn(task.date) == TaskStatus.pending;
    }
    if (!relevant) continue;
    final key = 'place:${task.id}@${dayKey(today)}';
    if (alreadyFired.contains(key)) continue;
    out.add(
      Reminder(
        key: key,
        title: task.title,
        body: event.entered
            ? '${event.place.emoji} You arrived at ${event.place.name}'
            : '${event.place.emoji} You left ${event.place.name}',
        when: now,
      ),
    );
  }
  return out;
}
