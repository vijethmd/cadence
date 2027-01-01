import 'package:flutter/material.dart';

const _goalIcons = <String, IconData>{
  'target': Icons.flag_outlined,
  'run': Icons.directions_run,
  'walk': Icons.directions_walk,
  'strength': Icons.fitness_center,
  'read': Icons.menu_book_outlined,
  'water': Icons.water_drop_outlined,
  'calm': Icons.self_improvement,
  'money': Icons.savings_outlined,
  'write': Icons.edit_outlined,
  'music': Icons.music_note_outlined,
  'food': Icons.restaurant_outlined,
  'sleep': Icons.bedtime_outlined,
  'bike': Icons.directions_bike,
  'swim': Icons.pool,
  'mind': Icons.psychology_outlined,
  'grow': Icons.eco_outlined,
  'speak': Icons.record_voice_over_outlined,
  'code': Icons.laptop_mac,
};

const _placeIcons = <String, IconData>{
  'pin': Icons.place_outlined,
  'home': Icons.home_outlined,
  'work': Icons.business_outlined,
  'gym': Icons.fitness_center,
  'shop': Icons.shopping_cart_outlined,
  'school': Icons.school_outlined,
  'cafe': Icons.local_cafe_outlined,
  'hospital': Icons.local_hospital_outlined,
  'park': Icons.park_outlined,
  'airport': Icons.flight,
  'restaurant': Icons.restaurant_outlined,
  'fuel': Icons.local_gas_station_outlined,
};

/// The icon for a goal's stored icon name.
IconData goalIcon(String key) => _goalIcons[key] ?? Icons.flag_outlined;

/// The icon for a place's stored icon name.
IconData placeIcon(String key) => _placeIcons[key] ?? Icons.place_outlined;
