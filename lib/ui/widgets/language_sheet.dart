import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/locale_controller.dart';
import 'fluent/app_dialogs.dart';

/// Reusable language picker used before login (onboarding/login).
Future<String?> showLanguageSheet(
  BuildContext context, {
  bool includeSystem = false,
}) {
  final current = includeSystem
      ? LocaleController.instance.code
      : LocaleController.instance.effectiveLanguage;
  final l10n = AppLocalizations.of(context);
  return showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final theme = FluentTheme.of(sheetContext);
      final scheme = _LanguageScheme(sheetContext);
      final media = MediaQuery.sizeOf(sheetContext);
      final landscape = media.height < 500;
      final tileExtent = landscape ? 38.0 : 44.0;
      final headerHeight = landscape ? 42.0 : 48.0;
      final bottomPad = 10.0 + MediaQuery.viewPaddingOf(sheetContext).bottom;
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 520 ? 3 : (width >= 260 ? 2 : 1);
          final itemCount =
              LocaleController.languages.length + (includeSystem ? 1 : 0);
          final rows = (itemCount / columns).ceil();
          final gap = 4.0;
          final gridHeight = rows * tileExtent + (rows - 1) * gap;
          final maxHeight = media.height * (landscape ? 0.9 : 0.8);
          final desired = headerHeight + gridHeight + bottomPad + 4;
          final height = desired.clamp(0.0, maxHeight);
          return SizedBox(
            height: height,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: headerHeight,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 4),
                        child: Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              Icon(
                                FluentIcons.translate,
                                size: 17,
                                color: theme.accentColor.normal,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  UiText.t(sheetContext, 'Bahasa'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(12, 2, 12, bottomPad),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisExtent: tileExtent,
                      mainAxisSpacing: gap,
                      crossAxisSpacing: gap,
                    ),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      final systemItem = includeSystem && index == 0;
                      final language = systemItem
                          ? null
                          : LocaleController.languages[
                              index - (includeSystem ? 1 : 0)];
                      final label = systemItem
                          ? l10n.languageSystem
                          : language!.$2;
                      final code = systemItem
                          ? LocaleController.systemCode
                          : language!.$1;
                      final selected = current == code;
                      final accent = theme.accentColor.normal;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: label,
                        excludeSemantics: true,
                        child: SizedBox(
                          height: tileExtent,
                          child: Button(
                            onPressed: () =>
                                Navigator.of(context).pop(code),
                            style: ButtonStyle(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 10),
                              ),
                              backgroundColor: WidgetStatePropertyAll(
                                selected
                                    ? accent.withValues(alpha: 0.14)
                                    : Colors.transparent,
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                selected
                                    ? accent
                                    : theme.resources.textFillColorPrimary,
                              ),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: BorderSide(
                                    color: selected
                                        ? accent.withValues(alpha: 0.35)
                                        : scheme.outlineVariant
                                            .withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (systemItem) ...[
                                  Icon(
                                    FluentIcons.phone,
                                    size: 14,
                                    color: selected
                                        ? accent
                                        : theme
                                            .resources.textFillColorPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? accent
                                          : theme
                                              .resources.textFillColorPrimary,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    FluentIcons.check_mark,
                                    size: 15,
                                    color: accent,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _LanguageScheme {
  _LanguageScheme(BuildContext context)
      : theme = FluentTheme.of(context);
  final FluentThemeData theme;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
}
