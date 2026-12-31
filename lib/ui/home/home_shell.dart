import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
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
import '../../state/web_nav_memory.dart';
import '../../state/search_focus.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../map/map_screen.dart';
import '../orders/broadcast_status_screen.dart';
import '../orders/order_detail_screen.dart';
import '../profile/profile_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/byderr_logo.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_navigation.dart';
import '../widgets/rate_order_dialog.dart';
import '../theme.dart';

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
  OverlayEntry? _alertEntry;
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
    chatOrdersRefreshTick.addListener(_loadRequesterOrders);
    chatOrdersRefreshTick.addListener(_loadBusinessOrders);
    PushService.conversationToOpen.addListener(_openPushedConversation);
    PushService.orderToOpen.addListener(_openPushedMarketplaceOrder);
    _orderEventsSub =
        context.read<AuthStore>().ws.events.listen(_onOrderStatusEvent);
    // Defer initial network work until after the first frame (staggered) so
    // opening the app does not fire every tab's requests at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreWebNavigation();
      _loadRequesterOrders();
      _loadBusinessOrders();
      _loadPersistedAlerts();
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        if (mounted) _loadCallSeen();
      });
      _loadPendingRatings();
    });
    if (PushService.conversationToOpen.value != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openPushedConversation(),
      );
    }
  }

  String? _tabKeyForIndex(int index) {
    if (index == 0) return 'chat';
    if (index == 1) return 'map';
    if (_businessActive && index == 2) return 'business';
    if (index == _feedIndex) return 'post';
    if (index == _profileIndex) return 'profile';
    return null;
  }

  int? _indexForTabKey(String? key) {
    switch (key) {
      case 'chat':
        return 0;
      case 'map':
        return 1;
      case 'business':
        return _businessActive ? 2 : null;
      case 'post':
        return _feedIndex;
      case 'profile':
        return _profileIndex;
    }
    return null;
  }

  Object? get _webUserId => context.read<AuthStore>().user?['user_id'];

  void _saveTab() {
    final key = _tabKeyForIndex(_index);
    if (key != null) unawaited(WebNavMemory.saveTab(_webUserId, key));
  }

  Future<void> _restoreWebNavigation() async {
    if (!mounted) return;
    final userId = _webUserId;
    final savedTab = await WebNavMemory.loadTab(userId);
    final savedChat = await WebNavMemory.loadChat(userId);
    if (!mounted) return;
    final savedIndex = _indexForTabKey(savedTab);
    if (savedTab != 'chat') {
      if (savedIndex != null && savedIndex != _index) {
        setState(() => _index = savedIndex);
      }
      if (savedChat != null) unawaited(WebNavMemory.clearChat(userId));
      return;
    }
    if (_index != 0) setState(() => _index = 0);
    if (savedChat == null) return;
    if (MediaQuery.sizeOf(context).width >= 980) {
      setState(() => _selectedConversation = savedChat);
      return;
    }
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => ChatRoomScreen(conversation: savedChat),
      ),
    );
    if (mounted) unawaited(WebNavMemory.clearChat(userId));
  }

  void _onProfileTabRequest() {
    if (!mounted) return;
    setState(() => _index = _profileIndex);
    _saveTab();
  }

  Future<void> _openPushedMarketplaceOrder() async {
    final orderId = PushService.orderToOpen.value;
    if (orderId == null || !mounted) return;
    PushService.orderToOpen.value = null;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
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
        FluentPageRoute<void>(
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
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: conversation),
        ),
      );
      if (mounted) _loadRequesterOrders();
    } catch (_) {}
  }

  Future<void> _showRequesterOrders() async {
    await _loadRequesterOrders();
    if (!mounted) return;
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final order in _requesterOrders)
              ListTile(
                leading: const Icon(FluentIcons.payment_card),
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
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  _openOrderChat(order);
                },
              ),
            for (final order in _marketOrders)
              ListTile(
                leading: const Icon(FluentIcons.shop),
                title: Text(
                    '${(order['provider'] as Map?)?['display_name'] ?? ''}'),
                subtitle: Text(
                  '${orderStatusLabel('${order['status']}')} · ${formatMoney('${order['currency']}', order['total'] as num?)}',
                ),
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await Navigator.of(context).push(
                    FluentPageRoute<void>(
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
                leading: const Icon(FluentIcons.taxi),
                title: Text(
                  '${job['pickup_label'] ?? ''} → ${job['drop_label'] ?? ''}',
                ),
                subtitle: Text(
                  '${broadcastStatusLabel(context, job)} · '
                  '${((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km · '
                  '${formatMoney('${job['currency']}', job['price'] as num?)}',
                ),
                onPressed: () async {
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
                      FluentPageRoute<void>(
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
                FluentPageRoute<void>(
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
    final userId = _webUserId;
    unawaited(WebNavMemory.saveTab(userId, 'chat'));
    unawaited(WebNavMemory.saveChat(userId, target));
    if (MediaQuery.sizeOf(context).width >= 980) {
      setState(() {
        _index = 0;
        _selectedConversation = target;
      });
    } else {
      setState(() => _index = 0);
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: target),
        ),
      );
      unawaited(WebNavMemory.clearChat(userId));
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
            FluentPageRoute<void>(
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
    final alertEntry = _alertEntry;
    _alertEntry = null;
    if (alertEntry != null && alertEntry.mounted) alertEntry.remove();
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
    _showOfferToast(
      text,
      onView: () {
        final conversationId = order['conversation_id'];
        if (conversationId is int) {
          PushService.conversationToOpen.value = conversationId;
          _openPushedConversation();
        }
      },
    );
  }

  /// Fluent InfoBar toast with a quick action, used for incoming driver offers.
  void _showOfferToast(String text, {required VoidCallback onView}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    var removed = false;
    void remove() {
      if (removed) return;
      removed = true;
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (toastContext) => Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: InfoBar.warning(
              title: Text(text),
              action: HyperlinkButton(
                onPressed: () {
                  remove();
                  onView();
                },
                child: Text(UiText.t(toastContext, 'Lihat')),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future<void>.delayed(const Duration(seconds: 8), remove);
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
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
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
    _alertEntry?.remove();
    _alertEntry = OverlayEntry(
      builder: (bannerContext) => Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: InfoBar.error(
                  title: Text(title),
                  content: Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isLong: true,
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HyperlinkButton(
                        onPressed: _dismissAlert,
                        child: Text(UiText.t(bannerContext, 'OK')),
                      ),
                      const SizedBox(width: 8),
                      HyperlinkButton(
                        onPressed: () {
                          final conversationId = alert['conversation_id'];
                          _dismissAlert();
                          if (conversationId is int) {
                            PushService.conversationToOpen.value =
                                conversationId;
                            _openPushedConversation();
                          }
                        },
                        child: Text(UiText.t(bannerContext, 'Lihat chat')),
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
    overlay.insert(_alertEntry!);
  }

  void _dismissAlert() {
    if (_pendingAlerts.isNotEmpty) {
      _pendingAlerts.removeAt(0);
      OrderAlertStore.saveAlerts(_pendingAlerts);
    }
    final entry = _alertEntry;
    _alertEntry = null;
    if (entry != null && entry.mounted) entry.remove();
    _bannerVisible = false;
    if (!mounted) return;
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
        if (order['is_pos'] == true ||
            '${order['notes'] ?? ''}'.contains('[POS#')) {
          continue;
        }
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
    if (kind == 'market' &&
        (order['is_pos'] == true ||
            '${order['notes'] ?? ''}'.contains('[POS#'))) {
      return;
    }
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
          showAppToast(
            context,
            UiText.t(context, 'Terima kasih atas penilaian Anda'),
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
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          end: -2,
          top: -2,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: context.sekitar.danger,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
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

  void _selectTab(int value) {
    if (searchFocusMode.value) {
      FocusManager.instance.primaryFocus?.unfocus();
      searchFocusMode.value = false;
    }
    if (_index == 0 && value != 0) {
      context.read<AuthStore>().markChatNotificationsRead(force: true);
    }
    setState(() => _index = value);
    _saveTab();
    if (value != 0 || _selectedConversation == null) {
      unawaited(WebNavMemory.clearChat(_webUserId));
    } else {
      unawaited(WebNavMemory.saveChat(
        _webUserId,
        _selectedConversation!,
      ));
    }
    if (value == 0) _openChatTab();
  }

  Future<void> _openActiveRoute() async {
    final target = DirectionService.instance.active;
    if (target == null) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  List<NavigationPaneItem> _paneItems(AuthStore auth, AppLocalizations l10n) {
    final chatBadge = _index == 0 ? 0 : auth.unreadChatNotifications;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final tile = WidgetStateProperty.resolveWith<Color?>((states) {
      return states.contains(WidgetState.hovered)
          ? theme.resources.subtleFillColorSecondary
          : Colors.transparent;
    });
    final selectedTile = WidgetStatePropertyAll(
      accent.withValues(alpha: 0.14),
    );
    PaneItem item({
      required Widget icon,
      required Widget title,
      InfoBadge? infoBadge,
    }) =>
        PaneItem(
          icon: icon,
          title: title,
          infoBadge: infoBadge,
          tileColor: tile,
          selectedTileColor: selectedTile,
          body: const SizedBox.shrink(),
        );
    return [
      item(
        icon: const Icon(FluentIcons.chat, size: 19),
        title: Text(l10n.navChat),
        infoBadge: chatBadge > 0
            ? InfoBadge.critical(
                source: Text(chatBadge > 9 ? '9+' : '$chatBadge'),
              )
            : null,
      ),
      item(
        icon: const Icon(FluentIcons.map_pin, size: 19),
        title: Text(l10n.navMap),
      ),
      if (_businessActive)
        item(
          icon: const Icon(FluentIcons.shop, size: 19),
          title: Text(UiText.t(context, 'Bisnis')),
          infoBadge: _businessActiveOrders > 0
              ? InfoBadge.critical(
                  source: Text(
                    _businessActiveOrders > 99
                        ? '99+'
                        : '$_businessActiveOrders',
                  ),
                )
              : null,
        ),
      item(
        icon: const Icon(FluentIcons.photo, size: 19),
        title: Text(l10n.navPost),
      ),
      item(
        icon: _badgeWrap(
          _navProfileAvatar(radius: 14),
          auth.unreadNotifications,
        ),
        title: Text(UiText.t(context, 'Profil')),
      ),
    ];
  }

  PaneItemAction _railToggleItem() {
    final label = UiText.t(
      context,
      _railCompact ? 'Perluas menu' : 'Ciutkan menu',
    );
    return PaneItemAction(
      icon: Icon(
        _railCompact ? FluentIcons.chevron_right : FluentIcons.chevron_left,
      ),
      title: Text(label),
      tooltip: label,
      onTap: () => setState(() => _railCompact = !_railCompact),
    );
  }

  List<AppNavDestination> _phoneDestinations(
    AuthStore auth,
    AppLocalizations l10n,
  ) {
    return [
      AppNavDestination(
        icon: FluentIcons.chat,
        label: l10n.navChat,
        badge: _index == 0 ? null : auth.unreadChatNotifications,
      ),
      AppNavDestination(icon: FluentIcons.map_pin, label: l10n.navMap),
      if (_businessActive)
        AppNavDestination(
          icon: FluentIcons.shop,
          label: UiText.t(context, 'Bisnis'),
          badge:
              _businessActiveOrders > 0 ? _businessActiveOrders : null,
        ),
      AppNavDestination(icon: FluentIcons.photo, label: l10n.navPost),
      AppNavDestination(
        icon: FluentIcons.contact,
        customIcon: _navProfileAvatar(radius: 10),
        label: UiText.t(context, 'Profil'),
        dot: auth.unreadNotifications > 0,
      ),
    ];
  }

  Widget _emptyChatPane() {
    final theme = FluentTheme.of(context);
    final resources = theme.resources;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            FluentIcons.chat,
            size: 48,
            color: resources.textFillColorDisabled,
          ),
          const SizedBox(height: 12),
          Text(
            UiText.t(context, 'Pilih percakapan'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: resources.textFillColorPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            UiText.t(context, 'Percakapan dibuka di kolom ini.'),
            style: TextStyle(
              fontSize: 12,
              color: resources.textFillColorSecondary,
            ),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: FilledButton(
              onPressed: () => ChatListScreen.newChatRequests.value++,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      UiText.t(context, 'Chat baru'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Tablet landscape: conversation list on the left, active room on the
  /// right. The room is part of the shell instead of a pushed route.
  Widget _twoPaneChat(AuthStore auth, double listWidth) {
    final conversation = _selectedConversation;
    final dividerColor = FluentTheme.of(context).resources.dividerStrokeColorDefault;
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
              unawaited(WebNavMemory.clearChat(_webUserId));
            },
          ),
        ),
        SizedBox(
          width: 1,
          child: Center(
            child: Container(width: 1, color: dividerColor),
          ),
        ),
        Expanded(
          child: conversation == null
              ? _emptyChatPane()
              : ChatRoomScreen(
                  key: ValueKey(conversation['conversation_id']),
                  conversation: conversation,
                  embedded: true,
                  active: _index == 0,
                  onClosed: () {
                    setState(() => _selectedConversation = null);
                    unawaited(WebNavMemory.clearChat(_webUserId));
                    chatListRefreshTick.value++;
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildContent(AuthStore auth, double shellWidth) {
    final twoPane = shellWidth >= 980;
    final listWidth = (shellWidth * 0.3).clamp(320.0, 420.0).toDouble();
    return Stack(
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
            ProfileScreen(active: _index == _feedIndex + 1),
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
    return LayoutBuilder(
      builder: (context, outer) {
        final shellWidth = outer.maxWidth;
        final wide = shellWidth >= 700;
        // Map and Chat must not resize when a keyboard opens: the map would
        // jump and the chat FABs (Log/Kontak/+) would be pulled up with it.
        // Scrolling content in those tabs simply stays behind the keyboard.
        final resizeForKeyboard = _index != 0 && _index != 1;
        if (!wide) {
          return ScaffoldPage(
            padding: EdgeInsets.zero,
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: resizeForKeyboard,
            content: SafeArea(
              top: true,
              bottom: false,
              child: _buildContent(auth, shellWidth),
            ),
            footer: _searchFocus
                ? null
                : AppBottomNav(
                    currentIndex: _index,
                    onSelected: _selectTab,
                    destinations: _phoneDestinations(auth, l10n),
                  ),
          );
        }
        // Tablets and wide screens get a Fluent navigation pane on the left
        // so the landscape layout uses the width instead of a bottom bar.
        final theme = FluentTheme.of(context);
        return SafeArea(
          top: true,
          bottom: false,
          child: FluentTheme(
            data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
            child: NavigationPaneTheme(
              data: NavigationPaneThemeData(
                backgroundColor: theme.micaBackgroundColor,
                selectedTextStyle: WidgetStatePropertyAll(
                  TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.accentColor.normal,
                  ),
                ),
                unselectedTextStyle: WidgetStatePropertyAll(
                  TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
                selectedIconColor: WidgetStatePropertyAll(
                  theme.accentColor.normal,
                ),
                unselectedIconColor: WidgetStatePropertyAll(
                  theme.resources.textFillColorSecondary,
                ),
                labelPadding: const EdgeInsetsDirectional.only(start: 10),
                iconPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
              ),
              child: NavigationView(
              pane: NavigationPane(
                selected: _index,
                onChanged: _selectTab,
                displayMode: _railCompact
                    ? PaneDisplayMode.compact
                    : PaneDisplayMode.expanded,
                header: _railCompact
                    ? null
                    : const Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(10, 0, 8, 0),
                        child: ByderrLogo(height: 24),
                      ),
                size: const NavigationPaneSize(
                  compactWidth: 64,
                  openWidth: 232,
                  headerHeight: 56,
                ),
                toggleable: false,
                items: _paneItems(auth, l10n),
                footerItems: [_railToggleItem()],
              ),
              paneBodyBuilder: (item, body) {
                return _buildContent(auth, shellWidth);
              },
            ),
            ),
          ),
        );
      },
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

class _GlobalFloatingActionsState extends State<_GlobalFloatingActions> {
  final GlobalKey _groupKey = GlobalKey();
  Offset? _offset;
  Offset? _dragDown;
  Offset? _dragStart;
  bool _dragging = false;

  double _measureWidth() {
    final box = _groupKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) return box.size.width;
    return 160;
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
            final both = showOrder && showRoute;
            final horizontal = both && size.width > size.height;
            final groupHeight = horizontal ? 44.0 : (both ? 96.0 : 44.0);
            // Landscape has no bottom navigation: keep the pill below the
            // map zoom controls and above the attribution line. Portrait
            // leaves room for the bottom navigation.
            final isLandscape = size.width > size.height;
            final defaultPos = Offset(
              12,
              size.height - groupHeight - (isLandscape ? 28 : 170),
            );
            final pos = _offset ?? defaultPos;
            final measured = _measureWidth();
            final safeMaxDx = size.width - measured - 8;
            final maxDx = safeMaxDx < 8 ? 8.0 : safeMaxDx;
            final safeMaxDy = size.height - groupHeight - 8;
            final maxDy = safeMaxDy < 8 ? 8.0 : safeMaxDy;
            final dx = pos.dx.clamp(8.0, maxDx).toDouble();
            final dy = pos.dy.clamp(8.0, maxDy).toDouble();

            final orderButton = showOrder
                ? _floatButton(
                    icon: FluentIcons.receipt_check,
                    label: UiText.t(context, 'Order aktif'),
                    tooltip: UiText.t(context, 'Order aktif'),
                    badge: widget.orderCount,
                    highlight: widget.orderOffer,
                    onTap: widget.onOrder,
                  )
                : null;
            final routeButton = showRoute
                ? _floatButton(
                    icon: FluentIcons.map_directions,
                    label: UiText.t(context, 'Rute aktif'),
                    tooltip: UiText.t(
                      context,
                      'Rute aktif ke {0}',
                      [activeRoute.name],
                    ),
                    onTap: () => widget.onRoute(),
                  )
                : null;
            final gap = horizontal
                ? const SizedBox(width: 8)
                : const SizedBox(height: 8);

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
                    behavior: HitTestBehavior.opaque,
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
                      final measuredNow = _measureWidth();
                      final safeMaxX = size.width - measuredNow - 8;
                      final maxX = safeMaxX < 8 ? 8.0 : safeMaxX;
                      final safeMaxY = size.height - groupHeight - 8;
                      final maxY = safeMaxY < 8 ? 8.0 : safeMaxY;
                      setState(() {
                        _offset = Offset(
                          next.dx.clamp(8.0, maxX).toDouble(),
                          next.dy.clamp(8.0, maxY).toDouble(),
                        );
                      });
                    },
                    onPanEnd: (_) => _snap(size, groupHeight),
                    onPanCancel: () => _snap(size, groupHeight),
                    child: KeyedSubtree(
                      key: _groupKey,
                      child: horizontal
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                orderButton!,
                                gap,
                                routeButton!,
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (orderButton != null) orderButton,
                                if (both) gap,
                                if (routeButton != null) routeButton,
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
    final measured = _measureWidth();
    final safeMaxDx = size.width - measured - 8;
    final maxDx = safeMaxDx < 8 ? 8.0 : safeMaxDx;
    final safeMaxDy = size.height - groupHeight - 8;
    final maxDy = safeMaxDy < 8 ? 8.0 : safeMaxDy;
    final centerX = pos.dx + measured / 2;
    final snappedDx =
        maxDx <= 8.0 ? 8.0 : (centerX < size.width / 2 ? 8.0 : maxDx);
    final snappedDy = maxDy <= 8.0 ? 8.0 : pos.dy.clamp(8.0, maxDy).toDouble();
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
    required String tooltip,
    int badge = 0,
    bool highlight = false,
    required VoidCallback onTap,
  }) {
    final theme = FluentTheme.of(context);
    final palette = context.sekitar;
    final dark = theme.brightness == Brightness.dark;
    final background = highlight ? palette.warningBright : theme.accentColor.normal;
    final foreground = highlight
        ? Colors.black
        : theme.accentColor.basedOnLuminance();
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              height: 44,
              constraints: const BoxConstraints(minWidth: 44),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: foreground.withValues(alpha: 0.16),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.38 : 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: foreground, size: 17),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                  if (badge > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: palette.danger,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: TextStyle(
                          color: palette.danger.basedOnLuminance(),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
