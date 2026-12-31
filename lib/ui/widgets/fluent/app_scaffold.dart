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
    this.padding = EdgeInsets.zero,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final Widget? drawer;
  final bool resizeToAvoidBottomInset;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;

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
    final header = appBar == null
        ? null
        : SafeArea(bottom: false, child: appBar!);
    final page = ScaffoldPage(
      padding: padding,
      header: header,
      content: content,
      footer: bottomNavigationBar == null
          ? null
          : SafeArea(top: false, child: bottomNavigationBar!),
      backgroundColor: backgroundColor ?? Colors.transparent,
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

/// Fluent title bar that keeps the existing app bar layout contract.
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
  Size get preferredSize => Size.fromHeight(
        kDefaultPageHeaderHeight + (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final fg = foregroundColor ?? theme.resources.textFillColorPrimary;
    final bg = backgroundColor ?? theme.micaBackgroundColor.withValues(alpha: 0.94);
    final navigator = leading == null ? Navigator.maybeOf(context) : null;
    final effectiveLeading = leading ??
        (navigator != null && navigator.canPop()
            ? Tooltip(
                message: FluentLocalizations.of(context).backButtonTooltip,
                child: IconButton(
                  icon: const Icon(FluentIcons.back, size: 18),
                  onPressed: () => navigator.maybePop(),
                ),
              )
            : null);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(
            color: theme.resources.dividerStrokeColorDefault
                .withValues(alpha: 0.6),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: kDefaultPageHeaderHeight,
            child: Row(
              children: [
                if (effectiveLeading != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8, end: 6),
                    child: effectiveLeading,
                  )
                else
                  const SizedBox(width: 12),
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: fg,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                    child: Align(
                      alignment: centerTitle
                          ? Alignment.center
                          : AlignmentDirectional.centerStart,
                      child: title ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: actions),
                  ),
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
