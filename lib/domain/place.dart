import 'icon_keys.dart';
import '../core/hlc.dart';
import 'syncable.dart';

/// A saved location that tasks can be tied to.
class Place implements Syncable<Place> {
  const Place({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.radius = 150,
    this.icon = defaultPlaceIcon,
    this.hlc = Hlc.zero,
    this.deleted = false,
  });

  @override
  final String id;
  final String name;

  /// Name of the icon, see `icon_keys.dart`.
  final String icon;
  final double lat;
  final double lng;

  /// Geofence radius in metres.
  final double radius;
  @override
  final Hlc hlc;
  @override
  final bool deleted;

  Place copyWith({
    String? name,
    String? icon,
    double? lat,
    double? lng,
    double? radius,
    Hlc? hlc,
    bool? deleted,
  }) => Place(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    radius: radius ?? this.radius,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
  );

  @override
  Place stamped(Hlc hlc, {bool? deleted}) =>
      copyWith(hlc: hlc, deleted: deleted);

  @override
  Place mergeWith(Place other) => other.hlc > hlc ? other : this;

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'lat': lat,
    'lng': lng,
    'radius': radius,
    'hlc': hlc.toString(),
    if (deleted) 'deleted': true,
  };

  factory Place.fromJson(Map<String, dynamic> json) => Place(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    icon: readIconKey(json, defaultPlaceIcon),
    lat: (json['lat'] as num?)?.toDouble() ?? 0,
    lng: (json['lng'] as num?)?.toDouble() ?? 0,
    radius: (json['radius'] as num?)?.toDouble() ?? 150,
    hlc: Hlc.parse(json['hlc'] as String?),
    deleted: json['deleted'] == true,
  );
}
