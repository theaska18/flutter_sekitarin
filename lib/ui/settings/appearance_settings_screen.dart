import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../state/theme_controller.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/language_sheet.dart';

/// Appearance settings (theme, region and language) live on their own page so
/// the Settings list stays short.
class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  State<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState extends State<AppearanceSettingsScreen> {
  Future<void> _pickLanguage() async {
    final selected = await showLanguageSheet(context, includeSystem: true);
    if (selected == null) return;
    await LocaleController.instance.select(selected);
    if (!mounted) return;
    // Keep the stored notification language in sync with the app language.
    final api = context.read<AuthStore>().api;
    if (api.accessToken != null) {
      try {
        await api.patch('me', const <String, dynamic>{});
      } catch (_) {}
    }
  }

  Future<void> _pickRegion() async {
    final selected = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Text(
                UiText.t(sheetContext, 'Negara / format angka'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final region in LocaleController.regions)
              ListTile(
                title: Text(UiText.t(sheetContext,
                    LocaleController.instance.regionName(region))),
                trailing: LocaleController.instance.region == region
                    ? const Icon(FluentIcons.check_mark)
                    : null,
                onPressed: () => Navigator.of(sheetContext).pop(region),
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (selected != null) {
      await LocaleController.instance.selectRegion(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final bottomPad = 20 + MediaQuery.viewPaddingOf(context).bottom;

    final themeCard = Card(
      backgroundColor: cardColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.theme,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedBuilder(
            animation: ThemeController.instance,
            builder: (context, _) {
              final mode = ThemeController.instance.mode;
              return Row(
                children: [
                  Expanded(
                    child: _ThemeModeButton(
                      icon: FluentIcons.system,
                      label: l10n.themeSystem,
                      selected: mode == ThemeMode.system,
                      onPressed: () =>
                          ThemeController.instance.setMode(ThemeMode.system),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ThemeModeButton(
                      icon: FluentIcons.sunny,
                      label: l10n.themeLight,
                      selected: mode == ThemeMode.light,
                      onPressed: () =>
                          ThemeController.instance.setMode(ThemeMode.light),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ThemeModeButton(
                      icon: FluentIcons.clear_night,
                      label: l10n.themeDark,
                      selected: mode == ThemeMode.dark,
                      onPressed: () =>
                          ThemeController.instance.setMode(ThemeMode.dark),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );

    final regionCard = Card(
      backgroundColor: cardColor,
      padding: EdgeInsets.zero,
      child: AnimatedBuilder(
        animation: LocaleController.instance,
        builder: (context, _) {
          final controller = LocaleController.instance;
          return ListTile(
            leading: const Icon(FluentIcons.globe, size: 18),
            title: Text(
              UiText.t(context, 'Negara / format angka'),
              style: const TextStyle(fontSize: 13),
            ),
            subtitle: Text(
              UiText.t(context, controller.regionName(controller.region)),
              style: const TextStyle(fontSize: 11),
            ),
            trailing: const Icon(FluentIcons.chevron_right, size: 16),
            onPressed: _pickRegion,
          );
        },
      ),
    );

    final languageCard = Card(
      backgroundColor: cardColor,
      padding: EdgeInsets.zero,
      child: AnimatedBuilder(
        animation: LocaleController.instance,
        builder: (context, _) {
          final controller = LocaleController.instance;
          final label = controller.followsSystem
              ? l10n.languageSystem
              : LocaleController.nativeName(controller.code);
          return ListTile(
            leading: const Icon(FluentIcons.locale_language, size: 18),
            title: Text(
              l10n.language,
              style: const TextStyle(fontSize: 13),
            ),
            subtitle: Text(
              label,
              style: const TextStyle(fontSize: 11),
            ),
            trailing: const Icon(FluentIcons.chevron_right, size: 16),
            onPressed: _pickLanguage,
          );
        },
      ),
    );

    return AppScaffold(
      appBar: AppBar(title: Text(l10n.sectionDisplay)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth >= 640 &&
              constraints.maxWidth > constraints.maxHeight;
          if (landscape) {
            return ListView(
              padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              themeCard,
                              const SizedBox(height: 10),
                              regionCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: languageCard),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          final sidePadding =
              constraints.maxWidth > 920 ? (constraints.maxWidth - 920) / 2 : 12.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(sidePadding, 8, sidePadding, bottomPad),
            children: [
              themeCard,
              const SizedBox(height: 10),
              regionCard,
              const SizedBox(height: 10),
              languageCard,
            ],
          );
        },
      ),
    );
  }
}


class _ThemeModeButton extends StatelessWidget {
  const _ThemeModeButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: SizedBox(
          height: 40,
          child: ToggleButton(
            checked: selected,
            onChanged: (checked) {
              if (checked && !selected) onPressed();
            },
            child: Center(
              child: Icon(icon, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}
