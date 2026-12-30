import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/ui_text.dart';
import '../../state/locale_controller.dart';
import '../theme.dart';
import 'fluent/app_dialogs.dart';

/// Reusable language picker used before login (onboarding/login).
Future<String?> showLanguageSheet(BuildContext context) {
  final current = LocaleController.instance.effectiveLanguage;
  return showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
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
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final language = LocaleController.languages[index];
                  final selected = current == language.$1;
                  return ListTile(
                    title: Text(
                      language.$2,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    trailing: selected
                        ? Icon(
                            FluentIcons.check_mark,
                            size: 20,
                            color: context.sekitar.info,
                          )
                        : null,
                    onPressed: () => Navigator.of(context).pop(language.$1),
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
