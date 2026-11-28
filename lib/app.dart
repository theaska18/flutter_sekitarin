import 'package:flutter/material.dart';

import 'services/call_service.dart';
import 'state/theme_controller.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/theme.dart';

class SekitarApp extends StatelessWidget {
  const SekitarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Sekitarin',
        navigatorKey: CallService.navigatorKey,
        scaffoldMessengerKey: CallService.messengerKey,
        debugShowCheckedModeBanner: false,
        theme: buildSekitarTheme(Brightness.light),
        darkTheme: buildSekitarTheme(Brightness.dark),
        themeMode: ThemeController.instance.mode,
        home: const AuthGate(),
      ),
    );
  }
}
