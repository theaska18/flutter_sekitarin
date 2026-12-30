import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart' as f;
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' as m;
import 'package:provider/provider.dart';

import 'l10n/generated/app_localizations.dart';
import 'services/call_service.dart';
import 'services/live_host_service.dart';
import 'services/notification_sound.dart';
import 'services/push_service.dart';
import 'state/auth_store.dart';
import 'state/locale_controller.dart';
import 'state/theme_controller.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/auth/pin_setup_screen.dart';
import 'ui/chat/chat_wallpaper.dart';
import 'ui/fluent/theme.dart' as ft;
import 'ui/live/mini_live_window.dart';
import 'ui/onboarding_gate.dart';
import 'ui/theme.dart';
import 'ui/widgets/network_gate.dart';

class SekitarApp extends StatefulWidget {
  const SekitarApp({super.key});

  @override
  State<SekitarApp> createState() => _SekitarAppState();
}

class _SekitarAppState extends State<SekitarApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    // Drop decoded images first; the OS can then reclaim the graphics memory.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  f.ThemeMode _fluentThemeMode(m.ThemeMode mode) => switch (mode) {
        m.ThemeMode.light => f.ThemeMode.light,
        m.ThemeMode.dark => f.ThemeMode.dark,
        m.ThemeMode.system => f.ThemeMode.system,
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        ThemeController.instance,
        LocaleController.instance,
      ]),
      builder: (context, _) => DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) {
          final lightAccent = lightDynamic?.primary ?? ft.brandSeedColor;
          final darkAccent = darkDynamic?.primary ?? ft.brandSeedColor;
          return f.FluentApp(
            navigatorKey: CallService.navigatorKey,
            navigatorObservers: [liveHostRouteTracker],
            debugShowCheckedModeBanner: false,
            locale: LocaleController.instance.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              f.FluentLocalizations.delegate,
            ],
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
            onGenerateTitle: (context) =>
                AppLocalizations.of(context).appName,
            theme: ft.buildSekitarFluentTheme(
              m.Brightness.light,
              accentColor: lightAccent,
            ),
            darkTheme: ft.buildSekitarFluentTheme(
              m.Brightness.dark,
              accentColor: darkAccent,
            ),
            themeMode: _fluentThemeMode(ThemeController.instance.mode),
            builder: (context, child) {
              final fluentTheme = f.FluentTheme.of(context);
              final dark = fluentTheme.brightness == m.Brightness.dark;
              final accent = fluentTheme.accentColor.normal;
              final palette = ft.buildSekitarColors(
                accent,
                fluentTheme.brightness,
              );
              // Compatibility bridge: screens not yet migrated to Fluent keep
              // using the existing Material theme/colors inside FluentApp.
              final materialTheme = buildSekitarTheme(
                fluentTheme.brightness,
                colorScheme: dark ? darkDynamic : lightDynamic,
              );
              return ft.SekitarPaletteScope(
                colors: palette,
                child: m.Theme(
                  data: materialTheme,
                  child: m.ScaffoldMessenger(
                    key: CallService.messengerKey,
                    child: m.Directionality(
                      textDirection:
                          Directionality.maybeOf(context) ??
                          m.TextDirection.ltr,
                      child: NetworkGate(
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (_) {
                            try {
                              NotificationSound.stopOrderLoop();
                              if (context.read<AuthStore>().signedIn) {
                                PushService.requestWebPermission();
                              }
                            } catch (_) {}
                          },
                          child: ChatWallpaper(
                            child: Stack(
                              children: [
                                PinGate(
                                  child: child ?? const SizedBox.shrink(),
                                ),
                                const Positioned.fill(child: MiniLiveWindow()),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            home: const OnboardingGate(child: AuthGate()),
          );
        },
      ),
    );
  }
}
