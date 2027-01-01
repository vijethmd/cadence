import 'package:cadence/domain/goal.dart';
import 'package:cadence/domain/icon_keys.dart';
import 'package:cadence/domain/place.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the stored icon name', () {
    expect(readIconKey({'icon': 'run'}, defaultGoalIcon), 'run');
  });

  test('converts the emoji saved by version 1.0', () {
    expect(readIconKey({'emoji': '\u{1F45F}'}, defaultGoalIcon), 'walk');
    // Some emoji carry a trailing variation selector.
    expect(
      readIconKey({'emoji': '\u{1F3CB}\u{FE0F}'}, defaultPlaceIcon),
      'gym',
    );
  });

  test('falls back for anything unknown or missing', () {
    expect(readIconKey({'emoji': '\u{1F9C0}'}, defaultGoalIcon), 'target');
    expect(readIconKey({}, defaultPlaceIcon), 'pin');
  });

  test('goals and places keep their icon through JSON', () {
    final goal = Goal.fromJson({
      'id': 'g',
      'title': 'Steps',
      'target': 100,
      'deadline': '2027-01-31',
      'emoji': '\u{1F3C3}',
    });
    expect(goal.icon, 'run');
    expect(Goal.fromJson(goal.toJson()).icon, 'run');

    final place = Place.fromJson({
      'id': 'p',
      'name': 'Home',
      'lat': 1.0,
      'lng': 2.0,
      'emoji': '\u{1F3E0}',
    });
    expect(place.icon, 'home');
    expect(Place.fromJson(place.toJson()).icon, 'home');
  });
}
