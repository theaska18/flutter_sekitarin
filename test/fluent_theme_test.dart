import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/fluent/theme.dart';

void main() {
  test('Fluent theme keeps light and dark brightness', () {
    final light = buildSekitarFluentTheme(Brightness.light);
    final dark = buildSekitarFluentTheme(Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
  });

  test('Fluent theme uses dynamic accent with ByDerr fallback', () {
    final fallback = buildSekitarFluentTheme(Brightness.light);
    expect(fallback.accentColor.normal, brandSeedColor);

    const dynamicAccent = Color(0xFF006B5E);
    final dynamicTheme = buildSekitarFluentTheme(
      Brightness.light,
      accentColor: dynamicAccent,
    );
    expect(dynamicTheme.accentColor.normal, dynamicAccent);
  });

  test('semantic palette harmonizes with the accent and keeps roles', () {
    const accent = Color(0xFF006B5E);
    final palette = buildSekitarColors(accent, Brightness.light);
    expect(palette.info, accent);
    expect(palette.danger, isNot(equals(const Color(0xFFDC2626))));
    expect(
      palette.success,
      const Color(0xFF16A34A).harmonizeWith(accent),
    );
  });
}
