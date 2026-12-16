import 'proximity_service.dart';

/// Reference-counted "keep screen on" for features such as live streaming.
/// Multiple features can hold the screen awake at once; the flag is cleared
/// only when the last holder releases it.
class ScreenAwake {
  ScreenAwake._();

  static final Set<String> _holders = <String>{};

  static Future<void> acquire(String tag) async {
    final wasEmpty = _holders.isEmpty;
    _holders.add(tag);
    if (wasEmpty) await ProximityService.setScreenOn(true);
  }

  static Future<void> release(String tag) async {
    _holders.remove(tag);
    if (_holders.isEmpty) await ProximityService.setScreenOn(false);
  }

  static bool get isHeld => _holders.isNotEmpty;
}
