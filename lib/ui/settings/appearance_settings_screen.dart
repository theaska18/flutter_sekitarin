import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../state/theme_controller.dart';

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
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final current = LocaleController.instance.code;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  l10n.language,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: Text(l10n.languageSystem),
                trailing: current == LocaleController.systemCode
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(sheetContext)
                    .pop(LocaleController.systemCode),
              ),
              const Divider(height: 1),
              for (final entry in LocaleController.languages)
                ListTile(
                  title: Text(entry.$2),
                  trailing:
                      current == entry.$1 ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.of(sheetContext).pop(entry.$1),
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
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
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
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(region),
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sectionDisplay)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.theme, style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 8),
                  AnimatedBuilder(
                    animation: ThemeController.instance,
                    builder: (context, _) => SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text(l10n.themeSystem),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text(l10n.themeLight),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text(l10n.themeDark),
                        ),
                      ],
                      selected: {ThemeController.instance.mode},
                      onSelectionChanged: (values) =>
                          ThemeController.instance.setMode(values.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: AnimatedBuilder(
              animation: LocaleController.instance,
              builder: (context, _) {
                final controller = LocaleController.instance;
                return ListTile(
                  leading: const Icon(Icons.public),
                  title: Text(
                      UiText.t(context, 'Negara / format angka')),
                  subtitle: Text(UiText.t(
                      context,
                      controller.regionName(controller.region))),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickRegion,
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
                  leading: const Icon(Icons.language),
                  title: Text(l10n.language),
                  subtitle: Text(label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickLanguage,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
