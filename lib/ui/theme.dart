import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';

/// ByDerr brand seed used when the platform does not provide a Material You
/// dynamic palette (iOS, older Android, web, or unsupported desktop themes).
const brandSeedColor = Color(0xFF1D4ED8);

/// Semantic and custom accent colors for the current Material You theme.
///
/// The standard Material roles come from [ColorScheme]. Colors that carry
/// meaning outside Material (verified/success, promo/warning, danger, map and
/// live accents) live here so widgets never need to hardcode hex values. They
/// are harmonized with the dynamic primary color so they stay cohesive on any
/// wallpaper while preserving their semantic hue.
@immutable
class SekitarColors extends ThemeExtension<SekitarColors> {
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

  factory SekitarColors.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    Color h(Color color) => color.harmonizeWith(scheme.primary);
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
      danger: scheme.error,
      dangerContainer: scheme.errorContainer,
      onDangerContainer: scheme.onErrorContainer,
      dangerOverlay: h(const Color(0xFF991B1B)),
      muted: scheme.onSurfaceVariant,
      info: scheme.primary,
      accent: scheme.tertiary,
    );
  }

  @override
  SekitarColors copyWith({
    Color? success,
    Color? successText,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningBright,
    Color? warningStrong,
    Color? warningContainer,
    Color? warningBorder,
    Color? onWarningContainer,
    Color? warningBody,
    Color? warningIcon,
    Color? danger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? dangerOverlay,
    Color? muted,
    Color? info,
    Color? accent,
  }) {
    return SekitarColors(
      success: success ?? this.success,
      successText: successText ?? this.successText,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningBright: warningBright ?? this.warningBright,
      warningStrong: warningStrong ?? this.warningStrong,
      warningContainer: warningContainer ?? this.warningContainer,
      warningBorder: warningBorder ?? this.warningBorder,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      warningBody: warningBody ?? this.warningBody,
      warningIcon: warningIcon ?? this.warningIcon,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      dangerOverlay: dangerOverlay ?? this.dangerOverlay,
      muted: muted ?? this.muted,
      info: info ?? this.info,
      accent: accent ?? this.accent,
    );
  }

  @override
  SekitarColors lerp(ThemeExtension<SekitarColors>? other, double t) {
    if (other is! SekitarColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return SekitarColors(
      success: l(success, other.success),
      successText: l(successText, other.successText),
      successContainer: l(successContainer, other.successContainer),
      onSuccessContainer: l(onSuccessContainer, other.onSuccessContainer),
      warning: l(warning, other.warning),
      warningBright: l(warningBright, other.warningBright),
      warningStrong: l(warningStrong, other.warningStrong),
      warningContainer: l(warningContainer, other.warningContainer),
      warningBorder: l(warningBorder, other.warningBorder),
      onWarningContainer: l(onWarningContainer, other.onWarningContainer),
      warningBody: l(warningBody, other.warningBody),
      warningIcon: l(warningIcon, other.warningIcon),
      danger: l(danger, other.danger),
      dangerContainer: l(dangerContainer, other.dangerContainer),
      onDangerContainer: l(onDangerContainer, other.onDangerContainer),
      dangerOverlay: l(dangerOverlay, other.dangerOverlay),
      muted: l(muted, other.muted),
      info: l(info, other.info),
      accent: l(accent, other.accent),
    );
  }
}

extension SekitarThemeContext on BuildContext {
  /// Semantic/custom colors harmonized with the active Material You scheme.
  SekitarColors get sekitar {
    final theme = Theme.of(this);
    return theme.extension<SekitarColors>() ??
        SekitarColors.fromScheme(theme.colorScheme);
  }
}

/// Material You scheme for a brightness. Falls back to the ByDerr brand seed
/// when no OS-provided dynamic palette is available. Error colors are
/// harmonized with the dynamic primary color like other custom colors.
ColorScheme buildSekitarScheme(
  Brightness brightness, {
  ColorScheme? dynamicScheme,
}) {
  final ColorScheme base;
  if (dynamicScheme != null && dynamicScheme.brightness == brightness) {
    base = dynamicScheme;
  } else {
    base = ColorScheme.fromSeed(
      seedColor: brandSeedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
  }
  return base.harmonized();
}

ThemeData buildSekitarTheme(Brightness brightness, {ColorScheme? colorScheme}) {
  final scheme = buildSekitarScheme(brightness, dynamicScheme: colorScheme);
  return ThemeData(
    extensions: [SekitarColors.fromScheme(scheme)],
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    // The app-wide ChatWallpaper sits behind the Navigator; transparent
    // scaffolds let every page show the subtle doodle pattern.
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface.withValues(alpha: 0.94),
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface.withValues(alpha: 0.96),
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 13,
        height: 1.35,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
    ),
    popupMenuTheme: PopupMenuThemeData(
      // Rows are already compact (height 40); keep the outer padding thin so
      // popup menus do not look airy.
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      // Slightly translucent so the global ChatWallpaper stays visible
      // behind card-based lists (notifications, orders, settings, profil).
      color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: EdgeInsets.zero,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: scheme.onSurfaceVariant,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      isDense: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      labelStyle: const TextStyle(fontSize: 13),
      floatingLabelStyle: const TextStyle(fontSize: 12),
      hintStyle: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant.withValues(alpha: 0.72)),
      helperStyle: TextStyle(fontSize: 11, height: 1.2, color: scheme.onSurfaceVariant),
      errorStyle: TextStyle(fontSize: 11, height: 1.2, color: scheme.error),
      prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 36),
      suffixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 36),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
      ),
    ),
  );
}


/// Material bridge themed with Fluent 2 resources while screens are migrated
/// to native Fluent widgets. Uses square-ish corners, Fluent surfaces/accent,
/// and Fluent typography/scale instead of Material 3 rounded styling.
ThemeData buildFluentBridgeTheme(fluent.FluentThemeData fluentTheme) {
  final brightness = fluentTheme.brightness;
  final accent = fluentTheme.accentColor.normal;
  final resources = fluentTheme.resources;
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  ).copyWith(
    primary: accent,
    onPrimary: accent.basedOnLuminance(),
    secondary: accent,
    onSecondary: accent.basedOnLuminance(),
    surface: fluentTheme.micaBackgroundColor,
    onSurface: resources.textFillColorPrimary,
    onSurfaceVariant: resources.textFillColorSecondary,
    outline: resources.controlStrokeColorDefault,
    outlineVariant: resources.dividerStrokeColorDefault,
    surfaceContainerLowest: dark ? const Color(0xFF1C1C1C) : const Color(0xFFFBFBFB),
    surfaceContainerLow: dark ? const Color(0xFF252525) : const Color(0xFFF6F6F6),
    surfaceContainer: fluentTheme.cardColor,
    surfaceContainerHigh: dark ? const Color(0xFF2D2D2D) : const Color(0xFFF0F0F0),
    surfaceContainerHighest: dark ? const Color(0xFF333333) : const Color(0xFFE8E8E8),
    error: resources.systemFillColorCritical,
    onError: dark ? const Color(0xFF2B0000) : Colors.white,
  );
  final base = buildSekitarTheme(brightness, colorScheme: scheme);
  final radius4 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(4));
  final radius8 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  final buttonStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    shape: WidgetStatePropertyAll(radius4),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
  return base.copyWith(
    visualDensity: VisualDensity.compact,
    cardTheme: base.cardTheme.copyWith(
      shape: radius4,
      color: fluentTheme.cardColor.withValues(alpha: 0.82),
      elevation: 0,
    ),
    dialogTheme: base.dialogTheme.copyWith(
      shape: radius8,
      backgroundColor: fluentTheme.micaBackgroundColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      shape: radius4,
      color: fluentTheme.menuColor,
      surfaceTintColor: Colors.transparent,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: radius4,
      side: BorderSide(color: resources.controlStrokeColorDefault),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      isDense: true,
      fillColor: resources.controlFillColorDefault,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: resources.controlStrokeColorDefault),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: resources.controlStrokeColorDefault),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: resources.systemFillColorCritical),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: fluentTheme.micaBackgroundColor.withValues(alpha: 0.94),
      foregroundColor: resources.textFillColorPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: resources.textFillColorPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
    textButtonTheme: TextButtonThemeData(style: buttonStyle),
    elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: resources.textFillColorPrimary,
        minimumSize: const Size(36, 36),
        padding: const EdgeInsets.all(6),
        shape: radius4,
      ),
    ),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      backgroundColor: fluentTheme.micaBackgroundColor.withValues(alpha: 0.96),
      indicatorColor: accent.withValues(alpha: 0.16),
      elevation: 0,
      height: 56,
    ),
    dividerTheme: DividerThemeData(
      color: resources.dividerStrokeColorDefault,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2D2D2D) : const Color(0xFFF0F0F0),
      contentTextStyle: TextStyle(
        color: resources.textFillColorPrimary,
        fontSize: 13,
      ),
      shape: radius4,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: fluentTheme.micaBackgroundColor,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.only(
          topStart: Radius.circular(8),
          topEnd: Radius.circular(8),
        ),
      ),
      showDragHandle: true,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: accent.withValues(alpha: 0.35),
      selectionHandleColor: accent,
    ),
  );
}
