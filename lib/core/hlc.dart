/// Hybrid logical clock.
///
/// Every write to a synced record is stamped with an [Hlc]. Comparing two
/// stamps gives a total order that follows wall-clock time when device clocks
/// agree and still stays monotonic and deterministic when they do not, which is
/// what makes last-writer-wins merging safe across devices.
class Hlc implements Comparable<Hlc> {
  const Hlc(this.millis, this.counter, this.node);

  final int millis;
  final int counter;
  final String node;

  static const zero = Hlc(0, 0, '');

  factory Hlc.parse(String? raw) {
    if (raw == null || raw.isEmpty) return zero;
    final parts = raw.split(':');
    if (parts.length < 3) return zero;
    return Hlc(
      int.tryParse(parts[0]) ?? 0,
      int.tryParse(parts[1], radix: 16) ?? 0,
      parts.sublist(2).join(':'),
    );
  }

  @override
  int compareTo(Hlc other) {
    if (millis != other.millis) return millis.compareTo(other.millis);
    if (counter != other.counter) return counter.compareTo(other.counter);
    return node.compareTo(other.node);
  }

  bool operator >(Hlc other) => compareTo(other) > 0;
  bool operator <(Hlc other) => compareTo(other) < 0;

  @override
  bool operator ==(Object other) =>
      other is Hlc &&
      other.millis == millis &&
      other.counter == counter &&
      other.node == node;

  @override
  int get hashCode => Object.hash(millis, counter, node);

  /// Fixed-width so the string form sorts the same way as [compareTo].
  @override
  String toString() =>
      '${millis.toString().padLeft(15, '0')}:'
      '${counter.toRadixString(16).padLeft(4, '0')}:$node';
}

/// Issues monotonically increasing [Hlc] stamps for one device.
class HlcClock {
  HlcClock(this.node, {int Function()? wallClock})
    : _wallClock = wallClock ?? (() => DateTime.now().millisecondsSinceEpoch);

  final String node;
  final int Function() _wallClock;
  Hlc _last = Hlc.zero;

  Hlc now() {
    final wall = _wallClock();
    _last = wall > _last.millis
        ? Hlc(wall, 0, node)
        : Hlc(_last.millis, _last.counter + 1, node);
    return _last;
  }

  /// Folds in a stamp seen from another device so later local writes always
  /// order after everything this device has already observed.
  void observe(Hlc remote) {
    if (remote > _last) _last = Hlc(remote.millis, remote.counter, node);
  }
}
