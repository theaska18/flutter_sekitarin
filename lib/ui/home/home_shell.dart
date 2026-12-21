import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/auth_store.dart';
import '../../state/chat_presence.dart';
import '../../services/order_alert_store.dart';
import '../../services/push_service.dart';
import '../../services/update_service.dart';
import '../business/business_screen.dart';
import '../common.dart';
import '../chat/chat_list_screen.dart';
import '../chat/chat_room_screen.dart';
import '../feed/feed_screen.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/order_navigation.dart';
import '../../state/search_focus.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../map/map_screen.dart';
import '../orders/broadcast_status_screen.dart';
import '../orders/order_detail_screen.dart';
import '../profile/profile_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/rate_order_dialog.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  bool _railCompact = false;
  int? _lastActiveAccountId;
  Map<String, dynamic>? _selectedConversation;
  DateTime _callsSeenAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _pipDirectionPushed = false;
  bool _searchFocus = false;
  List<Map<String, dynamic>> _requesterOrders = [];
  List<Map<String, dynamic>> _marketOrders = [];
  List<Map<String, dynamic>> _broadcastJobs = [];
  int _businessActiveOrders = 0;
  bool _requesterOffer = false;
  final Set<String> _offerNotified = {};
  StreamSubscription<Map<String, dynamic>>? _orderEventsSub;
  final List<Map<String, dynamic>> _pendingAlerts = [];
  bool _bannerVisible = false;
  final List<Map<String, dynamic>> _ratingQueue = [];
  final Set<int> _ratingQueued = {};
  bool _ratingShowing = false;

  /// The Bisnis tab is shown as soon as the user owns any business account,
  /// even while a personal account is selected.
  bool get _businessActive {
    final accounts = context.read<AuthStore>().accounts;
    return accounts.any((account) => '${account['type_code']}' != 'personal');
  }

  int get _profileIndex => _businessActive ? 4 : 3;

  int get _feedIndex => _businessActive ? 3 : 2;

  @override
  void initState() {
    super.initState();
    searchFocusMode.addListener(_onSearchFocus);
    orderOpenRequest.addListener(_onOrderOpen);
    openConversationRequest.addListener(_onConversationOpen);
    profileTabRequest.addListener(_onProfileTabRequest);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkPendingOrderCalls());
    WidgetsBinding.instance.addObserver(this);
    _loadRequesterOrders();
    chatOrdersRefreshTick.addListener(_loadRequesterOrders);
    chatOrdersRefreshTick.addListener(_loadBusinessOrders);
    _loadBusinessOrders();
    _loadCallSeen();
    PushService.conversationToOpen.addListener(_openPushedConversation);
    PushService.orderToOpen.addListener(_openPushedMarketplaceOrder);
    _orderEventsSub =
        context.read<AuthStore>().ws.events.listen(_onOrderStatusEvent);
    UpdateService.instance.maybeAutoCheck();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadPersistedAlerts();
      _loadPendingRatings();
    });
    if (PushService.conversationToOpen.value != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openPushedConversation(),
      );
    }
  }

  void _onProfileTabRequest() {
    if (!mounted) return;
    setState(() => _index = _profileIndex);
  }

  Future<void> _openPushedMarketplaceOrder() async {
    final orderId = PushService.orderToOpen.value;
    if (orderId == null || !mounted) return;
    PushService.orderToOpen.value = null;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: orderId),
      ),
    );
    if (mounted) _loadBusinessOrders();
  }

  Future<void> _openPushedConversation() async {
    final conversationId = PushService.conversationToOpen.value;
    if (conversationId == null || !mounted) return;
    PushService.conversationToOpen.value = null;
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('conversations/$conversationId');
      final conversation = data is Map ? data['conversation'] : null;
      if (conversation is! Map || !mounted) return;
      final target = Map<String, dynamic>.from(conversation);
      if (MediaQuery.sizeOf(context).width >= 980) {
        setState(() {
          _index = 0;
          _selectedConversation = target;
        });
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: target),
        ),
      );
      if (mounted) {
        chatListRefreshTick.value++;
        context.read<AuthStore>().refresh();
      }
    } catch (_) {
      // The conversation may have been removed.
    }
  }

  Future<void> _loadCallSeen() async {
    final prefs = await SharedPreferences.getInstance();
    final parsed = DateTime.tryParse(prefs.getString('calls_seen_at') ?? '');
    if (parsed != null) _callsSeenAt = parsed.toLocal();
    await _refreshSignals();
  }

  Future<void> _refreshSignals() async {
    if (!mounted) return;
    final auth = context.read<AuthStore>();
    await auth.refresh();
    if (!mounted) return;
    try {
      final data = await auth.api.get('calls', query: {'limit': '50'});
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const Iterable<Map>.empty();
      final prefs = await SharedPreferences.getInstance();
      final seenRaw = prefs.getString('calls_seen_at');
      final seenAt =
          DateTime.tryParse(seenRaw ?? '')?.toLocal() ?? _callsSeenAt;
      var missed = 0;
      for (final row in rows) {
        if ('${row['status'] ?? ''}' != 'missed') continue;
        final when = DateTime.tryParse('${row['created_at'] ?? ''}')?.toLocal();
        if (when != null && when.isAfter(seenAt)) missed++;
      }
      if (mounted) callLogMissed.value = missed;
    } catch (_) {
      // Keep the previous count when the call log cannot be loaded.
    }
  }

  Future<void> _loadBusinessOrders() async {
    if (!mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'driver', 'limit': '50'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const Iterable<Map>.empty();
      var active = rows
          .where(
              (row) => !['selesai', 'dibatalkan'].contains('${row['status']}'))
          .length;
      try {
        final market = await context.read<AuthStore>().api.get(
          'orders',
          query: {'role': 'provider', 'all_accounts': '1', 'limit': '50'},
        );
        final marketRows = market is Map && market['data'] is List
            ? (market['data'] as List).whereType<Map>()
            : const Iterable<Map>.empty();
        active += marketRows
            .where((row) =>
                !['completed', 'cancelled'].contains('${row['status']}'))
            .length;
      } catch (_) {}
      try {
        final jobs = await context.read<AuthStore>().api.get('broadcast/mine');
        final rows = jobs is Map && jobs['data'] is List
            ? (jobs['data'] as List).whereType<Map>()
            : const Iterable<Map>.empty();
        active += rows
            .where((row) => [
                  'ditugaskan',
                  'menuju_pickup',
                  'diambil',
                  'mengantar',
                ].contains('${row['status']}'))
            .length;
      } catch (_) {}
      if (mounted) setState(() => _businessActiveOrders = active);
    } catch (_) {}
  }

  Future<void> _loadRequesterOrders() async {
    if (!mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'requester', 'limit': '20'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((order) =>
                  !['selesai', 'dibatalkan'].contains('${order['status']}'))
              .toList()
          : <Map<String, dynamic>>[];
      final hasOffer = rows.any((order) =>
          '${order['status']}' == 'ditawar' &&
          '${order['last_offer_by'] ?? ''}' == 'driver');
      if (mounted) {
        setState(() {
          _requesterOrders = rows;
          _requesterOffer = hasOffer;
        });
      }
    } catch (_) {}
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders',
        query: {'role': 'customer', 'limit': '20'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((order) =>
                  !['completed', 'cancelled'].contains('${order['status']}'))
              .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _marketOrders = rows);
    } catch (_) {}
    try {
      final data = await context.read<AuthStore>().api.get(
            'broadcast/requester',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((job) => !['selesai', 'batal', 'kedaluwarsa']
                  .contains('${job['status']}'))
              .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _broadcastJobs = rows);
    } catch (_) {}
  }

  Future<void> _openOrderChat(Map<String, dynamic> order) async {
    final conversationId = order['conversation_id'];
    if (conversationId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$conversationId',
          );
      final conversation = data is Map && data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
          : null;
      if (!mounted || conversation == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: conversation),
        ),
      );
      if (mounted) _loadRequesterOrders();
    } catch (_) {}
  }

  Future<void> _showRequesterOrders() async {
    await _loadRequesterOrders();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final order in _requesterOrders)
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('${order['driver_name'] ?? ''}'),
                subtitle: Text(
                  '${order['status']} · ${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                ),
                trailing: currentOrderPrice(order) != null
                    ? Text(
                        formatMoney(
                            '${order['currency']}', currentOrderPrice(order)),
                      )
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openOrderChat(order);
                },
              ),
            for (final order in _marketOrders)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(
                    '${(order['provider'] as Map?)?['display_name'] ?? ''}'),
                subtitle: Text(
                  '${orderStatusLabel('${order['status']}')} · ${formatMoney('${order['currency']}', order['total'] as num?)}',
                ),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderDetailScreen(
                        orderId: order['order_id'] as int,
                        initial: order,
                      ),
                    ),
                  );
                  if (mounted) _loadRequesterOrders();
                },
              ),
            for (final job in _broadcastJobs)
              ListTile(
                leading: const Icon(Icons.local_taxi_outlined),
                title: Text(
                  '${job['pickup_label'] ?? ''} → ${job['drop_label'] ?? ''}',
                ),
                subtitle: Text(
                  '${broadcastStatusLabel(context, job)} · '
                  '${((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km · '
                  '${formatMoney('${job['currency']}', job['price'] as num?)}',
                ),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final driverId = job['driver_account_id'];
                  if (driverId is int && driverId > 0) {
                    try {
                      final data = await context
                          .read<AuthStore>()
                          .api
                          .post('conversations', {
                        'type': 'direct',
                        'account_id': driverId,
                      });
                      final raw = data['conversation'];
                      final conversation =
                          raw is Map ? Map<String, dynamic>.from(raw) : null;
                      if (conversation != null && mounted) {
                        // Same routing as map orders: two-pane on tablets,
                        // pushed room on phones.
                        openConversationRequest.value = conversation;
                      }
                    } catch (error) {
                      if (mounted) showErrorSnack(context, error);
                    }
                  } else {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            BroadcastStatusScreen(jobId: job['job_id'] as int),
                      ),
                    );
                  }
                  if (mounted) _loadRequesterOrders();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkPendingOrderCalls() async {
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      for (final call in calls) {
        final extra = call.extra;
        if (extra == null) continue;
        if ('${extra['kind']}' == 'broadcast_offer') {
          if (mounted) {
            setState(() => _index = 2);
            broadcastRefreshTick.value++;
          }
          break;
        }
        if ('${extra['kind']}' == 'marketplace_order') {
          final orderId = int.tryParse('${extra['order_id']}');
          if (orderId != null && orderId > 0) {
            if (mounted) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => OrderDetailScreen(orderId: orderId),
                ),
              );
            }
            break;
          }
          continue;
        }
        if ('${extra['kind']}' != 'chat_order') continue;
        final driver = int.tryParse('${extra['driver_account_id']}');
        final auth = context.read<AuthStore>();
        if (driver != null && driver != auth.activeAccountId) {
          await auth.switchAccount(driver);
        }
        businessTabRequest.value = 0;
        chatOrdersRefreshTick.value++;
        if (mounted) setState(() => _index = 2);
        break;
      }
    } catch (_) {}
  }

  void _onOrderOpen() {
    if (!mounted || orderOpenRequest.value == null) return;
    setState(() => _index = 2);
    orderOpenRequest.value = null;
  }

  /// Opens a conversation requested by another screen (e.g. an order placed
  /// from the map) on the Chat tab.
  Future<void> _onConversationOpen() async {
    final target = openConversationRequest.value;
    if (!mounted || target == null) return;
    openConversationRequest.value = null;
    if (MediaQuery.sizeOf(context).width >= 980) {
      setState(() {
        _index = 0;
        _selectedConversation = target;
      });
    } else {
      setState(() => _index = 0);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: target),
        ),
      );
    }
    if (!mounted) return;
    chatListRefreshTick.value++;
    chatOrdersRefreshTick.value++;
    context.read<AuthStore>().refresh();
    _loadRequesterOrders();
  }

  void _onSearchFocus() {
    if (!mounted || _searchFocus == searchFocusMode.value) return;
    setState(() => _searchFocus = searchFocusMode.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Android captures the current route when it enters PiP. If a route is
      // active but the user already left the directions page, open it again so
      // the mini window shows the map instead of the home screen.
      final target = DirectionService.instance.active;
      if (target != null &&
          !DirectionService.instance.directionsOpen &&
          !_pipDirectionPushed) {
        _pipDirectionPushed = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || DirectionService.instance.directionsOpen) return;
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DirectionsScreen(target: target),
            ),
          );
        });
      }
    }
    if (state == AppLifecycleState.paused) {
      // Realtime stays connected; nothing to poll here.
    } else if (state == AppLifecycleState.resumed) {
      _pipDirectionPushed = false;
      chatListRefreshTick.value++;
      _loadRequesterOrders();
      _refreshSignals();
      _loadPendingRatings();
      _showNextAlert();
      UpdateService.instance.maybeAutoCheck();
    }
  }

  @override
  void dispose() {
    searchFocusMode.removeListener(_onSearchFocus);
    chatOrdersRefreshTick.removeListener(_loadRequesterOrders);
    chatOrdersRefreshTick.removeListener(_loadBusinessOrders);
    orderOpenRequest.removeListener(_onOrderOpen);
    openConversationRequest.removeListener(_onConversationOpen);
    profileTabRequest.removeListener(_onProfileTabRequest);
    _orderEventsSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    PushService.conversationToOpen.removeListener(_openPushedConversation);
    PushService.orderToOpen.removeListener(_openPushedMarketplaceOrder);
    super.dispose();
  }

  /// Queues persistent in-app alerts for rejected/expired orders and prompts
  /// the requester for a rating when an order is completed.
  void _onOrderStatusEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final eventName = '${event['event']}';
    if (eventName.startsWith('call.')) {
      // Missed-call badge and active call state, no polling needed.
      _refreshSignals();
      return;
    }
    if (eventName == 'reconnected') {
      _loadRequesterOrders();
      _loadBusinessOrders();
      _refreshSignals();
      return;
    }
    if (eventName == 'broadcast.updated' || eventName == 'broadcast.created') {
      _loadRequesterOrders();
      _loadBusinessOrders();
      if (eventName == 'broadcast.updated') {
        final payload = event['payload'];
        if (payload is Map) {
          final job = Map<String, dynamic>.from(payload);
          if (['selesai', 'batal', 'kedaluwarsa']
              .contains('${job['status']}')) {
            DirectionService.instance.stopIfRef('broadcast_${job['job_id']}');
          }
          final myId = context.read<AuthStore>().user?['user_id'];
          if ('${job['status']}' == 'selesai' &&
              job['requester_user_id'] == myId &&
              job['rating'] == null) {
            _enqueueRating(job, kind: 'broadcast');
          }
        }
      }
      return;
    }
    if (eventName == 'order.updated') {
      _loadRequesterOrders();
      _loadBusinessOrders();
      final payload = event['payload'];
      if (payload is Map) {
        final order = Map<String, dynamic>.from(payload);
        if (['completed', 'cancelled'].contains('${order['status']}')) {
          DirectionService.instance.stopIfRef('market_${order['order_id']}');
        }
        final myId = context.read<AuthStore>().user?['user_id'];
        if ('${order['status']}' == 'completed' &&
            order['customer_user_id'] == myId &&
            order['rating'] == null) {
          _enqueueRating(order, kind: 'market');
        }
      }
      return;
    }
    if (eventName != 'chat_order.updated') return;
    // Any order change moves the active counts and the header list.
    _loadRequesterOrders();
    _loadBusinessOrders();
    final payload = event['payload'];
    if (payload is! Map) return;
    final order = Map<String, dynamic>.from(payload);
    if (['selesai', 'dibatalkan'].contains('${order['status']}')) {
      DirectionService.instance.stopIfRef('chat_order_${order['order_id']}');
    }
    final myAccounts = context
        .read<AuthStore>()
        .accounts
        .map((account) => account['account_id']);
    final isDriver = myAccounts.contains(order['driver_account_id']);
    if (isDriver) return;
    final status = '${order['status']}';
    if (status == 'dibatalkan') {
      final cancelledBy = '${order['cancelled_by'] ?? ''}';
      if (cancelledBy != 'driver' && cancelledBy != 'system') return;
      _enqueueAlert(order);
      return;
    }
    if (status == 'selesai') {
      _requesterOffer = false;
      _enqueueRating(order);
      return;
    }
    if (status == 'disetujui') {
      if (_requesterOffer) setState(() => _requesterOffer = false);
      return;
    }
    if (status == 'ditawar' && '${order['last_offer_by']}' == 'driver') {
      if (mounted) setState(() => _requesterOffer = true);
      _notifyOffer(order);
    }
  }

  void _notifyOffer(Map<String, dynamic> order) {
    final id = order['order_id'];
    if (id is! int) return;
    final key = '$id:${order['driver_price']}:${order['updated_at']}';
    if (!_offerNotified.add(key)) return;
    // The open chat already shows the updated offer on its order card; a
    // snackbar on top of the conversation is redundant noise.
    final conversationId = order['conversation_id'];
    if (conversationId is int &&
        ChatPresence.activeConversationId == conversationId) {
      return;
    }
    final price = currentOrderPrice(order);
    final currency = '${order['currency'] ?? 'IDR'}';
    final distance =
        ((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
    final text = price == null
        ? UiText.t(context, 'Penawaran baru dari driver')
        : '${UiText.t(context, 'Penawaran baru dari driver')} · '
            '${formatMoney(currency, price)} · $distance km';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.price_change_outlined,
                color: Color(0xFFB45309), size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
        duration: const Duration(seconds: 8),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: UiText.t(context, 'Lihat'),
          onPressed: () {
            final conversationId = order['conversation_id'];
            if (conversationId is int) {
              PushService.conversationToOpen.value = conversationId;
              _openPushedConversation();
            }
          },
        ),
      ),
    );
  }

  Future<void> _loadPersistedAlerts() async {
    final alerts = await OrderAlertStore.loadAlerts();
    if (!mounted || alerts.isEmpty) return;
    var changed = false;
    for (final alert in alerts) {
      final id = alert['order_id'];
      if (id is! int) continue;
      if (_pendingAlerts.any((item) => item['order_id'] == id)) continue;
      _pendingAlerts.add(alert);
      changed = true;
    }
    if (changed) _showNextAlert();
  }

  void _enqueueAlert(Map<String, dynamic> order) {
    final id = order['order_id'];
    if (id is! int) return;
    if (_pendingAlerts.any((item) => item['order_id'] == id)) return;
    final alert = <String, dynamic>{
      'order_id': id,
      'conversation_id': order['conversation_id'],
      'cancelled_by': '${order['cancelled_by'] ?? ''}',
      'reason': '${order['cancel_reason'] ?? ''}',
      'distance_m': order['distance_m'],
      'price': currentOrderPrice(order),
      'currency': '${order['currency'] ?? 'IDR'}',
    };
    _pendingAlerts.add(alert);
    OrderAlertStore.saveAlerts(_pendingAlerts);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNextAlert());
  }

  void _showNextAlert() {
    if (!mounted || _bannerVisible || _pendingAlerts.isEmpty) return;
    final alert = _pendingAlerts.first;
    final scheme = Theme.of(context).colorScheme;
    final by = '${alert['cancelled_by']}';
    final title = by == 'driver'
        ? UiText.t(context, 'Order ditolak driver')
        : UiText.t(context, 'Order kedaluwarsa');
    final reason = '${alert['reason'] ?? ''}'.trim();
    final distance =
        ((alert['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
    final price = alert['price'];
    final summary = [
      if (reason.isNotEmpty) reason,
      '$distance km',
      if (price != null) formatMoney('${alert['currency']}', price),
    ].join(' · ');
    _bannerVisible = true;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearMaterialBanners();
    final controller = messenger.showMaterialBanner(
      MaterialBanner(
        backgroundColor: scheme.errorContainer,
        leading: Icon(
          by == 'driver' ? Icons.block : Icons.timer_off_outlined,
          color: scheme.onErrorContainer,
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.onErrorContainer,
              ),
            ),
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onErrorContainer.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
        forceActionsBelow: true,
        actions: [
          TextButton(
            onPressed: () {
              _dismissAlert();
            },
            child: Text(UiText.t(context, 'OK'),
                style: TextStyle(color: scheme.onErrorContainer)),
          ),
          TextButton(
            onPressed: () {
              final conversationId = alert['conversation_id'];
              _dismissAlert();
              if (conversationId is int) {
                PushService.conversationToOpen.value = conversationId;
                _openPushedConversation();
              }
            },
            child: Text(UiText.t(context, 'Lihat chat'),
                style: TextStyle(color: scheme.onErrorContainer)),
          ),
        ],
      ),
    );
    controller.closed.then((_) {
      _bannerVisible = false;
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showNextAlert());
    });
  }

  void _dismissAlert() {
    if (_pendingAlerts.isNotEmpty) {
      _pendingAlerts.removeAt(0);
      OrderAlertStore.saveAlerts(_pendingAlerts);
    }
    ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
    _bannerVisible = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showNextAlert();
      _maybeShowRating();
    });
  }

  Future<void> _loadPendingRatings() async {
    if (!mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'requester', 'limit': '20'},
      );
      if (!mounted || data is! Map || data['data'] is! List) return;
      for (final row in (data['data'] as List).whereType<Map>()) {
        final order = Map<String, dynamic>.from(row);
        if ('${order['status']}' != 'selesai') continue;
        if (order['rating'] != null) continue;
        final id = order['order_id'];
        if (id is! int) continue;
        final shown = await OrderAlertStore.ratingShownCount(id);
        if (shown >= 2) continue;
        _enqueueRating(order);
      }
    } catch (_) {}
    try {
      final jobs = await context.read<AuthStore>().api.get(
            'broadcast/requester',
          );
      if (!mounted || jobs is! Map || jobs['data'] is! List) return;
      for (final row in (jobs['data'] as List).whereType<Map>()) {
        final job = Map<String, dynamic>.from(row);
        if ('${job['status']}' != 'selesai') continue;
        if (job['rating'] != null) continue;
        final id = job['job_id'];
        if (id is! int) continue;
        final shown = await OrderAlertStore.ratingShownCount(-id);
        if (shown >= 2) continue;
        _enqueueRating(job, kind: 'broadcast');
      }
    } catch (_) {}
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders',
        query: {'role': 'customer', 'status': 'completed', 'limit': '20'},
      );
      if (!mounted || data is! Map || data['data'] is! List) return;
      final myId = context.read<AuthStore>().user?['user_id'];
      for (final row in (data['data'] as List).whereType<Map>()) {
        final order = Map<String, dynamic>.from(row);
        if ('${order['status']}' != 'completed') continue;
        if (order['rating'] != null) continue;
        final customer = order['customer'];
        if (myId == null || customer is! Map || customer['user_id'] != myId) {
          continue;
        }
        final id = order['order_id'];
        if (id is! int) continue;
        final shown = await OrderAlertStore.ratingShownCount(2000000000 + id);
        if (shown >= 2) continue;
        _enqueueRating(order, kind: 'market');
      }
    } catch (_) {}
  }

  void _enqueueRating(Map<String, dynamic> order, {String kind = 'chat'}) {
    final rawId = kind == 'broadcast' ? order['job_id'] : order['order_id'];
    if (rawId is! int) return;
    // Separate key ranges keep chat orders (positive), broadcast jobs
    // (negative) and marketplace orders (2e9+) from colliding in the locally
    // persisted rating-prompt counters.
    final keyId = switch (kind) {
      'broadcast' => -rawId,
      'market' => 2000000000 + rawId,
      _ => rawId,
    };
    if (_ratingQueued.contains(keyId)) return;
    _ratingQueued.add(keyId);
    final provider = order['provider'];
    final providerName = kind == 'market'
        ? ('${order['provider_name'] ?? ''}'.trim().isNotEmpty
            ? '${order['provider_name']}'
            : provider is Map
                ? '${provider['display_name'] ?? ''}'
                : '')
        : '';
    _ratingQueue.add({
      'id': rawId,
      'key_id': keyId,
      'kind': kind,
      'distance_m': order['distance_m'],
      'code': '${order['code'] ?? ''}',
      'provider_name': providerName,
      'price': kind == 'broadcast'
          ? (order['price'] as num?)
          : kind == 'market'
              ? (order['total'] as num?)
              : currentOrderPrice(order),
      'currency': '${order['currency'] ?? 'IDR'}',
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowRating());
  }

  Future<void> _maybeShowRating() async {
    if (!mounted ||
        _ratingShowing ||
        _bannerVisible ||
        _pendingAlerts.isNotEmpty ||
        _ratingQueue.isEmpty) {
      return;
    }
    final order = _ratingQueue.first;
    final id = order['id'];
    final keyId = order['key_id'];
    final kind = '${order['kind'] ?? 'chat'}';
    if (id is! int || keyId is! int) {
      _ratingQueue.removeAt(0);
      return;
    }
    _ratingShowing = true;
    await OrderAlertStore.markRatingShown(keyId);
    final price = order['price'];
    final parts = <String>[UiText.t(context, 'Order selesai')];
    if (kind == 'market') {
      final providerName = '${order['provider_name'] ?? ''}'.trim();
      final code = '${order['code'] ?? ''}'.trim();
      if (providerName.isNotEmpty) {
        parts.add(providerName);
      } else if (code.isNotEmpty) {
        parts.add(code);
      }
    } else {
      final distance =
          ((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
      parts.add('$distance km');
    }
    if (price != null) {
      parts.add(formatMoney('${order['currency']}', price as num?));
    }
    final subtitle = parts.join(' · ');
    final result = await showRateOrderDialog(context, subtitle: subtitle);
    _ratingQueue.removeAt(0);
    _ratingShowing = false;
    if (result != null && mounted) {
      try {
        final path = switch (kind) {
          'broadcast' => 'broadcast/$id/rate',
          'market' => 'orders/$id/rate',
          _ => 'chat-orders/$id/rate',
        };
        await context.read<AuthStore>().api.post(
              path,
              {'rating': result.stars, 'body': result.body},
              null,
            );
        await OrderAlertStore.markRated(keyId);
        chatOrdersRefreshTick.value++;
        if (kind == 'broadcast') broadcastRefreshTick.value++;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(UiText.t(context, 'Terima kasih atas penilaian Anda')),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (_) {}
    } else {
      // "Nanti": allow one more reminder on a later app session.
    }
    _maybeShowRating();
  }

  Future<void> _openChatTab() async {
    final auth = context.read<AuthStore>();
    await auth.markChatNotificationsRead(force: true);
    chatListRefreshTick.value++;
    await auth.refresh();
  }

  /// Unread notifications are an "exists" signal, so the profile tab shows a
  /// dot. Chat and order counts keep their numeric badges.
  Widget _badgeWrap(Widget child, int count) {
    if (count <= 0) return child;
    return Badge(
      smallSize: 8,
      backgroundColor: Theme.of(context).colorScheme.error,
      child: child,
    );
  }

  Widget _navProfileAvatar({double radius = 16}) {
    final auth = context.read<AuthStore>();
    return AccountTypeAvatar(
      account: auth.activeAccount,
      radius: radius,
      token: auth.api.accessToken,
      showStatusDot: false,
      showBadge: false,
    );
  }

  Widget _badgedIcon(IconData icon, int count) {
    if (count <= 0) return Icon(icon);
    return Badge(
      label: Text(count > 9 ? '9+' : '$count'),
      child: Icon(icon),
    );
  }

  /// Bisnis icon: pulses and shows the active order count while any order is
  /// still unfinished.
  Widget _businessIcon(IconData icon) {
    final child =
        _businessActiveOrders > 0 ? _PulsingIcon(icon: icon) : Icon(icon);
    if (_businessActiveOrders <= 0) return child;
    return Badge(
      label: Text(
        _businessActiveOrders > 99 ? '99+' : '$_businessActiveOrders',
      ),
      child: child,
    );
  }

  void _selectTab(int value) {
    if (searchFocusMode.value) {
      FocusManager.instance.primaryFocus?.unfocus();
      searchFocusMode.value = false;
    }
    if (_index == 0 && value != 0) {
      context.read<AuthStore>().markChatNotificationsRead(force: true);
    }
    setState(() => _index = value);
    if (value == 0) _openChatTab();
  }

  Widget _railScale(Widget child, bool selected) {
    return _RailBounce(selected: selected, child: child);
  }

  Future<void> _openActiveRoute() async {
    final target = DirectionService.instance.active;
    if (target == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  Widget _railTip(String label, Widget child) =>
      Tooltip(message: label, child: child);

  List<NavigationRailDestination> _railDestinations(
    int chatBadge,
    AppLocalizations l10n,
  ) {
    final businessLabel = UiText.t(context, 'Bisnis');
    final profileLabel = UiText.t(context, 'Profil');
    return [
      NavigationRailDestination(
        icon: _railTip(
            l10n.navChat,
            _railScale(_badgedIcon(Icons.chat_bubble_outline, chatBadge),
                _index == 0)),
        selectedIcon: _railTip(l10n.navChat,
            _railScale(_badgedIcon(Icons.chat_bubble, chatBadge), _index == 0)),
        label: Text(l10n.navChat),
      ),
      NavigationRailDestination(
        icon: _railTip(l10n.navMap,
            _railScale(const Icon(Icons.public_outlined), _index == 1)),
        selectedIcon: _railTip(
            l10n.navMap, _railScale(const Icon(Icons.public), _index == 1)),
        label: Text(l10n.navMap),
      ),
      if (_businessActive)
        NavigationRailDestination(
          icon: _railTip(
              businessLabel,
              _railScale(
                  _businessIcon(Icons.storefront_outlined), _index == 2)),
          selectedIcon: _railTip(businessLabel,
              _railScale(_businessIcon(Icons.storefront), _index == 2)),
          label: Text(businessLabel),
        ),
      NavigationRailDestination(
        icon: _railTip(
            l10n.navPost,
            _railScale(const Icon(Icons.photo_library_outlined),
                _index == (_businessActive ? 3 : 2))),
        selectedIcon: _railTip(
            l10n.navPost,
            _railScale(const Icon(Icons.photo_library),
                _index == (_businessActive ? 3 : 2))),
        label: Text(l10n.navPost),
      ),
      NavigationRailDestination(
        icon: _railTip(
          profileLabel,
          _railScale(
            _badgeWrap(
              _navProfileAvatar(),
              context.read<AuthStore>().unreadNotifications,
            ),
            _index == _profileIndex,
          ),
        ),
        selectedIcon: _railTip(
          profileLabel,
          _railScale(
            _badgeWrap(
              _navProfileAvatar(),
              context.read<AuthStore>().unreadNotifications,
            ),
            _index == _profileIndex,
          ),
        ),
        label: Text(profileLabel),
      ),
    ];
  }

  Widget _emptyChatPane(ThemeData theme) {
    final scheme = theme.colorScheme;
    return ColoredBox(
      color: Colors.transparent,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, size: 48, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              UiText.t(context, 'Pilih percakapan'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              UiText.t(context, 'Percakapan dibuka di kolom ini.'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: FilledButton.tonalIcon(
                onPressed: () => ChatListScreen.newChatRequests.value++,
                icon: const Icon(Icons.add, size: 18),
                label: Text(UiText.t(context, 'Chat baru')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tablet landscape: conversation list on the left, active room on the
  /// right. The room is part of the shell instead of a pushed route.
  Widget _twoPaneChat(AuthStore auth, double listWidth) {
    final conversation = _selectedConversation;
    return Row(
      children: [
        SizedBox(
          width: listWidth,
          child: ChatListScreen(
            active: _index == 0,
            selectedConversationId: conversation?['conversation_id'] as int?,
            onOpenConversation: (selected) {
              setState(() => _selectedConversation = selected);
            },
            onConversationRemoved: (conversationId) {
              final selected = _selectedConversation?['conversation_id'];
              if (selected != conversationId) return;
              setState(() => _selectedConversation = null);
            },
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: conversation == null
              ? _emptyChatPane(Theme.of(context))
              : ChatRoomScreen(
                  key: ValueKey(conversation['conversation_id']),
                  conversation: conversation,
                  embedded: true,
                  active: _index == 0,
                  onClosed: () {
                    setState(() => _selectedConversation = null);
                    chatListRefreshTick.value++;
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final l10n = AppLocalizations.of(context);
    if (_index == 0 && auth.unreadChatNotifications > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) auth.markChatNotificationsRead();
      });
    }
    if (_lastActiveAccountId != auth.activeAccountId) {
      _lastActiveAccountId = auth.activeAccountId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chatListRefreshTick.value++;
      });
    }
    return Scaffold(
      // Let maps/lists continue behind the floating pill navigation.
      extendBody: true,
      // Map and Chat must not resize when a keyboard opens: the map would
      // jump and the chat FABs (Log/Kontak/+) would be pulled up with it.
      // Scrolling content in those tabs simply stays behind the keyboard.
      resizeToAvoidBottomInset: _index != 0 && _index != 1,
      body: SafeArea(
        top: true,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final twoPane = constraints.maxWidth >= 980;
            final listWidth = (constraints.maxWidth * 0.3).clamp(320.0, 420.0);
            final content = Stack(
              children: [
                IndexedStack(
                  index: _index,
                  children: [
                    twoPane
                        ? _twoPaneChat(auth, listWidth)
                        : ChatListScreen(active: _index == 0),
                    MapScreen(active: _index == 1),
                    if (_businessActive) BusinessScreen(active: _index == 2),
                    FeedScreen(active: _index == _feedIndex),
                    const ProfileScreen(),
                  ],
                ),
                Positioned.fill(
                  child: _GlobalFloatingActions(
                    orderCount: _requesterOrders.length +
                        _marketOrders.length +
                        _broadcastJobs.length,
                    orderOffer: _requesterOffer,
                    onOrder: () {
                      setState(() => _requesterOffer = false);
                      _loadRequesterOrders();
                      _showRequesterOrders();
                    },
                    onRoute: _openActiveRoute,
                  ),
                ),
              ],
            );
            // Tablets and wide screens get a left navigation rail so the
            // landscape layout uses the width instead of a bottom bar.
            if (constraints.maxWidth < 700) return content;
            final scheme = Theme.of(context).colorScheme;
            return Row(
              children: [
                Material(
                  color: scheme.surface,
                  child: SafeArea(
                    right: false,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: IconButton(
                            tooltip: UiText.t(
                              context,
                              _railCompact ? 'Perluas menu' : 'Ciutkan menu',
                            ),
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () =>
                                setState(() => _railCompact = !_railCompact),
                            icon: Icon(
                              _railCompact
                                  ? Icons.chevron_right
                                  : Icons.chevron_left,
                            ),
                          ),
                        ),
                        Expanded(
                          child: NavigationRail(
                            selectedIndex: _index,
                            onDestinationSelected: _selectTab,
                            labelType: _railCompact
                                ? NavigationRailLabelType.none
                                : NavigationRailLabelType.all,
                            groupAlignment: -0.92,
                            minWidth: _railCompact ? 64 : 88,
                            // Always pass an explicit colour: an
                            // IconThemeData with only a size overrides the
                            // Material defaults and leaves the glyphs black
                            // (invisible on the dark rail).
                            indicatorColor: scheme.primaryContainer,
                            selectedIconTheme: IconThemeData(
                              size: 24,
                              color: scheme.onPrimaryContainer,
                            ),
                            unselectedIconTheme: IconThemeData(
                              size: 22,
                              color: scheme.onSurfaceVariant,
                            ),
                            selectedLabelTextStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                            unselectedLabelTextStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                            ),
                            destinations: _railDestinations(
                              _index == 0 ? 0 : auth.unreadChatNotifications,
                              l10n,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                VerticalDivider(width: 1, color: scheme.outlineVariant),
                Expanded(child: content),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _searchFocus
          ? null
          : MediaQuery.sizeOf(context).width < 700
              ? _BottomNavigation(
                  selectedIndex: _index,
                  onDestinationSelected: _selectTab,
                  destinations: [
                    NavigationDestination(
                      icon: _badgedIcon(
                        Icons.chat_bubble_outline,
                        _index == 0 ? 0 : auth.unreadChatNotifications,
                      ),
                      selectedIcon: _badgedIcon(
                        Icons.chat_bubble,
                        _index == 0 ? 0 : auth.unreadChatNotifications,
                      ),
                      label: l10n.navChat,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.public_outlined),
                      selectedIcon: const Icon(Icons.public),
                      label: l10n.navMap,
                    ),
                    if (_businessActive)
                      NavigationDestination(
                        icon: _businessIcon(Icons.storefront_outlined),
                        selectedIcon: _businessIcon(Icons.storefront),
                        label: UiText.t(context, 'Bisnis'),
                      ),
                    NavigationDestination(
                      icon: const Icon(Icons.photo_library_outlined),
                      selectedIcon: const Icon(Icons.photo_library),
                      label: l10n.navPost,
                    ),
                    NavigationDestination(
                      icon: _badgeWrap(_navProfileAvatar(radius: 13),
                          auth.unreadNotifications),
                      selectedIcon: _badgeWrap(_navProfileAvatar(radius: 13),
                          auth.unreadNotifications),
                      label: UiText.t(context, 'Profil'),
                    ),
                  ],
                )
              : null,
    );
  }
}

/// Material [NavigationBar] with an iOS-friendly height.
///
/// The default height (80 pt) plus the home-indicator safe area made the bar
/// visibly taller than a native iOS tab bar on iPhone. The safe area is kept
/// (so labels never sit under the indicator) but the content height is
/// reduced on iOS. Android keeps the Material default.
class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < destinations.length; i++)
              Expanded(
                child: _NavItem(
                  destination: destinations[i],
                  selected: i == selectedIndex,
                  onTap: () => onDestinationSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Telegram-style tab: icon + label inside a pill highlight when selected.
/// Tapping plays a springy squash-and-pop animation on the icon.
class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _scale = _bounceScale(_controller);
  late final Animation<double> _lift = _bounceLift(_controller);

  @override
  void didUpdateWidget(covariant _NavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) _play();
  }

  void _play() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      child: SizedBox.expand(
        child: Material(
          color: Colors.transparent,
          child: Tooltip(
            message: widget.destination.label,
            excludeFromSemantics: true,
            waitDuration: const Duration(milliseconds: 500),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () {
                _play();
                widget.onTap();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Semantics(
                  container: true,
                  label: widget.destination.label,
                  button: true,
                  selected: selected,
                  excludeSemantics: true,
                  onTap: widget.onTap,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        child: AnimatedBuilder(
                          animation: _controller,
                          child: IconTheme(
                            data: IconThemeData(size: 21, color: color),
                            child: selected
                                ? (widget.destination.selectedIcon ??
                                    widget.destination.icon)
                                : widget.destination.icon,
                          ),
                          builder: (context, child) => Transform.translate(
                            offset: Offset(0, _lift.value),
                            child: Transform.scale(
                              scale: _scale.value,
                              child: child,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          widget.destination.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.1,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Springy pop used when a navigation icon is tapped (Telegram-like):
/// quick squash, overshoot, settle.
Animation<double> _bounceScale(AnimationController controller) {
  return TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.84)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 18,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.84, end: 1.22)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.22, end: 0.94)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 24,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.94, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 28,
    ),
  ]).animate(controller);
}

Animation<double> _bounceLift(AnimationController controller) {
  return TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: -3.5)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 42,
    ),
    TweenSequenceItem(
      tween: Tween(begin: -3.5, end: 0.0)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 58,
    ),
  ]).animate(controller);
}

/// Tablet rail icon that bounces when it becomes selected.
class _RailBounce extends StatefulWidget {
  const _RailBounce({required this.child, required this.selected});

  final Widget child;
  final bool selected;

  @override
  State<_RailBounce> createState() => _RailBounceState();
}

class _RailBounceState extends State<_RailBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _scale = _bounceScale(_controller);

  @override
  void didUpdateWidget(covariant _RailBounce oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected &&
        widget.selected &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: widget.selected ? 1.22 : 1.0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => Transform.scale(
          scale: _scale.value,
          child: child,
        ),
      ),
    );
  }
}

/// Icon that gently pulses (used for the Bisnis tab while an order is active).
class _PulsingIcon extends StatefulWidget {
  const _PulsingIcon({required this.icon});

  final IconData icon;

  @override
  State<_PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<_PulsingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.scale(
        scale: 1 + 0.18 * _controller.value,
        child: child,
      ),
      child: Icon(widget.icon),
    );
  }
}

/// Large, animated, draggable floating buttons for the two important header
/// actions: the active order list and the active route. Visible on every tab.
class _GlobalFloatingActions extends StatefulWidget {
  const _GlobalFloatingActions({
    required this.orderCount,
    required this.orderOffer,
    required this.onOrder,
    required this.onRoute,
  });

  final int orderCount;
  final bool orderOffer;
  final VoidCallback onOrder;
  final Future<void> Function() onRoute;

  @override
  State<_GlobalFloatingActions> createState() => _GlobalFloatingActionsState();
}

class _GlobalFloatingActionsState extends State<_GlobalFloatingActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);
  Offset? _offset;
  Offset? _dragDown;
  Offset? _dragStart;
  bool _dragging = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: DirectionService.instance,
      builder: (context, _) {
        final activeRoute = DirectionService.instance.active;
        final showRoute =
            DirectionService.instance.navigating && activeRoute != null;
        final showOrder = widget.orderCount > 0;
        if (!showRoute && !showOrder) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final double groupHeight = (showOrder ? 82.0 : 0) +
                (showRoute ? 82.0 : 0) +
                (showOrder && showRoute ? 10.0 : 0);
            // Keep clear of the map attribution line at the bottom-left.
            final defaultPos = Offset(16, size.height - groupHeight - 170);
            final pos = _offset ?? defaultPos;
            final dx = pos.dx.clamp(8.0, size.width - 64);
            final dy = pos.dy.clamp(8.0, size.height - groupHeight - 8);
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: _dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: dx,
                  top: dy,
                  child: GestureDetector(
                    onPanDown: (down) {
                      _dragDown = down.globalPosition;
                      _dragStart = Offset(dx, dy);
                      if (!_dragging) setState(() => _dragging = true);
                    },
                    onPanUpdate: (drag) {
                      final start = _dragStart;
                      final origin = _dragDown;
                      if (start == null || origin == null) return;
                      final next = start + (drag.globalPosition - origin);
                      final maxDx = size.width - 64;
                      final maxDy = size.height - groupHeight - 8;
                      setState(() {
                        _offset = Offset(
                          next.dx
                              .clamp(8.0, maxDx < 8.0 ? 8.0 : maxDx)
                              .toDouble(),
                          next.dy
                              .clamp(8.0, maxDy < 8.0 ? 8.0 : maxDy)
                              .toDouble(),
                        );
                      });
                    },
                    onPanEnd: (_) => _snap(size, groupHeight),
                    onPanCancel: () => _snap(size, groupHeight),
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, child) => Transform.scale(
                        scale: 1 + 0.05 * _pulse.value,
                        child: child,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showOrder)
                            _floatButton(
                              icon: Icons.receipt_long,
                              label: 'Order aktif',
                              badge: widget.orderCount,
                              highlight: widget.orderOffer,
                              onTap: widget.onOrder,
                            ),
                          if (showOrder && showRoute)
                            const SizedBox(height: 10),
                          if (showRoute)
                            _floatButton(
                              icon: Icons.navigation,
                              label: 'Rute aktif',
                              onTap: () => widget.onRoute(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _snap(Size size, double groupHeight) {
    final pos = _offset;
    if (pos == null) {
      _dragDown = null;
      _dragStart = null;
      return;
    }
    final maxDx = size.width - 64;
    final maxDy = size.height - groupHeight - 8;
    final centerX = pos.dx + 28;
    final snappedDx =
        maxDx < 8.0 ? 8.0 : (centerX < size.width / 2 ? 8.0 : maxDx);
    final snappedDy = maxDy < 8.0 ? 8.0 : pos.dy.clamp(8.0, maxDy);
    setState(() {
      _offset = Offset(snappedDx, snappedDy);
      _dragging = false;
      _dragDown = null;
      _dragStart = null;
    });
  }

  Widget _floatButton({
    required IconData icon,
    required String label,
    int badge = 0,
    bool highlight = false,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final background = highlight ? const Color(0xFFF59E0B) : scheme.primary;
    final foreground = highlight ? Colors.black : scheme.onPrimary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: UiText.t(context, label),
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: background.withValues(alpha: 0.35),
                    blurRadius: 14,
                    spreadRadius: 1,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Icon(icon, color: foreground, size: 26),
                  ),
                  if (badge > 0)
                    Positioned(
                      right: -6,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: scheme.error,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              UiText.t(context, label),
              style:
                  const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
