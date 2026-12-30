import 'package:fluent_ui/fluent_ui.dart';

/// Fluent content dialog helper with the app's barrier/back behavior.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: builder,
  );
}

/// Standard Fluent content dialog wrapper.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const <Widget>[],
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: title,
      content: content,
      actions: actions.isEmpty ? null : actions,
    );
  }
}

/// Modal sheet built on Fluent's dialog route because `fluent_ui` has no
/// bottom-sheet control.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      final insets = MediaQuery.viewInsetsOf(dialogContext);
      final size = MediaQuery.sizeOf(dialogContext);
      final theme = FluentTheme.of(dialogContext);
      return Align(
        alignment: AlignmentDirectional.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: isScrollControlled ? insets.bottom : 0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 620,
              maxHeight: size.height * 0.92,
            ),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: theme.micaBackgroundColor,
                borderRadius: const BorderRadiusDirectional.vertical(
                  top: Radius.circular(8),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 18,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      );
    },
  );
}
