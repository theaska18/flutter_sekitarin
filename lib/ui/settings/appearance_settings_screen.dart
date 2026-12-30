import 'package:fluent_ui/fluent_ui.dart' hide ThemeMode;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../state/theme_controller.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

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
    final l10n = AppLocalizations.of(context);
    final selected = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final current = LocaleController.instance.code;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Text(
                  l10n.language,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(FluentIcons.phone),
                title: Text(l10n.languageSystem),
                trailing: current == LocaleController.systemCode
                    ? const Icon(FluentIcons.check_mark)
                    : null,
                onPressed: () => Navigator.of(sheetContext)
                    .pop(LocaleController.systemCode),
              ),
              const Divider(),
              for (final entry in LocaleController.languages)
                ListTile(
                  title: Text(entry.$2),
                  trailing:
                      current == entry.$1 ? const Icon(FluentIcons.check_mark) : null,
                  onPressed: () => Navigator.of(sheetContext).pop(entry.$1),
                ),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      await LocaleController.instance.select(selected);
      // Keep the stored notification language in sync with the app language.
      final api = context.read<AuthStore>().api;
      if (api.accessToken != null) {
        try {
          await api.patch('me', const <String, dynamic>{});
        } catch (_) {}
      }
    }
  }

  Future<void> _pickRegion() async {
    final selected = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text(
                UiText.t(sheetContext, 'Negara / format angka'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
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
    return AppScaffold(
      appBar: AppBar(title: Text(l10n.sectionDisplay)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
        children: [
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.theme, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 8),
                AnimatedBuilder(
                  animation: ThemeController.instance,
                  builder: (context, _) => ComboBox<ThemeMode>(
                    isExpanded: true,
                    value: ThemeController.instance.mode,
                    selectedItemBuilder: (context) => [
                      Text(l10n.themeSystem),
                      Text(l10n.themeLight),
                      Text(l10n.themeDark),
                    ],
                    items: [
                      ComboBoxItem(
                        value: ThemeMode.system,
                        child: Text(l10n.themeSystem),
                      ),
                      ComboBoxItem(
                        value: ThemeMode.light,
                        child: Text(l10n.themeLight),
                      ),
                      ComboBoxItem(
                        value: ThemeMode.dark,
                        child: Text(l10n.themeDark),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        ThemeController.instance.setMode(value);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: AnimatedBuilder(
              animation: LocaleController.instance,
              builder: (context, _) {
                final controller = LocaleController.instance;
                return ListTile(
                  leading: const Icon(FluentIcons.globe),
                  title: Text(
                      UiText.t(context, 'Negara / format angka')),
                  subtitle: Text(UiText.t(
                      context,
                      controller.regionName(controller.region))),
                  trailing: const Icon(FluentIcons.chevron_right),
                  onPressed: _pickRegion,
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: AnimatedBuilder(
              animation: LocaleController.instance,
              builder: (context, _) {
                final controller = LocaleController.instance;
                final label = controller.followsSystem
                    ? l10n.languageSystem
                    : LocaleController.nativeName(controller.code);
                return ListTile(
                  leading: const Icon(FluentIcons.locale_language),
                  title: Text(l10n.language),
                  subtitle: Text(label),
                  trailing: const Icon(FluentIcons.chevron_right),
                  onPressed: _pickLanguage,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
