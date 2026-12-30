import 'package:fluent_ui/fluent_ui.dart';

enum AppButtonStyle { filled, outlined, subtle }

/// Fluent button wrapper with consistent app semantics.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = AppButtonStyle.filled,
    this.icon,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonStyle style;
  final Widget? icon;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[icon!, const SizedBox(width: 6)],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
    final button = switch (style) {
      AppButtonStyle.filled =>
        FilledButton(onPressed: onPressed, child: child),
      AppButtonStyle.outlined =>
        OutlinedButton(onPressed: onPressed, child: child),
      AppButtonStyle.subtle => Button(onPressed: onPressed, child: child),
    };
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}
