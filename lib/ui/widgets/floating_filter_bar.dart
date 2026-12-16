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
  });

  final Map<String, String> items;
  final String selected;
  final ValueChanged<String> onChanged;
  final bool elevated;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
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
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final entry in items.entries)
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                selected: selected == entry.key,
                label: entry.value,
                excludeSemantics: true,
                onTap: () => onChanged(entry.key),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onChanged(entry.key),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: selected == entry.key
                              ? scheme.secondaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: Text(
                            entry.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: fontSize < 12 ? 12 : fontSize,
                              fontWeight: selected == entry.key
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected == entry.key
                                  ? scheme.onSecondaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
