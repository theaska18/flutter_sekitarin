import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/ui_text.dart';
import '../theme.dart';
import 'fluent/app_dialogs.dart';

/// Compact rating dialog shown to the requester when an order is completed.
Future<({int stars, String body})?> showRateOrderDialog(
  BuildContext context, {
  required String subtitle,
}) {
  var stars = 5;
  final controller = TextEditingController();
  return showAppDialog<({int stars, String body})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final theme = FluentTheme.of(dialogContext);
        final palette = context.sekitar;
        return AppDialog(
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.warningBright.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  FluentIcons.favorite_star,
                  color: palette.warningBright,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UiText.t(dialogContext, 'Beri penilaian'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.resources.textFillColorSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(FluentIcons.chrome_close, size: 16),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setState(() => stars = i),
                      icon: Icon(
                        i <= stars
                            ? FluentIcons.favorite_star_fill
                            : FluentIcons.favorite_star,
                        size: 26,
                        color: palette.warningBright,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              TextBox(
                controller: controller,
                minLines: 1,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 13),
                placeholder: UiText.t(dialogContext, 'Tulis pengalaman Anda…'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ],
          ),
          actions: [
            SizedBox(
              height: 44,
              child: OutlinedButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(UiText.t(dialogContext, 'Nanti')),
              ),
            ),
            SizedBox(
              height: 44,
              child: FilledButton(
                onPressed: () => Navigator.of(
                  dialogContext,
                ).pop((stars: stars, body: controller.text.trim())),
                child: Text(UiText.t(dialogContext, 'Kirim')),
              ),
            ),
          ],
        );
      },
    ),
  ).whenComplete(controller.dispose);
}
