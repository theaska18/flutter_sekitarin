import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'l10n/generated/app_localizations.dart';
import 'services/call_service.dart';
import 'services/notification_sound.dart';
import 'services/push_service.dart';
import 'services/live_host_service.dart';
import 'state/auth_store.dart';
import 'state/locale_controller.dart';
import 'state/theme_controller.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/onboarding_gate.dart';
import 'ui/chat/chat_wallpaper.dart';
import 'ui/theme.dart';
import 'ui/auth/pin_setup_screen.dart';
import 'ui/widgets/network_gate.dart';
import 'ui/live/mini_live_window.dart';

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
        builder: (lightDynamic, darkDynamic) => MaterialApp(
          navigatorKey: CallService.navigatorKey,
          navigatorObservers: [liveHostRouteTracker],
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
          builder: (context, child) => Directionality(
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
          theme: buildSekitarTheme(
            Brightness.light,
            colorScheme: lightDynamic,
          ),
          darkTheme: buildSekitarTheme(
            Brightness.dark,
            colorScheme: darkDynamic,
          ),
          themeMode: ThemeController.instance.mode,
          home: const OnboardingGate(child: AuthGate()),
        ),
      ),
    );
  }
}
