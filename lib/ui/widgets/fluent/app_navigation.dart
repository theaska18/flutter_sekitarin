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

/// Docked Fluent 2 mica command bar used on phones. Tablets/desktop use
/// [NavigationView] from `fluent_ui`.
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
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.micaBackgroundColor.withValues(alpha: dark ? 0.95 : 0.92),
        border: Border(
          top: BorderSide(
            color: theme.resources.dividerStrokeColorDefault
                .withValues(alpha: dark ? 0.65 : 0.55),
            width: 0.5,
          ),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, -3),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Row(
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
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.accentColor.normal;
    final onAccent = theme.accentColor.basedOnLuminance();
    final secondary = theme.resources.textFillColorSecondary;
    final labelColor = selected ? accent : secondary;
    final selectedFill = accent.withValues(alpha: dark ? 0.18 : 0.10);
    final hoverFill = theme.resources.subtleFillColorSecondary;

    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: onPressed,
          builder: (context, states) {
            final hovered = states.isHovered || states.isFocused;
            final pressed = states.isPressed;
            final badgeCount = destination.badge ?? 0;
            return AnimatedScale(
              scale: pressed ? 0.96 : 1,
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                decoration: BoxDecoration(
                  color: selected
                      ? selectedFill
                      : hovered
                          ? hoverFill
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (destination.customIcon != null)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 28,
                            height: 28,
                            padding: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.12)
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected ? accent : Colors.transparent,
                                width: 1.3,
                              ),
                            ),
                            child: Center(
                              child: SizedBox(
                                width: 21,
                                height: 21,
                                child: destination.customIcon,
                              ),
                            ),
                          )
                        else
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            curve: Curves.easeOut,
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: selected ? accent : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              destination.icon,
                              size: 18,
                              color: selected ? onAccent : secondary,
                            ),
                          ),
                        if (badgeCount > 0)
                          PositionedDirectional(
                            end: -7,
                            top: -5,
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 15,
                                minHeight: 15,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: theme.resources.systemFillColorCritical,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: theme.micaBackgroundColor,
                                  width: 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                badgeCount > 99 ? '99+' : '$badgeCount',
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        if (destination.dot)
                          PositionedDirectional(
                            end: -2,
                            top: -1,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: theme.resources.systemFillColorCritical,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.micaBackgroundColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: Text(
                          destination.label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            height: 1.15,
                            color: labelColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
