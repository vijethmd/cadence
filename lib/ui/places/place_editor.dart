import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../domain/place.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<Place?> openPlaceEditor(BuildContext context, {Place? place}) =>
    showAdaptiveSheet<Place>(
      context,
      maxWidth: 560,
      builder: (_) => PlaceEditor(place: place),
    );

const placeEmojis = [
  '📍',
  '🏠',
  '🏢',
  '🏋️',
  '🛒',
  '🏫',
  '☕',
  '🏥',
  '🌳',
  '✈️',
  '🍽️',
  '⛽',
];

class PlaceEditor extends ConsumerStatefulWidget {
  const PlaceEditor({super.key, this.place});
  final Place? place;

  @override
  ConsumerState<PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends ConsumerState<PlaceEditor> {
  final _map = MapController();
  late final TextEditingController _name;
  final _search = TextEditingController();
  late String _emoji;
  late double _radius;
  LatLng? _point;
  bool _locating = false;
  bool _searching = false;
  String? _notice;
  bool _mapReady = false;

  bool get _isNew => widget.place == null;

  @override
  void initState() {
    super.initState();
    final place = widget.place;
    _name = TextEditingController(text: place?.name ?? '');
    _emoji = place?.emoji ?? '📍';
    _radius = place?.radius ?? 150;
    if (place != null) {
      _point = LatLng(place.lat, place.lng);
    } else {
      // Start on the user's position if we are already allowed to read it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _locate(silent: true),
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng point, {double zoom = 16}) {
    setState(() => _point = point);
    if (_mapReady) _map.move(point, zoom);
  }

  Future<void> _locate({bool silent = false}) async {
    final service = ref.read(locationServiceProvider);
    setState(() {
      _locating = true;
      _notice = null;
    });
    if (!silent) await service.request();
    final fix = await service.current();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (fix == null && !silent) {
        _notice = 'Could not get your location. Tap the map to drop a pin.';
      }
    });
    if (fix != null) _moveTo(LatLng(fix.lat, fix.lng));
  }

  /// Looks an address up with OpenStreetMap's Nominatim geocoder.
  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _notice = null;
    });
    try {
      final res = await http
          .get(
            Uri.https('nominatim.openstreetmap.org', '/search', {
              'q': query,
              'format': 'jsonv2',
              'limit': '1',
            }),
            // Nominatim's usage policy asks clients to identify themselves.
            headers: const {'User-Agent': 'Cadence/1.0 (planner app)'},
          )
          .timeout(const Duration(seconds: 12));
      final list = jsonDecode(res.body) as List;
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() => _notice = 'No results for "$query".');
      } else {
        final hit = list.first as Map;
        _moveTo(
          LatLng(
            double.parse(hit['lat'] as String),
            double.parse(hit['lon'] as String),
          ),
        );
        if (_name.text.trim().isEmpty) {
          _name.text = (hit['name'] as String?)?.trim().isNotEmpty ?? false
              ? hit['name'] as String
              : query;
        }
      }
    } catch (_) {
      if (mounted) setState(() => _notice = 'Search is unavailable right now.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _save() async {
    final point = _point;
    final name = _name.text.trim();
    if (point == null || name.isEmpty) return;
    final base = widget.place ?? Place(id: newId(), name: name, lat: 0, lng: 0);
    final saved = await ref
        .read(placesProvider.notifier)
        .save(
          base.copyWith(
            name: name,
            emoji: _emoji,
            lat: point.latitude,
            lng: point.longitude,
            radius: _radius,
          ),
        );
    if (mounted) Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final point = _point;
    final canSave = point != null && _name.text.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: _isNew ? 'New place' : 'Edit place',
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () {
                  ref.read(placesProvider.notifier).delete(widget.place!.id);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PopupMenuButton<String>(
                      tooltip: 'Icon',
                      onSelected: (e) => setState(() => _emoji = e),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          enabled: false,
                          child: SizedBox(
                            width: 200,
                            child: Wrap(
                              children: [
                                for (final e in placeEmojis)
                                  Tappable(
                                    padding: const EdgeInsets.all(8),
                                    onTap: () => Navigator.of(context).pop(e),
                                    child: Text(
                                      e,
                                      style: const TextStyle(fontSize: 22),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.hover,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _emoji,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _name,
                        autofocus: _isNew,
                        textCapitalization: TextCapitalization.words,
                        style: context.text.headlineSmall,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Name, e.g. Gym',
                          hintStyle: context.text.headlineSmall!.copyWith(
                            color: p.faint,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _runSearch(),
                        decoration: InputDecoration(
                          hintText: 'Search for an address',
                          prefixIcon: _searching
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : const Icon(Icons.search, size: 18),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _locating ? null : _locate,
                      icon: _locating
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location, size: 16),
                      label: const Text('Use mine'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 260,
                    child: Stack(
                      children: [
                        FlutterMap(
                          mapController: _map,
                          options: MapOptions(
                            initialCenter: point ?? const LatLng(20, 0),
                            initialZoom: point == null ? 1.5 : 16,
                            onMapReady: () {
                              _mapReady = true;
                              final pt = _point;
                              if (pt != null) _map.move(pt, 16);
                            },
                            onTap: (_, latLng) {
                              // From far out a tap is only a rough aim, so
                              // step closer instead of leaving a tiny pin.
                              final zoom = _map.camera.zoom;
                              if (zoom < 13) {
                                _moveTo(
                                  latLng,
                                  zoom: zoom + 4 > 15 ? 15 : zoom + 4,
                                );
                              } else {
                                setState(() => _point = latLng);
                              }
                            },
                            interactionOptions: const InteractionOptions(
                              flags:
                                  InteractiveFlag.all & ~InteractiveFlag.rotate,
                            ),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'dev.cadence.cadence',
                              maxZoom: 19,
                            ),
                            if (point != null) ...[
                              CircleLayer(
                                circles: [
                                  CircleMarker(
                                    point: point,
                                    radius: _radius,
                                    useRadiusInMeter: true,
                                    color: p.accent.withValues(alpha: 0.18),
                                    borderColor: p.accent,
                                    borderStrokeWidth: 2,
                                  ),
                                ],
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: point,
                                    width: 40,
                                    height: 40,
                                    alignment: Alignment.topCenter,
                                    child: const Icon(
                                      Icons.location_on,
                                      size: 40,
                                      color: Color(0xFF5B5BD6),
                                      shadows: [
                                        Shadow(
                                          blurRadius: 6,
                                          color: Colors.black38,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SimpleAttributionWidget(
                              source: Text('OpenStreetMap contributors'),
                            ),
                          ],
                        ),
                        if (point == null)
                          Positioned(
                            left: 12,
                            top: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: p.raised,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: p.border),
                              ),
                              child: Text(
                                'Tap the map to drop a pin',
                                style: context.text.labelMedium,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _notice!,
                      style: context.text.bodySmall!.copyWith(color: p.warning),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'Radius',
                      style: context.text.bodyMedium!.copyWith(color: p.muted),
                    ),
                    Expanded(
                      child: Slider(
                        value: _radius,
                        min: 50,
                        max: 1000,
                        onChanged: (v) =>
                            setState(() => _radius = (v / 10).round() * 10),
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        _radius >= 1000 ? '1 km' : '${_radius.round()} m',
                        textAlign: TextAlign.end,
                        style: context.text.labelLarge,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Divider(color: p.border),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: canSave ? _save : null,
                child: Text(_isNew ? 'Add place' : 'Save'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
