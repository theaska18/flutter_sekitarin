import 'package:fluent_ui/fluent_ui.dart';

import '../theme.dart';
import 'fluent/app_dialogs.dart';

/// Legacy wrapper kept for call sites; Fluent dialogs already carry their own
/// compact button styling.
class AppDialogTheme extends StatelessWidget {
  const AppDialogTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// App-wide dialog wrapper with consistent Fluent prompt styling and actions.
class AppAlertDialog extends StatelessWidget {
  const AppAlertDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.actionsPadding,
    this.contentPadding,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? actionsPadding;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: title,
      content: content == null
          ? null
          : Padding(
              padding: contentPadding ?? const EdgeInsets.only(bottom: 4),
              child: content,
            ),
      actions: [
        if (actions != null)
          Padding(
            padding: actionsPadding ?? EdgeInsets.zero,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 6,
              children: actions!,
            ),
          ),
      ],
    );
  }
}

/// Destructive primary action for confirmation prompts (error-toned button).
class AppDangerButton extends StatelessWidget {
  const AppDangerButton({
    super.key,
    required this.onPressed,
    required this.child,
  });

  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    return FilledButton(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.isDisabled
              ? palette.danger.withValues(alpha: 0.4)
              : palette.danger,
        ),
        foregroundColor: WidgetStatePropertyAll(
          palette.danger.basedOnLuminance(),
        ),
      ),
      onPressed: onPressed,
      child: child,
    );
  }
}
