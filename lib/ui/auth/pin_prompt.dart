import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';

/// Asks for the 6-digit PIN when a saved account is opened without a password.
Future<String?> showPinPrompt(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.pinEnterTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.pinEnterBody),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: l10n.pinLabel,
              counterText: '',
            ),
            onSubmitted: (value) {
              final pin = value.trim();
              if (pin.length == 6) Navigator.of(dialogContext).pop(pin);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final pin = controller.text.trim();
            if (pin.length == 6) Navigator.of(dialogContext).pop(pin);
          },
          child: Text(l10n.pinContinue),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
