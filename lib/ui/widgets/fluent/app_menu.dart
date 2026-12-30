import 'package:fluent_ui/fluent_ui.dart';

/// Shared Fluent 2 context/popup menu with comfortable spacing and consistent
/// width across every call site in the app.
MenuFlyout appMenuFlyout({
  required List<MenuFlyoutItemBase> items,
  double minWidth = 200,
}) {
  return MenuFlyout(
    items: items,
    itemMargin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    constraints: BoxConstraints(minWidth: minWidth, maxWidth: 320),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  );
}
