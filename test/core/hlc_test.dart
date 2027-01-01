import 'package:cadence/core/hlc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stamps from one clock always increase, even if time stands still', () {
    final clock = HlcClock('a', wallClock: () => 1000);
    final first = clock.now();
    final second = clock.now();
    expect(second > first, isTrue);
    expect(second.millis, 1000);
    expect(second.counter, 1);
  });

  test('observing a remote stamp from the future keeps local writes ahead', () {
    final clock = HlcClock('a', wallClock: () => 1000);
    const remote = Hlc(5000, 3, 'b');
    clock.observe(remote);
    expect(clock.now() > remote, isTrue);
  });

  test('string form round-trips and sorts like compareTo', () {
    const a = Hlc(999, 0, 'x');
    const b = Hlc(1000, 0, 'a');
    const c = Hlc(1000, 17, 'a');
    expect(Hlc.parse(c.toString()), c);
    expect(a.toString().compareTo(b.toString()), lessThan(0));
    expect(b.toString().compareTo(c.toString()), lessThan(0));
    expect(Hlc.parse(null), Hlc.zero);
    expect(Hlc.parse('garbage'), Hlc.zero);
  });

  test('ties on time and counter are broken by node id', () {
    expect(const Hlc(1, 0, 'b') > const Hlc(1, 0, 'a'), isTrue);
  });
}
