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

/// Modal bottom sheet. Uses a plain [PopupRoute] instead of Fluent's
/// `showDialog` because that route forces a [SafeArea], which leaves a blank
/// strip above the system navigation bar under the sheet.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool safeArea = true,
}) {
  return Navigator.of(context, rootNavigator: true).push<T>(
    _AppSheetRoute<T>(
      barrierLabel:
          FluentLocalizations.of(context).modalBarrierDismissLabel,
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
                child: safeArea
                    ? SafeArea(
                        top: false,
                        child: Builder(builder: builder),
                      )
                    : Builder(builder: builder),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _AppSheetRoute<T> extends PopupRoute<T> {
  _AppSheetRoute({
    required this.builder,
    required String barrierLabel,
  }) : _barrierLabel = barrierLabel;

  final WidgetBuilder builder;
  final String _barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => const Color(0x8A000000);

  @override
  String? get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
