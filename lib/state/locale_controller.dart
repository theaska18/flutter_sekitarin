import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/ui_text.dart';

/// App language selection. `system` follows the device; unsupported device
/// languages fall back to English (see `SekitarApp.localeListResolutionCallback`).
class LocaleController extends ChangeNotifier {
  LocaleController._();

  static final LocaleController instance = LocaleController._();

  static const String systemCode = 'system';
  static const String fallbackLanguage = 'en';
  static const String _prefsKey = 'sekitar_locale';

  /// Languages shipped with the app. Keep in sync with `lib/l10n/app_*.arb`,
  /// the Settings picker and AGENTS.md. Remove entries when a language is no
  /// longer maintained.
  static const List<(String, String)> languages = [
    ('id', 'Bahasa Indonesia'),
    ('en', 'English'),
    ('ms', 'Bahasa Melayu'),
    ('th', 'ไทย'),
    ('es', 'Español'),
    ('zh', '中文（简体）'),
    ('ar', 'العربية'),
    ('ja', '日本語'),
    ('ko', '한국어'),
    ('hi', 'हिन्दी'),
    ('vi', 'Tiếng Việt'),
    ('de', 'Deutsch'),
    ('fr', 'Français'),
    ('pt', 'Português'),
    ('nl', 'Nederlands'),
    ('fil', 'Filipino'),
  ];

  String _code = systemCode;

  String get code => _code;

  static const List<String> supportedCodes = [
    'id',
    'en',
    'ms',
    'th',
    'es',
    'zh',
    'ar',
    'ja',
    'ko',
    'hi',
    'vi',
    'de',
    'fr',
    'pt',
    'nl',
    'fil',
  ];

  /// Language actually used: the chosen one, or the device language when it is
  /// shipped (English when it is not).
  String get effectiveLanguage {
    if (!followsSystem) return _code;
    final system = PlatformDispatcher.instance.locale.languageCode;
    return supportedCodes.contains(system) ? system : fallbackLanguage;
  }

  bool get followsSystem => _code == systemCode;

  Locale? get locale => followsSystem ? null : Locale(_code);

  static String nativeName(String code) {
    for (final entry in languages) {
      if (entry.$1 == code) return entry.$2;
    }
    return 'English';
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_prefsKey);
      if (stored != null &&
          (stored == systemCode ||
              languages.any((entry) => entry.$1 == stored))) {
        _code = stored;
      }
    } catch (_) {}
    UiText.languageCode = effectiveLanguage;
  }

  Future<void> select(String code) async {
    if (code != systemCode && !languages.any((entry) => entry.$1 == code)) {
      return;
    }
    if (_code == code) return;
    _code = code;
    UiText.languageCode = effectiveLanguage;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, code);
    } catch (_) {}
  }
}
