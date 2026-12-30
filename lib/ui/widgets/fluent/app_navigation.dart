import 'package:fluent_ui/fluent_ui.dart';

class AppNavDestination {
  const AppNavDestination({
    required this.icon,
    required this.label,
    this.badge,
  });

  final IconData icon;
  final String label;
  final int? badge;
}

/// Fluent bottom command bar used on phones. Tablets/desktop use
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
    return Container(
      color: theme.micaBackgroundColor,
      child: SafeArea(
        top: false,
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
    final color = selected
        ? theme.accentColor.defaultBrushFor(theme.brightness)
        : theme.resources.textFillColorSecondary;
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: Button(
        onPressed: onPressed,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(
            selected
                ? theme.accentColor.defaultBrushFor(theme.brightness)
                    .withValues(alpha: 0.14)
                : Colors.transparent,
          ),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(destination.icon, size: 20, color: color),
                if (destination.badge != null && destination.badge! > 0)
                  PositionedDirectional(
                    end: -10,
                    top: -6,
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
                        '${destination.badge}',
                        style: TextStyle(
                          fontSize: 9,
                          color: theme.accentColor.basedOnLuminance(),
                        ),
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
              style: TextStyle(fontSize: 10, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
