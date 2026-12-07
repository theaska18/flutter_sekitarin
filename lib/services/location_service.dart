import 'dart:io' show Platform;

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// One GPS reading plus the flags needed for anti-spoofing.
class LocationSample {
  const LocationSample({
    required this.latitude,
    required this.longitude,
    required this.mocked,
    this.accuracyM,
    this.speedMps,
    this.heading,
  });

  final double latitude;
  final double longitude;

  /// True when Android reports a mock provider (fake GPS app).
  final bool mocked;
  final int? accuracyM;
  final double? speedMps;
  final int? heading;

  LatLng get point => LatLng(latitude, longitude);
}

class LocationService {
  /// Fresh, high-accuracy fix used for orders and anti-spoof checks.
  static Future<LocationSample?> sample() => _read(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );

  /// High-accuracy fix for turn-by-turn navigation (best sensor mode).
  static Future<LocationSample?> navigation() => _read(
        accuracy: LocationAccuracy.bestForNavigation,
        timeLimit: const Duration(seconds: 5),
      );

  /// Continuous high-accuracy updates used while turn-by-turn navigation is
  /// active. Falls back to an empty stream when permission or GPS is missing.
  static Stream<LocationSample> navigationStream() async* {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final settings = Platform.isAndroid
          ? AndroidSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              distanceFilter: 1,
              intervalDuration: const Duration(seconds: 1),
              forceLocationManager: false,
            )
          : AppleSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              distanceFilter: 1,
              activityType: ActivityType.otherNavigation,
              pauseLocationUpdatesAutomatically: false,
              showBackgroundLocationIndicator: false,
            );
      yield* Geolocator.getPositionStream(locationSettings: settings)
          .map(_fromPosition);
    } catch (_) {
      // The caller falls back to periodic fixes.
    }
  }

  /// Fast, lower-accuracy fix for centring the map or the order start point.
  static Future<LocationSample?> quick() => _read(
        accuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 6),
      );

  /// Last position the OS already knows about: instant, may be a few minutes
  /// old, and never triggers a permission prompt.
  static Future<LocationSample?> lastKnown() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      return _fromPosition(position);
    } catch (_) {
      return null;
    }
  }

  static Future<LocationSample?> _read({
    required LocationAccuracy accuracy,
    required Duration timeLimit,
  }) async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: timeLimit,
        ),
      );
      return _fromPosition(position);
    } catch (_) {
      return null;
    }
  }

  static LocationSample _fromPosition(Position position) {
    return LocationSample(
      latitude: position.latitude,
      longitude: position.longitude,
      mocked: position.isMocked,
      accuracyM: position.accuracy.isFinite ? position.accuracy.round() : null,
      speedMps: position.speed.isFinite ? position.speed : null,
      heading: position.heading.isFinite ? position.heading.round() : null,
    );
  }

  static Future<LatLng?> current() async {
    final reading = await sample();
    return reading?.point;
  }
}
