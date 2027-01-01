import 'package:cadence/domain/task.dart';
import 'package:cadence/ui/today/timeline_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2027, 1, 4);
  var seq = 0;

  Occurrence at(String id, int start, [int? duration]) => Occurrence(
    Task(
      id: id,
      title: id,
      createdAt: DateTime(2027, 1, 1, 0, 0, seq++),
      date: day,
      startMinutes: start,
      durationMinutes: duration,
    ),
    day,
  );

  PlacedEvent find(List<PlacedEvent> placed, String id) =>
      placed.singleWhere((e) => e.occurrence.task.id == id);

  test('events that do not overlap each take the full width', () {
    final placed = layoutDay([at('a', 9 * 60, 60), at('b', 10 * 60, 60)]);
    expect(placed.map((e) => e.columns), everyElement(1));
    expect(find(placed, 'b').start, 600);
    expect(find(placed, 'b').end, 660);
  });

  test('overlapping events sit side by side', () {
    final placed = layoutDay([at('a', 9 * 60, 90), at('b', 9 * 60 + 30, 60)]);
    expect(find(placed, 'a').column, 0);
    expect(find(placed, 'b').column, 1);
    expect(placed.map((e) => e.columns), everyElement(2));
  });

  test('a column is reused once its event has ended', () {
    // a: 9-11, b: 9-10, c: 10-11 fits under b.
    final placed = layoutDay([
      at('a', 540, 120),
      at('b', 540, 60),
      at('c', 600, 60),
    ]);
    expect(find(placed, 'a').column, 0);
    expect(find(placed, 'b').column, 1);
    expect(find(placed, 'c').column, 1);
    expect(placed.map((e) => e.columns), everyElement(2));
  });

  test('a later group is laid out on its own', () {
    final placed = layoutDay([
      at('a', 540, 60),
      at('b', 540, 60),
      at('c', 780, 60),
    ]);
    expect(find(placed, 'a').columns, 2);
    expect(find(placed, 'c').columns, 1);
    expect(find(placed, 'c').column, 0);
  });

  test('tasks without a length get a default and a readable minimum', () {
    final placed = layoutDay([at('a', 600), at('b', 700, 5)]);
    expect(find(placed, 'a').end - find(placed, 'a').start, 30);
    expect(find(placed, 'b').end - find(placed, 'b').start, 24);
  });

  test('a task at the very end of the day stays inside the grid', () {
    final e = layoutDay([at('a', 23 * 60 + 59)]).single;
    expect(e.end, minutesPerDay);
    expect(e.end - e.start, greaterThanOrEqualTo(24));
  });

  test('all-day tasks are left out', () {
    final allDay = Occurrence(
      Task(id: 'x', title: 'x', createdAt: DateTime(2027), date: day),
      day,
    );
    expect(layoutDay([allDay]), isEmpty);
  });
}
