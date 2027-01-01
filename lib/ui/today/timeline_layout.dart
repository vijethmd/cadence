import '../../domain/task.dart';

const minutesPerDay = 24 * 60;

/// Where one timed occurrence sits on a day's timeline.
class PlacedEvent {
  const PlacedEvent({
    required this.occurrence,
    required this.start,
    required this.end,
    required this.column,
    required this.columns,
  });

  final Occurrence occurrence;

  /// Minutes after midnight, as drawn. [end] is stretched so that very short
  /// tasks are still tall enough to read and tap.
  final int start;
  final int end;

  /// Events that overlap share the width: this one takes slot [column] of
  /// [columns].
  final int column;
  final int columns;
}

/// Lays out the timed occurrences of one day the way calendar apps do:
/// events that overlap in time sit side by side, each group using as few
/// columns as it needs.
List<PlacedEvent> layoutDay(
  Iterable<Occurrence> occurrences, {
  int defaultDuration = 30,
  int minVisual = 24,
}) {
  final spans = <({Occurrence occ, int start, int end})>[];
  for (final o in occurrences) {
    final startMinutes = o.task.startMinutes;
    if (startMinutes == null) continue;
    final start = startMinutes.clamp(0, minutesPerDay - minVisual);
    final length = o.task.durationMinutes ?? defaultDuration;
    final end = (start + (length < minVisual ? minVisual : length)).clamp(
      start + minVisual,
      minutesPerDay,
    );
    spans.add((occ: o, start: start, end: end));
  }
  spans.sort((a, b) {
    if (a.start != b.start) return a.start.compareTo(b.start);
    if (a.end != b.end) return b.end.compareTo(a.end);
    return a.occ.task.createdAt.compareTo(b.occ.task.createdAt);
  });

  final placed = <PlacedEvent>[];
  var group = <({Occurrence occ, int start, int end, int column})>[];
  var columnEnds = <int>[];
  var groupEnd = 0;

  void flush() {
    for (final e in group) {
      placed.add(
        PlacedEvent(
          occurrence: e.occ,
          start: e.start,
          end: e.end,
          column: e.column,
          columns: columnEnds.length,
        ),
      );
    }
    group = [];
    columnEnds = [];
  }

  for (final s in spans) {
    if (group.isNotEmpty && s.start >= groupEnd) flush();
    var column = columnEnds.indexWhere((end) => end <= s.start);
    if (column == -1) {
      column = columnEnds.length;
      columnEnds.add(s.end);
    } else {
      columnEnds[column] = s.end;
    }
    group.add((occ: s.occ, start: s.start, end: s.end, column: column));
    if (s.end > groupEnd) groupEnd = s.end;
  }
  flush();
  return placed;
}
