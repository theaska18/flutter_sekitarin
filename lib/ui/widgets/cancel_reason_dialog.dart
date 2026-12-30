import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/ui_text.dart';
import 'app_dialog.dart';
import 'fluent/app_dialogs.dart';

/// Asks why an order is being cancelled. Returns the selected reason, or null
/// when the user backs out.
Future<String?> showCancelReasonDialog(
  BuildContext context, {
  required bool driver,
}) {
  const reasons = <String>[
    'Terlalu jauh',
    'Tidak bisa antar',
    'Harga tidak cocok',
    'Sedang sibuk',
    'Lainnya',
  ];
  var selected = reasons.first;
  final custom = TextEditingController();
  return showAppDialog<String>(
    context: context,
    builder: (dialogContext) {
      final theme = FluentTheme.of(dialogContext);
      final scheme = theme.resources;
      return StatefulBuilder(
        builder: (dialogContext, setState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Alasan pembatalan')),
          contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final reason in reasons)
                    Builder(
                      builder: (chipContext) {
                        final isSelected = selected == reason;
                        final chipBg = isSelected
                            ? theme.accentColor.withValues(alpha: 0.18)
                            : scheme.controlFillColorDefault;
                        final chipFg = isSelected
                            ? theme.accentColor
                            : scheme.textFillColorPrimary;
                        return ToggleButton(
                          checked: isSelected,
                          onChanged: (_) => setState(() => selected = reason),
                          style: ToggleButtonThemeData(
                            checkedButtonStyle: ButtonStyle(
                              backgroundColor: WidgetStatePropertyAll(chipBg),
                              foregroundColor: WidgetStatePropertyAll(chipFg),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: BorderSide(
                                    color: isSelected
                                        ? theme.accentColor
                                        : scheme.controlStrokeColorDefault,
                                  ),
                                ),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                              ),
                            ),
                            uncheckedButtonStyle: ButtonStyle(
                              backgroundColor: WidgetStatePropertyAll(chipBg),
                              foregroundColor: WidgetStatePropertyAll(chipFg),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: BorderSide(
                                    color: scheme.controlStrokeColorDefault,
                                  ),
                                ),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                              ),
                            ),
                          ),
                          child: Text(
                            UiText.t(dialogContext, reason),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: chipFg,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              if (selected == 'Lainnya')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextBox(
                    controller: custom,
                    autofocus: true,
                    maxLength: 120,
                    placeholder: UiText.t(dialogContext, 'Tulis alasan…'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () {
                final text = selected == 'Lainnya'
                    ? custom.text.trim()
                    : UiText.t(dialogContext, selected);
                Navigator.of(
                  dialogContext,
                ).pop(text.isEmpty ? UiText.t(dialogContext, selected) : text);
              },
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      );
    },
  ).whenComplete(custom.dispose);
}
