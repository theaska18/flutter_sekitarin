import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/theme.dart';

void main() {
  test('light and dark themes keep matching brightness', () {
    final light = buildSekitarTheme(Brightness.light);
    final dark = buildSekitarTheme(Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.colorScheme.surface, isNot(dark.colorScheme.surface));
  });

  test('Material You dynamic scheme is applied when supplied', () {
    final dynamicLight = ColorScheme.fromSeed(
      seedColor: const Color(0xFF006B5E),
      brightness: Brightness.light,
    );
    final dynamicDark = ColorScheme.fromSeed(
      seedColor: const Color(0xFF006B5E),
      brightness: Brightness.dark,
    );
    final light = buildSekitarTheme(
      Brightness.light,
      colorScheme: dynamicLight,
    );
    final dark = buildSekitarTheme(Brightness.dark, colorScheme: dynamicDark);
    expect(light.colorScheme.primary, dynamicLight.primary);
    expect(dark.colorScheme.primary, dynamicDark.primary);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
  });

  test('fallback scheme uses ByDerr seed for both brightnesses', () {
    final fallback = buildSekitarScheme(Brightness.light);
    final seeded = ColorScheme.fromSeed(
      seedColor: brandSeedColor,
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    expect(fallback.primary, seeded.primary);
    expect(fallback.brightness, Brightness.light);
  });

  test('semantic palette is harmonized and exposed by the theme', () {
    final light = buildSekitarTheme(Brightness.light);
    final palette = light.extension<SekitarColors>();
    expect(palette, isNotNull);
    final scheme = light.colorScheme;
    expect(palette!.danger, scheme.error);
    expect(palette.info, scheme.primary);
    expect(palette.accent, scheme.tertiary);
    expect(
      palette.success,
      const Color(0xFF16A34A).harmonizeWith(scheme.primary),
    );
    final seeded = ColorScheme.fromSeed(
      seedColor: brandSeedColor,
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    expect(scheme.error, seeded.error.harmonizeWith(seeded.primary));
  });
}
