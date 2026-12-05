import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Last position that was successfully shown on the map, cached in memory and
/// on disk so screens can open at the user's area instead of a hardcoded city.
class LastLocation {
  static const _latKey = 'sekitar_last_location_lat';
  static const _lngKey = 'sekitar_last_location_lng';

  /// In-memory copy loaded once during startup.
  static LatLng? cached;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble(_latKey);
      final lng = prefs.getDouble(_lngKey);
      if (lat != null && lng != null) {
        cached = LatLng(lat, lng);
      }
    } catch (_) {
      // A missing cache only means the map starts on the fallback view.
    }
  }

  static Future<void> save(LatLng point) async {
    cached = point;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_latKey, point.latitude);
      await prefs.setDouble(_lngKey, point.longitude);
    } catch (_) {
      // Best effort: the next fix will try again.
    }
  }
}
