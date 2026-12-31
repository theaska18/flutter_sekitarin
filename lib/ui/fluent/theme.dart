import 'package:dynamic_color/dynamic_color.dart' show ColorHarmonization;
import 'package:fluent_ui/fluent_ui.dart';

/// ByDerr brand seed used when the OS does not provide a dynamic accent.
const brandSeedColor = Color(0xFF1D4ED8);

/// Semantic and custom accent colors for the Fluent 2 theme.
///
/// Standard Fluent controls use [FluentThemeData.accentColor]. Colors with
/// app-specific meaning (success/verified, warning/promo, danger, info, accent,
/// muted) live here, harmonized with the active accent color.
@immutable
class SekitarColors {
  const SekitarColors({
    required this.success,
    required this.successText,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningBright,
    required this.warningStrong,
    required this.warningContainer,
    required this.warningBorder,
    required this.onWarningContainer,
    required this.warningBody,
    required this.warningIcon,
    required this.danger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.dangerOverlay,
    required this.muted,
    required this.info,
    required this.accent,
  });

  final Color success;
  final Color successText;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningBright;
  final Color warningStrong;
  final Color warningContainer;
  final Color warningBorder;
  final Color onWarningContainer;
  final Color warningBody;
  final Color warningIcon;
  final Color danger;
  final Color dangerContainer;
  final Color onDangerContainer;
  final Color dangerOverlay;
  final Color muted;
  final Color info;
  final Color accent;

  factory SekitarColors.fromAccent(Color accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    Color h(Color color) => color.harmonizeWith(accent);
    final theme = FluentThemeData(brightness: brightness);
    final error = h(dark ? const Color(0xFFFF8A80) : const Color(0xFFDC2626));
    return SekitarColors(
      success: h(dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A)),
      successText: h(dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D)),
      successContainer:
          h(dark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7)),
      onSuccessContainer:
          h(dark ? const Color(0xFFDCFCE7) : const Color(0xFF052E16)),
      warning: h(dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
      warningBright: h(const Color(0xFFF59E0B)),
      warningStrong: h(dark ? const Color(0xFFF59E0B) : const Color(0xFFD97706)),
      warningContainer:
          h(dark ? const Color(0xFF3A2E12) : const Color(0xFFFFF3CD)),
      warningBorder: h(dark ? const Color(0xFF8A6A1F) : const Color(0xFFF0C36D)),
      onWarningContainer:
          h(dark ? const Color(0xFFFDE68A) : const Color(0xFF5C4200)),
      warningBody: h(dark ? const Color(0xFFE8D9A8) : const Color(0xFF6B5200)),
      warningIcon: h(dark ? const Color(0xFFFBBF24) : const Color(0xFF8A5A00)),
      danger: error,
      dangerContainer: h(dark ? const Color(0xFF4A2323) : const Color(0xFFFFDAD6)),
      onDangerContainer:
          h(dark ? const Color(0xFFFFDAD6) : const Color(0xFF370001)),
      dangerOverlay: h(const Color(0xFF991B1B)),
      muted: theme.resources.textFillColorSecondary,
      info: accent,
      accent: h(const Color(0xFF7C3AED)),
    );
  }

  /// Builds the palette for a [FluentThemeData] accent color.
  factory SekitarColors.ofTheme(FluentThemeData theme) =>
      SekitarColors.fromAccent(theme.accentColor.normal, theme.brightness);
}

/// Provides [SekitarColors] to the widget tree without depending on Material's
/// `ThemeExtension` API.
class SekitarPaletteScope extends InheritedWidget {
  const SekitarPaletteScope({
    super.key,
    required this.colors,
    required super.child,
  });

  final SekitarColors colors;

  static SekitarColors of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<SekitarPaletteScope>();
    if (scope != null) return scope.colors;
    return SekitarColors.ofTheme(FluentTheme.of(context));
  }

  @override
  bool updateShouldNotify(SekitarPaletteScope oldWidget) =>
      colors != oldWidget.colors;
}

extension SekitarThemeContext on BuildContext {
  /// Semantic colors harmonized with the active Fluent accent.
  SekitarColors get sekitar => SekitarPaletteScope.of(this);

  /// The active Fluent theme data.
  FluentThemeData get sekitarTheme => FluentTheme.of(this);
}

/// Material You dynamic accent bridged into Fluent's accent system.
Color buildSekitarAccent({Color? dynamicPrimary}) =>
    dynamicPrimary ?? brandSeedColor;

SekitarColors buildSekitarColors(Color accent, Brightness brightness) =>
    SekitarColors.fromAccent(accent, brightness);

FluentThemeData buildSekitarFluentTheme(
  Brightness brightness, {
  Color? accentColor,
}) {
  final accent = buildSekitarAccent(dynamicPrimary: accentColor);
  return FluentThemeData(
    brightness: brightness,
    accentColor: accent.toAccentColor(),
    visualDensity: VisualDensity.compact,
    // Keep every page transparent so the global ChatWallpaper motif shows
    // through; opaque surfaces (map, calls, live, receipts) paint their own.
    scaffoldBackgroundColor: Colors.transparent,
  );
}

/// Opaque list/panel surface blended from Fluent card + mica colors so lists
/// never show the global wallpaper behind them.
Color sekitarSolidSurface(BuildContext context) {
  final theme = FluentTheme.of(context);
  return Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
}
