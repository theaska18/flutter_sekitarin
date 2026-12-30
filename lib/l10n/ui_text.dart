import 'package:flutter/widgets.dart';

import 'modules/auth_strings.dart';
import 'modules/home_strings.dart';
import 'modules/chat_strings.dart';
import 'modules/feed_strings.dart';
import 'modules/profile_strings.dart';
import 'modules/orders_strings.dart';
import 'modules/contacts_strings.dart';
import 'modules/calls_strings.dart';
import 'modules/map_strings.dart';
import 'modules/common_strings.dart';
import 'modules/identity_strings.dart';
import 'modules/onboarding_strings.dart';
import 'modules/live_strings.dart';
import 'modules/business_strings.dart';
import 'modules/safety_strings.dart';

/// Transitional translator for legacy UI strings that have not been moved to
/// `AppLocalizations` yet. Keys are the original Indonesian text so screens can
/// be migrated module by module without regenerating the ARB files.
///
/// Use `AppLocalizations` for new code; move strings here to ARB when a module
/// is fully migrated.
class UiText {
  /// Language used by helpers without a BuildContext (time-ago labels…).
  static String languageCode = 'id';

  /// Locale used for number/currency formatting (e.g. `id_ID`, `en_US`).
  static String moneyLocale = 'id_ID';

  static final List<Map<String, Map<String, String>>> _tables = [
    authStrings,
    homeStrings,
    chatStrings,
    feedStrings,
    profileStrings,
    ordersStrings,
    contactsStrings,
    callsStrings,
    mapStrings,
    commonStrings,
    identityStrings,
    onboardingStrings,
    liveStrings,
    businessStrings,
    safetyStrings,
  ];

  /// Like [t] but for helpers without a context (no rebuild dependency).
  static String global(String source, [List<String>? args]) {
    var value = source;
    for (final table in _tables) {
      final entry = table[source];
      if (entry == null) continue;
      final translated = entry[languageCode];
      if (translated != null && translated.isNotEmpty) {
        value = translated;
        break;
      }
      final fallback = entry['en'];
      if (fallback != null && fallback.isNotEmpty) {
        value = fallback;
        break;
      }
    }
    if (args != null) {
      for (var i = 0; i < args.length; i++) {
        value = value.replaceAll('{$i}', args[i]);
      }
    }
    return value;
  }

  static String t(BuildContext context, String source, [List<String>? args]) {
    final code = Localizations.localeOf(context).languageCode;
    var value = source;
    for (final table in _tables) {
      final entry = table[source];
      if (entry == null) continue;
      final translated = entry[code];
      if (translated != null && translated.isNotEmpty) {
        value = translated;
        break;
      }
      final fallback = entry['en'];
      if (fallback != null && fallback.isNotEmpty) {
        value = fallback;
        break;
      }
    }
    if (args != null) {
      for (var i = 0; i < args.length; i++) {
        value = value.replaceAll('{$i}', args[i]);
      }
    }
    return value;
  }
}
