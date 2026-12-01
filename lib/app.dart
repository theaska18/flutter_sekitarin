import 'package:flutter/material.dart';

import 'l10n/generated/app_localizations.dart';
import 'services/call_service.dart';
import 'state/locale_controller.dart';
import 'state/theme_controller.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/onboarding_gate.dart';
import 'ui/theme.dart';

class SekitarApp extends StatelessWidget {
  const SekitarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        ThemeController.instance,
        LocaleController.instance,
      ]),
      builder: (context, _) => MaterialApp(
        navigatorKey: CallService.navigatorKey,
        scaffoldMessengerKey: CallService.messengerKey,
        debugShowCheckedModeBanner: false,
        locale: LocaleController.instance.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        // A device language outside the shipped list uses English.
        localeListResolutionCallback: (locales, supported) {
          for (final locale in locales ?? const <Locale>[]) {
            for (final candidate in supported) {
              if (candidate.languageCode == locale.languageCode) {
                return candidate;
              }
            }
          }
          return const Locale(LocaleController.fallbackLanguage);
        },
        onGenerateTitle: (context) => AppLocalizations.of(context).appName,
        theme: buildSekitarTheme(Brightness.light),
        darkTheme: buildSekitarTheme(Brightness.dark),
        themeMode: ThemeController.instance.mode,
        home: const OnboardingGate(child: AuthGate()),
      ),
    );
  }
}
