import 'package:fluent_ui/fluent_ui.dart';

class AppNavDestination {
  const AppNavDestination({
    this.icon = FluentIcons.contact,
    required this.label,
    this.badge,
    this.customIcon,
    this.dot = false,
  });

  final IconData icon;
  final String label;
  final int? badge;
  final Widget? customIcon;
  final bool dot;
}

/// Floating Fluent command bar used on phones. Tablets/desktop use
/// [NavigationView] from `fluent_ui` directly.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: theme.micaBackgroundColor.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: theme.resources.surfaceStrokeColorFlyout
                  .withValues(alpha: 0.8),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.24),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: _NavButton(
                    destination: destinations[i],
                    selected: i == currentIndex,
                    onPressed: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.destination,
    required this.selected,
    required this.onPressed,
  });

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    final color = selected
        ? accent
        : theme.resources.textFillColorSecondary;
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: HoverButton(
          onPressed: onPressed,
          builder: (context, states) => AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: 0.16)
                  : states.isHovered
                      ? theme.resources.subtleFillColorSecondary
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (destination.customIcon != null)
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: destination.customIcon,
                      )
                    else
                      Icon(destination.icon, size: 20, color: color),
                    if (destination.badge != null && destination.badge! > 0)
                      PositionedDirectional(
                        end: -12,
                        top: -7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: theme.accentColor.normal,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            destination.badge! > 99
                                ? '99+'
                                : '${destination.badge}',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: theme.accentColor.basedOnLuminance(),
                            ),
                          ),
                        ),
                      ),
                    if (destination.dot)
                      PositionedDirectional(
                        end: -3,
                        top: -2,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: theme.resources.systemFillColorCritical,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
