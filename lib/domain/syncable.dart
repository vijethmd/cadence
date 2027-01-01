import '../core/hlc.dart';

/// A record that can be merged across devices.
///
/// [mergeWith] must be deterministic and commutative: two devices that have
/// seen the same pair of versions must arrive at the same result no matter
/// which one merges first.
abstract interface class Syncable<T> {
  String get id;
  Hlc get hlc;
  bool get deleted;
  Map<String, dynamic> toJson();
  T stamped(Hlc hlc, {bool? deleted});
  T mergeWith(T other);
}

const unset = Object();
