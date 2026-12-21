import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import './app_dialog.dart';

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
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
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
                  Builder(builder: (chipContext) {
                    final isSelected = selected == reason;
                    final chipBg = isSelected
                        ? scheme.primaryContainer
                        : scheme.surface;
                    final chipFg = isSelected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface;
                    return ChoiceChip(
                      label: Text(
                        UiText.t(dialogContext, reason),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: chipFg,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: scheme.primaryContainer,
                      backgroundColor: chipBg,
                      side: BorderSide(color: scheme.outlineVariant),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (_) => setState(() => selected = reason),
                    );
                  }),
              ],
            ),
            if (selected == 'Lainnya')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: custom,
                  autofocus: true,
                  maxLength: 120,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: UiText.t(dialogContext, 'Tulis alasan…'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () {
              final text = selected == 'Lainnya'
                  ? custom.text.trim()
                  : UiText.t(dialogContext, selected);
              Navigator.of(dialogContext)
                  .pop(text.isEmpty ? UiText.t(dialogContext, selected) : text);
            },
            child: Text(UiText.t(dialogContext, 'Kirim')),
          ),
        ],
      ),
    );
    },
  ).whenComplete(custom.dispose);
}
