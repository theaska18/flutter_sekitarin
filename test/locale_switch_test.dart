import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sekitar_app/l10n/generated/app_localizations.dart';
import 'package:sekitar_app/state/locale_controller.dart';

class _MiniApp extends StatelessWidget {
  const _MiniApp();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: LocaleController.instance,
      builder: (context, _) => MaterialApp(
        locale: LocaleController.instance.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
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
        home: Builder(
          builder: (context) => Scaffold(
            body: Text(AppLocalizations.of(context).signIn),
          ),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('selecting a language rebuilds the app', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LocaleController.instance.select('id');
    await tester.pumpWidget(const _MiniApp());
    expect(find.text('Masuk'), findsOneWidget);

    await LocaleController.instance.select('en');
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);

    await LocaleController.instance.select(LocaleController.systemCode);
  });
}
