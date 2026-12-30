import 'package:fluent_ui/fluent_ui.dart';

import '../theme.dart';

/// Horizontal list of reaction pills attached under a chat bubble.
///
/// Chips use Fluent hover/pressed/focus states, a 36 dp touch target and a
/// compact 28 dp visual pill; the currently selected reaction is tinted with
/// the accent colour. Scrolls horizontally when there are many reactions.
class MessageReactionBar extends StatelessWidget {
  const MessageReactionBar({
    super.key,
    required this.reactions,
    this.myReaction,
    this.onReact,
    this.maxWidth = 260,
  });

  final Map<String, dynamic> reactions;
  final String? myReaction;
  final ValueChanged<String>? onReact;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final entries = reactions.entries
        .where((entry) => (entry.value as num? ?? 0) > 0)
        .toList(growable: false);
    if (entries.isEmpty) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in entries)
              _ReactionChip(
                emoji: entry.key,
                count: (entry.value as num? ?? 0).toInt(),
                selected: myReaction == entry.key,
                onPressed:
                    onReact == null ? null : () => onReact!(entry.key),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.emoji,
    required this.count,
    required this.selected,
    this.onPressed,
  });

  final String emoji;
  final int count;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scheme = _ReactionScheme(theme, context.sekitar);
    return Semantics(
      button: true,
      selected: selected,
      label: '$emoji $count',
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: onPressed,
          builder: (context, states) {
            final hovered = states.isHovered || states.isFocused;
            final pressed = states.isPressed;
            final background = pressed
                ? scheme.surfaceContainerHighest
                : hovered
                    ? scheme.surfaceContainerHighest
                    : scheme.surfaceContainerHigh;
            final border = selected
                ? scheme.primary.withValues(alpha: 0.45)
                : scheme.outlineVariant.withValues(alpha: 0.8);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 32,
                ),
                child: Center(
                  child: Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: border, width: 0.7),
                      boxShadow: theme.brightness == Brightness.light
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 2,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          emoji,
                          style: const TextStyle(fontSize: 12, height: 1.05),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            height: 1.05,
                            color: selected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Fluent reaction shortcut row used in the message context sheet.
class ReactionPickerRow extends StatelessWidget {
  const ReactionPickerRow({
    super.key,
    required this.emojis,
    this.selected,
    required this.onSelected,
  });

  final List<String> emojis;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scheme = _ReactionScheme(theme, context.sekitar);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final emoji in emojis)
            SizedBox(
              width: 44,
              height: 44,
              child: HoverButton(
                onPressed: () => onSelected(emoji),
                builder: (context, states) {
                  final active = selected == emoji;
                  final hovered = states.isHovered || states.isFocused;
                  final pressed = states.isPressed;
                  return Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? scheme.primary.withValues(alpha: 0.18)
                            : pressed
                                ? scheme.surfaceContainerHighest
                                : hovered
                                    ? scheme.surfaceContainerHigh
                                    : Colors.transparent,
                        shape: BoxShape.circle,
                        border: active
                            ? Border.all(
                                color: scheme.primary.withValues(alpha: 0.55),
                                width: 1,
                              )
                            : null,
                      ),
                      child: Text(
                        emoji,
                        style: const TextStyle(fontSize: 22, height: 1.15),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ReactionScheme {
  const _ReactionScheme(this.theme, this.palette);

  final FluentThemeData theme;
  final SekitarColors palette;

  bool get dark => theme.brightness == Brightness.dark;
  Color get primary => theme.accentColor.normal;
  Color get primaryContainer =>
      theme.accentColor.normal.withValues(alpha: dark ? 0.24 : 0.14);
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerHigh => theme.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => theme.resources.controlFillColorSecondary;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
}
