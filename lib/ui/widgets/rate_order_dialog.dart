import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import 'app_dialog.dart';
import '../theme.dart';

/// Compact rating dialog shown to the requester when an order is completed.
Future<({int stars, String body})?> showRateOrderDialog(
  BuildContext context, {
  required String subtitle,
}) {
  var stars = 5;
  final controller = TextEditingController();
  return showDialog<({int stars, String body})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: AppDialogTheme(
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor:
                          context.sekitar.warningBright.withValues(alpha: 0.16),
                      child: Icon(Icons.star,
                          color: context.sekitar.warningBright, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UiText.t(dialogContext, 'Beri penilaian'),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(dialogContext)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 1; i <= 5; i++)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => stars = i),
                            icon: Icon(
                              i <= stars ? Icons.star : Icons.star_border,
                              size: 32,
                              color: context.sekitar.warningBright,
                            ),
                          ),
                      ],
                    ),
                    TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 300,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText:
                            UiText.t(dialogContext, 'Tulis pengalaman Anda…'),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: Text(UiText.t(dialogContext, 'Nanti')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(
                          (stars: stars, body: controller.text.trim()),
                        ),
                        child: Text(UiText.t(dialogContext, 'Kirim')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    ),
  ).whenComplete(controller.dispose);
}
