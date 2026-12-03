import 'package:flutter/foundation.dart';

/// Set when an order notification is opened ("Lihat"), so the shell can switch
/// to the business tab and the business screen can show its orders.
final ValueNotifier<Map<String, dynamic>?> orderOpenRequest =
    ValueNotifier<Map<String, dynamic>?>(null);

/// 0 = orders, 1 = ratings in the business tab.
final ValueNotifier<int> businessTabRequest = ValueNotifier<int>(0);

/// Bumped when the chat-order list should reload (new order, tab opened).
final ValueNotifier<int> chatOrdersRefreshTick = ValueNotifier<int>(0);

/// True while the business order list is scrolled away from the top; the tab
/// and filter shadows follow this so they stay flat at the top.
final ValueNotifier<bool> businessListScrolled = ValueNotifier<bool>(false);
