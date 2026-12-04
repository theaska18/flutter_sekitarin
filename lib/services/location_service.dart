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
  static Future<LocationSample?> sample() async {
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
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationSample(
        latitude: position.latitude,
        longitude: position.longitude,
        mocked: position.isMocked,
        accuracyM: position.accuracy.isFinite
            ? position.accuracy.round()
            : null,
        speedMps: position.speed.isFinite ? position.speed : null,
        heading: position.heading.isFinite ? position.heading.round() : null,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<LatLng?> current() async {
    final reading = await sample();
    return reading?.point;
  }
}
