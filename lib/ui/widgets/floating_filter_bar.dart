import 'package:flutter/material.dart';

/// Floating segmented filter bar matching the business tabs: a rounded surface
/// pill with a soft shadow that only appears once content scrolls behind it.
class FloatingFilterBar extends StatelessWidget {
  const FloatingFilterBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.elevated = false,
    this.fontSize = 11,
    this.fitWidth = false,
    this.icons,
  });

  final Map<String, String> items;
  final String selected;
  final ValueChanged<String> onChanged;
  final bool elevated;
  final double fontSize;

  /// Optional leading icon per filter key. Shown at 14 px so labels stay
  /// readable on narrow phones without truncating.
  final Map<String, IconData>? icons;

  /// When true the bar hugs its labels (with a minimum comfortable width)
  /// instead of stretching across the whole available width.
  final bool fitWidth;

  Widget _item(BuildContext context, String key, String label) {
    final scheme = Theme.of(context).colorScheme;
    final selectedItem = selected == key;
    final icon = icons?[key];
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize < 12 ? 12 : fontSize,
        fontWeight: selectedItem ? FontWeight.w700 : FontWeight.w500,
        color: selectedItem
            ? scheme.onSecondaryContainer
            : scheme.onSurfaceVariant,
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selectedItem,
      label: label,
      excludeSemantics: true,
      onTap: () => onChanged(key),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onChanged(key),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              padding: EdgeInsets.symmetric(
                vertical: 11,
                horizontal: fitWidth ? 14 : 0,
              ),
              decoration: BoxDecoration(
                color: selectedItem
                    ? scheme.secondaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: icon == null
                    ? text
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 14,
                            color: selectedItem
                                ? scheme.onSecondaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Flexible(child: text),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxItemWidth = constraints.hasBoundedWidth
            ? ((constraints.maxWidth - (fitWidth ? 8 : 0)) /
                    items.length.clamp(1, 99))
                .clamp(72.0, 112.0)
            : 112.0;
        final children = <Widget>[];
        for (final entry in items.entries) {
          final item = _item(context, entry.key, entry.value);
          children.add(
            fitWidth
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: 72,
                      maxWidth: maxItemWidth,
                    ),
                    child: item,
                  )
                : Expanded(child: item),
          );
        }
        final row = Row(
          mainAxisSize: fitWidth ? MainAxisSize.min : MainAxisSize.max,
          children: children,
        );
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh.withValues(alpha: 0.66),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
            boxShadow: elevated
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          padding: EdgeInsets.all(fitWidth ? 2 : 3),
          child: row,
        );
      },
    );
  }
}
