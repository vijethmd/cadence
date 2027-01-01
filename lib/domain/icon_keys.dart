/// Goals and places carry the name of an icon rather than a picture, so the
/// same record draws natively on every device.
const defaultGoalIcon = 'target';
const defaultPlaceIcon = 'pin';

const goalIconKeys = [
  'target',
  'run',
  'walk',
  'strength',
  'read',
  'water',
  'calm',
  'money',
  'write',
  'music',
  'food',
  'sleep',
  'bike',
  'swim',
  'mind',
  'grow',
  'speak',
  'code',
];

const placeIconKeys = [
  'pin',
  'home',
  'work',
  'gym',
  'shop',
  'school',
  'cafe',
  'hospital',
  'park',
  'airport',
  'restaurant',
  'fuel',
];

/// Records saved by version 1.0 stored an emoji. Code points of the first
/// character map to the icon that replaced it.
const _legacy = {
  0x1F3AF: 'target',
  0x1F3C3: 'run',
  0x1F45F: 'walk',
  0x1F4AA: 'strength',
  0x1F4DA: 'read',
  0x1F4A7: 'water',
  0x1F9D8: 'calm',
  0x1F4B0: 'money',
  0x270D: 'write',
  0x1F3B8: 'music',
  0x1F957: 'food',
  0x1F634: 'sleep',
  0x1F6B4: 'bike',
  0x1F3CA: 'swim',
  0x1F9E0: 'mind',
  0x1F331: 'grow',
  0x1F5E3: 'speak',
  0x1F4BB: 'code',
  0x1F4CD: 'pin',
  0x1F3E0: 'home',
  0x1F3E2: 'work',
  0x1F3CB: 'gym',
  0x1F6D2: 'shop',
  0x1F3EB: 'school',
  0x2615: 'cafe',
  0x1F3E5: 'hospital',
  0x1F333: 'park',
  0x2708: 'airport',
  0x1F37D: 'restaurant',
  0x26FD: 'fuel',
};

/// Reads the icon name from a stored record, converting a 1.0 emoji.
String readIconKey(Map<String, dynamic> json, String fallback) {
  final icon = json['icon'];
  if (icon is String && icon.isNotEmpty) return icon;
  final emoji = json['emoji'];
  if (emoji is String && emoji.isNotEmpty) {
    return _legacy[emoji.runes.first] ?? fallback;
  }
  return fallback;
}
