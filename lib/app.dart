import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart';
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
import 'ui/fluent/theme.dart';
import 'ui/live/mini_live_window.dart';
import 'ui/onboarding_gate.dart';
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        ThemeController.instance,
        LocaleController.instance,
      ]),
      builder: (context, _) => DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) {
          final lightAccent = lightDynamic?.primary ?? brandSeedColor;
          final darkAccent = darkDynamic?.primary ?? brandSeedColor;
          return FluentApp(
            navigatorKey: CallService.navigatorKey,
            navigatorObservers: [liveHostRouteTracker],
            debugShowCheckedModeBanner: false,
            locale: LocaleController.instance.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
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
            theme: buildSekitarFluentTheme(
              Brightness.light,
              accentColor: lightAccent,
            ),
            darkTheme: buildSekitarFluentTheme(
              Brightness.dark,
              accentColor: darkAccent,
            ),
            themeMode: ThemeController.instance.mode,
            builder: (context, child) {
              final fluentTheme = FluentTheme.of(context);
              final palette = buildSekitarColors(
                fluentTheme.accentColor.normal,
                fluentTheme.brightness,
              );
              return SekitarPaletteScope(
                colors: palette,
                child: Directionality(
                  textDirection:
                      Directionality.maybeOf(context) ?? TextDirection.ltr,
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
                            PinGate(child: child ?? const SizedBox.shrink()),
                            const Positioned.fill(child: MiniLiveWindow()),
                          ],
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
