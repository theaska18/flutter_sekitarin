import 'package:fluent_ui/fluent_ui.dart';

/// Fluent 2 page shell. Mirrors the small subset of Scaffold the app uses.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.drawer,
    this.resizeToAvoidBottomInset = true,
    this.backgroundColor,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final Widget? drawer;
  final bool resizeToAvoidBottomInset;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    Widget content = body;
    if (floatingActionButton != null) {
      content = Stack(
        children: [
          Positioned.fill(child: content),
          PositionedDirectional(
            end: 16,
            bottom: 16,
            child: floatingActionButton!,
          ),
        ],
      );
    }
    final page = ScaffoldPage(
      header: appBar,
      content: content,
      footer: bottomNavigationBar,
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
    );
    if (drawer == null) return page;
    return Stack(
      children: [
        Positioned.fill(child: page),
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: 280,
          child: drawer!,
        ),
      ],
    );
  }
}

/// Compact Fluent title bar that keeps the existing app bar layout contract.
class AppBar extends StatelessWidget implements PreferredSizeWidget {
  const AppBar({
    super.key,
    this.leading,
    this.title,
    this.actions = const <Widget>[],
    this.bottom,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
    this.centerTitle = false,
  });

  final Widget? leading;
  final Widget? title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double elevation;
  final bool centerTitle;

  @override
  Size get preferredSize =>
      Size.fromHeight(kDefaultPageHeaderHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final fg = foregroundColor ?? theme.resources.textFillColorPrimary;
    return Container(
      color: backgroundColor ?? theme.micaBackgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: kDefaultPageHeaderHeight,
            child: Row(
              children: [
                if (leading != null) leading!,
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                    child: Align(
                      alignment: centerTitle
                          ? Alignment.center
                          : AlignmentDirectional.centerStart,
                      child: title ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          if (bottom != null) bottom!,
        ],
      ),
    );
  }
}

const double kDefaultPageHeaderHeight = 48;
