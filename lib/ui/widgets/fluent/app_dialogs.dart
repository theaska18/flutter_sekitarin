import 'dart:math' as math;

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

/// Shared responsive constraints for every app dialog (portrait/landscape).
BoxConstraints appDialogConstraints(
  BuildContext context, {
  double? maxWidthOverride,
}) {
  final size = MediaQuery.sizeOf(context);
  final landscape = size.width > size.height;
  final width = maxWidthOverride ??
      (landscape
          ? math.min(460.0, size.width - 48)
          : math.min(400.0, size.width - 32));
  final maxHeight = math.max(180.0, size.height - (landscape ? 24 : 40));
  return BoxConstraints(maxWidth: width, maxHeight: maxHeight);
}

/// Shared Fluent 2 dialog theme: compact padding, typography, rounded corners
/// and a subtle action strip that works in light and dark mode.
ContentDialogThemeData appDialogThemeData(BuildContext context) {
  final theme = FluentTheme.of(context);
  final size = MediaQuery.sizeOf(context);
  final compact = size.height < 520;
  final divider = theme.resources.dividerStrokeColorDefault;
  return ContentDialogThemeData(
    decoration: BoxDecoration(
      color: theme.menuColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: divider.withValues(alpha: 0.55),
        width: 0.5,
      ),
      boxShadow: kElevationToShadow[6],
    ),
    padding: EdgeInsets.all(compact ? 14 : 16),
    titlePadding: EdgeInsets.only(bottom: compact ? 8 : 10),
    bodyPadding: EdgeInsets.zero,
    actionsSpacing: 8,
    actionsDecoration: BoxDecoration(
      color: theme.micaBackgroundColor.withValues(alpha: 0.55),
      border: Border(
        top: BorderSide(
          color: divider.withValues(alpha: 0.5),
          width: 0.5,
        ),
      ),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
    ),
    actionsPadding: EdgeInsets.fromLTRB(
      compact ? 12 : 16,
      compact ? 8 : 10,
      compact ? 12 : 16,
      compact ? 10 : 14,
    ),
    titleStyle: TextStyle(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: theme.resources.textFillColorPrimary,
    ),
    bodyStyle: TextStyle(
      fontSize: 13,
      height: 1.35,
      color: theme.resources.textFillColorPrimary,
    ),
  );
}

/// Standard Fluent content dialog wrapper used by every app dialog.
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
    Widget? body = content;
    if (body != null &&
        body is! SingleChildScrollView &&
        body is! ListView &&
        body is! GridView) {
      body = SingleChildScrollView(
        primary: false,
        child: body,
      );
    }
    return ContentDialog(
      constraints: appDialogConstraints(context),
      style: appDialogThemeData(context),
      title: title,
      content: body,
      actions: actions.isEmpty
          ? null
          : [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 6,
                  children: actions,
                ),
              ),
            ],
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
  double? maxWidth,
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
                maxWidth: maxWidth ?? 620,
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
