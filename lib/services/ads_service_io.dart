import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob initialization with Google UMP consent (EEA/UK).
class AdsService {
  static bool _initialized = false;

  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static const String androidTestBanner = 'ca-app-pub-3940256099942544/6300978111';
  static const String iosTestBanner = 'ca-app-pub-3940256099942544/2934735716';
  static const String androidProductionBanner =
      'ca-app-pub-5680796902898091/4850364665';

  static const String _androidBanner = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
  );
  static const String _iosBanner = String.fromEnvironment('ADMOB_BANNER_IOS');

  static String get bannerUnitId {
    final configured = Platform.isIOS ? _iosBanner : _androidBanner;
    if (configured.isNotEmpty) return configured;
    if (Platform.isAndroid) return androidProductionBanner;
    // iOS production unit not supplied yet: keep Google's test unit.
    return iosTestBanner;
  }

  static Future<void> init() async {
    if (!supported || _initialized) return;
    _initialized = true;
    try {
      final consent = ConsentInformation.instance;
      consent.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
          if (await consent.canRequestAds()) {
            await MobileAds.instance.initialize();
          }
        },
        (_) async {
          await MobileAds.instance.initialize();
        },
      );
    } catch (_) {}
  }
}
