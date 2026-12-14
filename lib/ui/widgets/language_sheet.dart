import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import '../../state/locale_controller.dart';

/// Reusable language picker used before login (onboarding/login).
Future<String?> showLanguageSheet(BuildContext context) {
  final current = LocaleController.instance.effectiveLanguage;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  UiText.t(sheetContext, 'Bahasa'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: LocaleController.languages.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final language = LocaleController.languages[index];
                  final selected = current == language.$1;
                  return ListTile(
                    dense: true,
                    title: Text(
                      language.$2,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    trailing: selected
                        ? Icon(Icons.check, size: 20, color: scheme.primary)
                        : null,
                    onTap: () => Navigator.of(context).pop(language.$1),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
