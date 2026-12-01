import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android picture-in-picture helper used by the in-call screen so the back
/// button can shrink the call into the system mini window.
class PipService {
  PipService._();

  static const MethodChannel _channel =
      MethodChannel('sekitarin/picture_in_picture');

  /// True while the activity is rendered in the Android PiP window.
  static final ValueNotifier<bool> inPip = ValueNotifier<bool>(false);

  static bool _listening = false;

  static void ensureListening() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pipModeChanged') {
        inPip.value = call.arguments == true;
      }
      return null;
    });
  }

  static Future<bool> isSupported() async {
    try {
      final value = await _channel.invokeMethod<bool>('isSupported');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shrinks the app into picture-in-picture. Returns false when the platform
  /// does not support it (iOS, older Android) or the call is not allowed.
  static Future<bool> enter({bool landscape = false}) async {
    try {
      final value = await _channel.invokeMethod<bool>('enter', {
        'landscape': landscape,
      });
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Brings the activity back to the foreground (used when a call is accepted
  /// from a heads-up notification while the app is in the background).
  static Future<bool> bringToFront() async {
    try {
      final value = await _channel.invokeMethod<bool>('bringToFront');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Finishes the native CallKit incoming-call page if it is open.
  static Future<void> dismissCallkitPage() async {
    try {
      await _channel.invokeMethod<bool>('dismissCallkitPage');
    } catch (_) {}
  }

  /// Finishes the activity when it is running in picture-in-picture so the
  /// mini window disappears as soon as the call ends.
  static Future<void> closeIfInPip() async {
    try {
      await _channel.invokeMethod<bool>('closeIfInPip');
    } catch (_) {}
  }

  /// When enabled, swiping home or locking the phone during a call moves the
  /// app into the mini call window automatically (Android 12+).
  static Future<void> setAutoEnter(bool enabled, {bool? landscape}) async {
    try {
      await _channel.invokeMethod<void>('setAutoEnter', {
        'enabled': enabled,
        if (landscape != null) 'landscape': landscape,
      });
    } catch (_) {}
  }
}
