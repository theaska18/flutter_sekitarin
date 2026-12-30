import 'package:flutter/foundation.dart';

/// Desktop clients (browser or native macOS/Windows/Linux) share the web
/// experience: QR-only login, keyboard 6-box PIN, external payment browser and
/// no CallKit/background-GPS/push plugin.
bool get isDesktopClient =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.linux;

/// Platform value stored in `sek_device.platform`.
String get clientPlatform {
  if (kIsWeb) return 'web';
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return 'ios';
    case TargetPlatform.macOS:
      return 'macos';
    case TargetPlatform.windows:
      return 'windows';
    case TargetPlatform.linux:
      return 'linux';
    case TargetPlatform.android:
    case TargetPlatform.fuchsia:
      return 'android';
  }
}

/// True only for native macOS/Windows/Linux (not the browser).
bool get isNativeDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);
