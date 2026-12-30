import 'package:fluent_ui/fluent_ui.dart';

import '../theme.dart';

/// Inline message box used for list errors and hints.
///
/// Keeps messages inside a soft tinted card instead of raw coloured text so
/// they read as part of the layout.
class InlineMessage extends StatelessWidget {
  const InlineMessage(
    this.message, {
    super.key,
    this.isError = false,
    this.icon,
  });

  final String message;
  final bool isError;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final background = isError
        ? palette.dangerContainer.withValues(alpha: 0.45)
        : theme.cardColor.withValues(alpha: 0.6);
    final foreground =
        isError ? palette.onDangerContainer : palette.muted;
    final accent = isError ? palette.danger : palette.muted;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ?? (isError ? FluentIcons.error_badge : FluentIcons.info),
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, height: 1.35, color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
