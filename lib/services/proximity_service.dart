import 'package:flutter/services.dart';

/// Keeps the screen off while the phone is held to the ear during a voice call
/// (Android proximity wake lock). No-op on other platforms.
class ProximityService {
  ProximityService._();

  static const MethodChannel _channel =
      MethodChannel('sekitarin/picture_in_picture');

  static Future<void> setEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('proximity', {'enable': enabled});
    } catch (_) {}
  }

  /// Keeps the display awake (video calls/speaker) instead of letting the
  /// system screen timeout turn it off.
  static Future<void> setScreenOn(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('keepScreenOn', {'enable': enabled});
    } catch (_) {}
  }
}
