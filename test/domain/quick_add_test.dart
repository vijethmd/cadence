import 'package:cadence/domain/quick_add.dart';
import 'package:cadence/domain/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Friday 1 January 2027, mid-morning.
  final now = DateTime(2027, 1, 1, 10);
  QuickAdd parse(String s) => parseQuickAdd(s, now: now);

  test('plain text is just a title', () {
    final q = parse('Buy milk');
    expect(q.title, 'Buy milk');
    expect(q.hasDetails, isFalse);
  });

  test('understands a full sentence', () {
    final q = parse('Gym tomorrow 6pm for 45 min every week @gym');
    expect(q.title, 'Gym');
    expect(q.date, DateTime(2027, 1, 2));
    expect(q.startMinutes, 18 * 60);
    expect(q.durationMinutes, 45);
    expect(q.repeat, RepeatRule.weekly);
    expect(q.placeName, 'gym');
  });

  test('times', () {
    expect(parse('Standup at 9:30am').startMinutes, 9 * 60 + 30);
    expect(parse('Lunch 12pm').startMinutes, 12 * 60);
    expect(parse('Flight 12am').startMinutes, 0);
    expect(parse('Review 14:15').startMinutes, 14 * 60 + 15);
    expect(
      parse('Call at 5').startMinutes,
      17 * 60,
      reason: 'bare hour means afternoon',
    );
    expect(parse('Run at 9').startMinutes, 9 * 60);
    expect(parse('Nap at noon').startMinutes, 12 * 60);
    expect(parse('Call mom tonight').startMinutes, 20 * 60);
  });

  test('a time without a day means today', () {
    expect(parse('Standup 9am').date, DateTime(2027, 1, 1));
  });

  test('dates', () {
    expect(parse('Pay rent today').date, DateTime(2027, 1, 1));
    expect(parse('Dentist in 3 days').date, DateTime(2027, 1, 4));
    expect(parse('Trip in 2 weeks').date, DateTime(2027, 1, 15));
    expect(parse('Report on monday').date, DateTime(2027, 1, 4));
    expect(
      parse('Party friday').date,
      DateTime(2027, 1, 1),
      reason: 'today is Friday',
    );
    expect(parse('Party next friday').date, DateTime(2027, 1, 8));
    expect(parse('Taxes on 15 apr').date, DateTime(2027, 4, 15));
    expect(parse('Birthday march 3rd').date, DateTime(2027, 3, 3));
  });

  test('recurrence', () {
    expect(parse('Read 20 pages daily').repeat, RepeatRule.daily);
    expect(parse('Standup every weekday 9am').repeat, RepeatRule.weekdays);
    expect(parse('Rent monthly').repeat, RepeatRule.monthly);
    final q = parse('Yoga every tuesday 7am');
    expect(q.repeat, RepeatRule.weekly);
    expect(q.date, DateTime(2027, 1, 5));
    expect(q.title, 'Yoga');
  });

  test('durations', () {
    expect(parse('Deep work for 2 hours').durationMinutes, 120);
    expect(parse('Walk for 1.5h').durationMinutes, 90);
  });

  test('does not mangle words that merely contain keywords', () {
    expect(parse('Buy sunscreen').title, 'Buy sunscreen');
    expect(parse('Email Monday.com support').title, isNotEmpty);
    expect(parse('Fix bug 1234').startMinutes, isNull);
    expect(parse('Order 2 pizzas').date, isNull);
  });

  test('never returns an invalid date', () {
    expect(parse('Thing on 31 feb').date, isNull);
  });
}
