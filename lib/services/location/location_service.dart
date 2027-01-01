import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationAccess { always, whileInUse, denied, deniedForever, off, unknown }

class Fix {
  const Fix(this.lat, this.lng, this.accuracy);
  final double lat;
  final double lng;
  final double accuracy;
}

/// Thin wrapper over the platform location APIs, so the rest of the app
/// (and the tests) never touch the plugin directly.
class LocationService {
  Future<LocationAccess> access() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAccess.off;
      }
      return _map(await Geolocator.checkPermission());
    } catch (_) {
      return LocationAccess.unknown;
    }
  }

  Future<LocationAccess> request() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAccess.off;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return _map(permission);
    } catch (_) {
      return LocationAccess.unknown;
    }
  }

  /// True where a second, GPS-only provider exists to fall back on.
  ///
  /// Android's default (fused) provider refuses to work when the user
  /// declines Google's "Location Accuracy" prompt. The platform's own
  /// location manager still does, so it is tried whenever fused fails.
  bool get _hasFallback =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<Fix?> current() async {
    Future<Fix?> attempt(LocationSettings settings) async {
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: settings,
        );
        return Fix(p.latitude, p.longitude, p.accuracy);
      } catch (_) {
        return null;
      }
    }

    final fix = await attempt(
      const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    if (fix != null || !_hasFallback) return fix;
    return attempt(
      AndroidSettings(
        accuracy: LocationAccuracy.high,
        forceLocationManager: true,
        timeLimit: const Duration(seconds: 20),
      ),
    );
  }

  /// Continuous fixes. On Android this runs as a foreground service with a
  /// persistent notification so place reminders keep working while the app
  /// is in the background; on iOS it uses background location updates.
  Stream<Fix> watch() {
    if (!_hasFallback) return _positions(_settings()).map(_toFix);
    // Start on Google's fused provider. It can fail, or never answer at all
    // when its accuracy prompt was declined, so if it errors or stays silent
    // we carry on with the platform's own location manager.
    late StreamController<Fix> out;
    StreamSubscription<Position>? sub;
    Timer? watchdog;
    void listen({required bool gpsOnly}) {
      var gotFix = false;
      // The plugin hands back its current stream until that one is fully
      // cancelled, so wait for the cancel before asking with new settings.
      Future<void> fallBack() async {
        watchdog?.cancel();
        await sub?.cancel();
        if (!out.isClosed && out.hasListener) listen(gpsOnly: true);
      }

      sub = _positions(_settings(gpsOnly: gpsOnly)).listen(
        (p) {
          gotFix = true;
          watchdog?.cancel();
          out.add(_toFix(p));
        },
        onError: (Object e) {
          if (gpsOnly) {
            out.addError(e);
          } else {
            fallBack();
          }
        },
      );
      if (!gpsOnly) {
        watchdog = Timer(firstFixTimeout, () {
          if (!gotFix) fallBack();
        });
      }
    }

    out = StreamController<Fix>(
      onListen: () => listen(gpsOnly: false),
      onCancel: () {
        watchdog?.cancel();
        return sub?.cancel();
      },
    );
    return out.stream;
  }

  /// How long the fused provider gets to produce a first fix.
  static const firstFixTimeout = Duration(seconds: 20);

  Stream<Position> _positions(LocationSettings settings) =>
      Geolocator.getPositionStream(locationSettings: settings);

  Fix _toFix(Position p) => Fix(p.latitude, p.longitude, p.accuracy);

  LocationSettings _settings({bool gpsOnly = false}) {
    const distanceFilter = 30;
    if (kIsWeb) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter,
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
          forceLocationManager: gpsOnly,
          intervalDuration: const Duration(seconds: 30),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Place reminders are on',
            notificationText:
                'Cadence is watching for the places tied to your tasks.',
            notificationChannelName: 'Place reminders',
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
          activityType: ActivityType.other,
          pauseLocationUpdatesAutomatically: true,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: false,
        );
      default:
        return const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
        );
    }
  }

  Future<void> openSettings() => Geolocator.openAppSettings();

  LocationAccess _map(LocationPermission p) => switch (p) {
    LocationPermission.always => LocationAccess.always,
    LocationPermission.whileInUse => LocationAccess.whileInUse,
    LocationPermission.denied => LocationAccess.denied,
    LocationPermission.deniedForever => LocationAccess.deniedForever,
    LocationPermission.unableToDetermine => LocationAccess.unknown,
  };
}
