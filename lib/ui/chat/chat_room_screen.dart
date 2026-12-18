import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart' show AssetEntity;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';

import '../../config.dart';
import '../../core/ws_client.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../../services/media_opener.dart';
import '../../services/message_sound.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../../state/chat_cache.dart';
import 'attachment_sheet.dart';
import 'create_poll_screen.dart';
import '../../state/chat_presence.dart';
import '../calls/call_status_screen.dart';
import '../common.dart';
import '../orders/broadcast_status_screen.dart';
import '../orders/order_detail_screen.dart';
import '../orders/order_payment_screen.dart';
import '../widgets/app_network_image.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/pulse_builder.dart';
import '../widgets/side_vehicle_icon.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/cancel_reason_dialog.dart';
import '../widgets/countdown_text.dart';
import '../widgets/pulse_price.dart';
import '../widgets/price_offer_dialog.dart';
import '../widgets/block_account_action.dart';
import '../widgets/report_account_dialog.dart';
import '../business/chat_order_screen.dart';
import '../business/order_track_screen.dart';
import '../map/directions_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/group_avatar.dart';
import '../widgets/theme_map_tile_layer.dart';
import 'group_info_screen.dart';
import 'group_map_screen.dart';
import 'forward_sheet.dart';
import '../widgets/app_dialog.dart';

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.conversation,
    this.embedded = false,
    this.active = true,
    this.onClosed,
  });

  final Map<String, dynamic> conversation;

  /// Tablet two-pane mode: the room is part of the shell, not a pushed route.
  final bool embedded;

  /// Whether this embedded room's tab is currently visible (for animations).
  final bool active;

  /// Called instead of popping when [embedded] and the room should close.
  final VoidCallback? onClosed;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen>
    with WidgetsBindingObserver {
  late final int _conversationId =
      widget.conversation['conversation_id'] as int;
  final _message = TextEditingController();
  Map<String, dynamic>? _replyTo;
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  final Set<int> _incomingIds = {};
  final Map<int, Timer> _incomingTimers = {};
  StreamSubscription? _wsSubscription;
  late final WsClient _ws;
  Timer? _poll;
  Timer? _orderTick;
  bool _orderExpiredHandled = false;
  bool _loading = true;
  bool _sending = false;
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;
  List<double> _ampSamples = [];
  bool _recording = false;
  String _galleryTab = 'photo';
  List<Map<String, dynamic>> _pinnedMessages = [];
  int _disappearSeconds = 0;
  Timer? _disappearTimer;
  bool _chatSearchActive = false;
  String _chatSearchQuery = '';
  final TextEditingController _chatSearch = TextEditingController();
  String? _recordPath;
  Duration _recordElapsed = Duration.zero;
  Timer? _recordTimer;
  int _lastId = 0;
  String? _groupTitle;
  final Map<int, String> _memberNames = {};
  final Map<int, String> _typingNames = {};
  final Map<int, Timer> _typingTimers = {};
  Timer? _typingStop;
  DateTime? _lastTypingSent;
  int? _peerAccountId;
  int? _sendAccountId;
  int _nextLocalId = -1;
  bool _peerIsContact = true;
  bool _contactBusy = false;
  bool _paused = false;
  bool _pinned = false;
  bool _muted = false;
  bool _hasMore = false;
  bool _loadingOlder = false;
  bool _initialScrollDone = false;
  bool _userInteracted = false;
  bool _autoStickBottom = true;
  String? _liveMineExpiresAt;
  int _liveOthers = 0;
  double? _liveOtherLat;
  double? _liveOtherLng;
  String? _liveOtherName;
  bool _liveBusy = false;
  Timer? _livePoll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ChatPresence.activeConversationId = _conversationId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    });
    _inputFocus.addListener(_onInputFocus);
    _ws = context.read<AuthStore>().ws;
    _sendAccountId = widget.conversation['my_account_id'] as int?;
    _pinned = widget.conversation['pinned'] == true;
    final pinnedList = widget.conversation['pinned_messages'];
    if (pinnedList is List) {
      _pinnedMessages = pinnedList
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } else {
      final pinnedPayload = widget.conversation['pinned_message'];
      _pinnedMessages = pinnedPayload is Map
          ? [Map<String, dynamic>.from(pinnedPayload)]
          : [];
    }
    _disappearSeconds =
        int.tryParse('${widget.conversation['disappear_seconds'] ?? 0}') ?? 0;
    _syncDisappearTimer();
    _muted = widget.conversation['muted'] == true;
    final draft = ChatDrafts.text(_conversationId);
    if (draft != null) _message.text = draft;
    CallService.instance.setGroupCallFromConversation(widget.conversation);
    _ws.subscribe(_conversationId);
    _loadActiveOrder();
    _loadLiveLocations();
    _livePoll = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadLiveLocations(),
    );
    // Only watches for expiry; the countdown chip animates itself, so the
    // chat room is no longer rebuilt every second.
    _orderTick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final active = _orderHistory
          .where((order) =>
              ['terkirim', 'ditawar'].contains('${order['status']}') &&
              '${order['expires_at'] ?? ''}'.isNotEmpty)
          .toList();
      if (active.isEmpty) {
        _orderExpiredHandled = false;
        return;
      }
      final expired = active
          .any((order) => negotiationCountdown(order['expires_at']) == '00:00');
      if (expired && !_orderExpiredHandled) {
        _orderExpiredHandled = true;
        _loadActiveOrder();
      }
    });
    _wsSubscription = _ws.events.listen((event) {
      if (!mounted) return;
      // Broadcast updates are delivered on the user channel (no
      // conversation_id), so refresh the order cards before that check. The
      // endpoint only returns jobs for this conversation.
      if ('${event['event']}' == 'broadcast.updated' ||
          '${event['event']}' == 'order.updated' ||
          '${event['event']}' == 'market_order.card') {
        _loadActiveOrder();
        return;
      }
      if (event['conversation_id'] != _conversationId) return;
      final payload = event['payload'];
      if (payload is! Map) return;
      final message = Map<String, dynamic>.from(payload);
      final name = '${event['event']}';
      if (name == 'message.created' || name == 'message.updated') {
        _upsert(message);
        if (name == 'message.created') {
          _markRead(message);
          context.read<AuthStore>().markChatNotificationsRead(
                conversationId: _conversationId,
              );
        }
      } else if (name == 'broadcast.card' || name == 'broadcast.updated') {
        _loadActiveOrder();
      } else if (name == 'reconnected') {
        _loadActiveOrder();
      } else if (name == 'chat_order.updated') {
        var prevPayment = '';
        for (final row in _orderHistory) {
          if (row['order_id'] == payload['order_id']) {
            prevPayment = '${row['payment_status'] ?? ''}';
          }
        }
        final nextPayment = '${payload['payment_status'] ?? ''}';
        _loadActiveOrder();
        if (nextPayment != prevPayment &&
            (nextPayment == 'paid' || nextPayment == 'failed')) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(UiText.t(
                context,
                nextPayment == 'paid'
                    ? 'Pembayaran diterima'
                    : 'Pembayaran gagal')),
            backgroundColor: nextPayment == 'paid'
                ? const Color(0xFF16A34A)
                : const Color(0xFFDC2626),
          ));
        }
      } else if (name == 'typing') {
        final userId = payload['user_id'] as int?;
        if (userId != null &&
            userId != context.read<AuthStore>().user?['user_id']) {
          final typingName =
              '${payload['display_name'] ?? UiText.t(context, 'Seseorang')}';
          _typingTimers[userId]?.cancel();
          if (payload['is_typing'] == true) {
            setState(() => _typingNames[userId] = typingName);
            _typingTimers[userId] = Timer(const Duration(seconds: 4), () {
              if (mounted) setState(() => _typingNames.remove(userId));
            });
          } else {
            setState(() => _typingNames.remove(userId));
          }
        }
      } else if (name == 'live_location.updated' ||
          name == 'live_location.stopped') {
        _loadLiveLocations();
      } else if (name == 'conversation.updated') {
        setState(() {
          if (payload['title'] != null) {
            _groupTitle = '${payload['title']}';
          }
          widget.conversation['avatar_media_id'] = payload['avatar_media_id'];
        });
      } else if (name == 'message.poll') {
        final messageId = payload['message_id'];
        final poll = payload['poll'];
        if (messageId is int && poll is Map) {
          setState(() {
            final index = _messages
                .indexWhere((item) => item['message_id'] == messageId);
            if (index >= 0) {
              _messages[index]['poll'] = Map<String, dynamic>.from(poll);
            }
          });
        }
      } else if (name == 'message.reaction') {
        final messageId = payload['message_id'];
        final reactions = payload['reactions'];
        final userId = payload['user_id'];
        final reaction = payload['reaction'];
        final myId = context.read<AuthStore>().user?['user_id'];
        if (messageId is int && reactions is Map) {
          setState(() {
            final index =
                _messages.indexWhere((item) => item['message_id'] == messageId);
            if (index >= 0) {
              _messages[index]['reactions'] =
                  Map<String, dynamic>.from(reactions);
              if (userId == myId) {
                _messages[index]['my_reaction'] =
                    reaction is String && reaction.isNotEmpty ? reaction : null;
              }
            }
          });
          final index =
              _messages.indexWhere((item) => item['message_id'] == messageId);
          if (index >= 0) {
            ChatCache.upsert(_conversationId, _messages[index]);
          }
        }
      } else if (name == 'messages.delivered') {
        final ids = payload['message_ids'];
        final myId = context.read<AuthStore>().user?['user_id'];
        if (ids is List) {
          setState(() {
            for (final item in _messages) {
              if (item['sender_user_id'] != myId) continue;
              if (!ids.contains(item['message_id'])) continue;
              item['delivered_count'] =
                  ((item['delivered_count'] as int? ?? 0) < 1)
                      ? 1
                      : item['delivered_count'];
            }
          });
          for (final item in _messages) {
            if (item['sender_user_id'] == myId) {
              ChatCache.upsert(_conversationId, item);
            }
          }
        }
      } else if (name == 'read.updated') {
        final readId = payload['message_id'];
        final myId = context.read<AuthStore>().user?['user_id'];
        if (readId is int) {
          setState(() {
            for (final item in _messages) {
              if (item['sender_user_id'] != myId) continue;
              final id = item['message_id'];
              if (id is! int || id > readId) continue;
              item['delivered_count'] = 1;
              item['read_count'] = 1;
            }
          });
          for (final item in _messages) {
            if (item['sender_user_id'] == myId) {
              ChatCache.upsert(_conversationId, item);
            }
          }
        }
      } else if (name == 'conversation.disappear') {
        final seconds =
            int.tryParse('${message['disappear_seconds'] ?? 0}') ?? 0;
        setState(() => _disappearSeconds = seconds);
        _syncDisappearTimer();
      } else if (name == 'pinned.message') {
        final list = message['pinned_messages'];
        setState(() {
          if (list is List) {
            _pinnedMessages = list
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
          } else {
            final pinned = message['pinned_message'];
            _pinnedMessages = pinned is Map
                ? [Map<String, dynamic>.from(pinned)]
                : [];
          }
        });
      } else if (name == 'message.deleted') {
        if (_pinnedMessages.any(
            (item) => item['message_id'] == message['message_id'])) {
          setState(() {
            _pinnedMessages.removeWhere(
                (item) => item['message_id'] == message['message_id']);
          });
        }
        final index = _messages
            .indexWhere((item) => item['message_id'] == message['message_id']);
        if (index >= 0) {
          final deletedMediaId = _messages[index]['media_id'];
          setState(() {
            _messages[index]['deleted_at'] = message['deleted_at'];
            _messages[index]['body'] = null;
            _messages[index]['media_id'] = null;
          });
          if (deletedMediaId is int) {
            unawaited(_evictMedia(deletedMediaId));
          }
        }
        ChatCache.markDeleted(_conversationId, message);
      }
    });
    final auth = context.read<AuthStore>();
    auth.markChatNotificationsRead(conversationId: _conversationId);
    _scroll.addListener(_onScroll);
    // Paint cached messages immediately on the first frame (also across app
    // restarts) instead of waiting for the API + spinner.
    ChatCache.hydrate(_conversationId);
    final cached = ChatCache.messages(_conversationId);
    if (ChatCache.has(_conversationId) && cached.isNotEmpty) {
      _messages.addAll(cached);
      _lastId = ChatCache.lastId(_conversationId);
      _loading = false;
      // Optimistically allow loading older pages; a short page disables it.
      _hasMore = true;
      _scrollToBottom();
      _markRead(_messages.last);
      _pollNew();
    } else {
      // No usable cache (first open, or every cached message was deleted):
      // always fetch from the server so the room and polling are alive.
      _load();
    }
    if (widget.conversation['type'] == 'group') {
      _loadConversation();
    } else {
      _loadContactState();
    }
    _startPoll();
  }

  void _onInputFocus() {
    if (mounted) setState(() {});
    if (!_inputFocus.hasFocus) return;
    Future.delayed(
        const Duration(milliseconds: 120), () => _scrollToBottom(force: true));
    Future.delayed(
        const Duration(milliseconds: 380), () => _scrollToBottom(force: true));
  }

  List<Map<String, dynamic>> _orderHistory = [];
  List<Map<String, dynamic>> _broadcastJobs = [];
  List<Map<String, dynamic>> _marketOrders = [];
  final GlobalKey _scrollViewKey = GlobalKey();
  final Map<String, GlobalKey> _dateKeys = <String, GlobalKey>{};
  String? _stickyDayLabel;

  void _startPoll() {
    if (_paused) return;
    _poll ??= Timer.periodic(const Duration(seconds: 5), (_) {
      // WebSocket is the transport. While it is healthy there is nothing to
      // fetch; a reconnect triggers `reconnected`, which reloads the room.
      if (_ws.connected) return;
      _pollNew();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _orderTick?.cancel();
      _poll?.cancel();
      _poll = null;
    } else if (state == AppLifecycleState.resumed) {
      _paused = false;
      _pollNew();
      _startPoll();
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted || MediaQuery.of(context).viewInsets.bottom <= 0) return;
    Future.delayed(
        const Duration(milliseconds: 120), () => _scrollToBottom(force: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (ChatPresence.activeConversationId == _conversationId) {
      ChatPresence.activeConversationId = null;
    }
    _inputFocus.dispose();
    _ws.unsubscribe(_conversationId);
    _wsSubscription?.cancel();
    _poll?.cancel();
    _livePoll?.cancel();
    _typingStop?.cancel();
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    for (final timer in _incomingTimers.values) {
      timer.cancel();
    }
    _message.dispose();
    _scroll.dispose();
    _chatSearch.dispose();
    _disappearTimer?.cancel();
    _ampSub?.cancel();
    _recordTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _loadActiveOrder() async {
    var orders = _orderHistory;
    var broadcasts = _broadcastJobs;
    var marketOrders = _marketOrders;
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/chat-orders',
        query: {'all': '1'},
      );
      if (!mounted) return;
      orders = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
    } catch (_) {}
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/broadcasts',
      );
      if (!mounted) return;
      broadcasts = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
    } catch (_) {}
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/market-orders',
      );
      if (!mounted) return;
      marketOrders = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _orderHistory = orders;
      _broadcastJobs = broadcasts;
      _marketOrders = marketOrders;
    });
  }

  bool get _peerDriver {
    final peer = widget.conversation['peer'];
    final type = peer is Map ? '${peer['type_code'] ?? ''}' : '';
    return type.startsWith('driver_') || type == 'courier';
  }

  bool get _peerBusiness {
    final peer = widget.conversation['peer'];
    final type = peer is Map ? '${peer['type_code'] ?? ''}' : '';
    return type.isNotEmpty && type != 'personal';
  }

  Future<void> _openBusinessMenu() async {
    final peer = widget.conversation['peer'];
    final accountId = _peerAccountId;
    if (accountId == null) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_peerDriver)
                ListTile(
                  leading: const Icon(Icons.local_taxi_outlined),
                  title: Text(UiText.t(sheetContext, 'Order')),
                  onTap: () => Navigator.of(sheetContext).pop('order'),
                )
              else
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(UiText.t(sheetContext, 'Belum ada menu')),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == 'order' && mounted) {
      final result = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => ChatOrderScreen(
            conversationId: _conversationId,
            driverAccountId: accountId,
            driverName: peer is Map ? '${peer['display_name'] ?? ''}' : '',
          ),
        ),
      );
      if (result != null && mounted) {
        await _loadActiveOrder();
      }
    }
  }

  Future<void> _orderAction(String action, Map<String, dynamic> order) async {
    final id = order['order_id'];
    if (id is! int) return;
    String path = '';
    Map<String, dynamic>? body;
    switch (action) {
      case 'accept':
        path = 'chat-orders/$id/accept';
      case 'cancel':
        final isDriver = context.read<AuthStore>().accounts.any(
              (account) => account['account_id'] == order['driver_account_id'],
            );
        final reason = await showCancelReasonDialog(context, driver: isDriver);
        if (reason == null || reason.isEmpty) return;
        path = 'chat-orders/$id/cancel';
        body = {'reason': reason};
      case 'destination-report':
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title: Text(
                UiText.t(dialogContext, 'Tujuan tidak sesuai?')),
            content: Text(UiText.t(dialogContext,
                'Order akan dibatalkan dan dilaporkan. Lanjutkan?')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ),
        );
        if (ok != true) return;
        path = 'chat-orders/$id/destination-report';
        body = {'reason': 'Tujuan tidak sesuai dengan kesepakatan.'};
      case 'finish':
      case 'request-cancel':
      case 'approve-cancel':
      case 'reject-cancel':
        final labels = {
          'cancel': 'Batalkan order?',
          'finish': 'Selesaikan order?',
          'request-cancel': 'Minta driver membatalkan order?',
          'approve-cancel': 'Setujui pembatalan order?',
          'reject-cancel': 'Tolak pembatalan order?',
        };
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title:
                Text(UiText.t(dialogContext, labels[action] ?? 'Lanjutkan?')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ),
        );
        if (ok != true) return;
        path = 'chat-orders/$id/$action';
      case 'offer':
      case 'counter':
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        final result = await showPriceOfferDialog(
          context,
          title: UiText.t(
              context, action == 'offer' ? 'Tawar harga' : 'Tawar balik'),
          initial: currentOrderPrice(order),
          reference: action == 'offer'
              ? (order['requester_price'] as num?)?.toInt()
              : (order['driver_price'] as num?)?.toInt(),
          currency: '${order['currency'] ?? 'IDR'}',
          allowLock: action == 'offer',
        );
        if (result == null || result.price == null || result.price! <= 0) {
          return;
        }
        path = 'chat-orders/$id/$action';
        body = {'price': result.price};
        if (action == 'offer') {
          body['lock_price'] = result.lock;
        }
      case 'chat':
        _inputFocus.requestFocus();
        return;
      case 'pay':
        final changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => OrderPaymentScreen(order: order)),
        );
        await _loadActiveOrder();
        if (changed == true && context.mounted) {
          await context.read<AuthStore>().refresh();
        }
        return;
      case 'map':
        final start = order['start'];
        if ('${order['status']}' == 'disetujui' && start is Map) {
          final end = order['end'];
          final delivering = '${order['trip_phase'] ?? ''}' == 'delivering';
          final pickup = DirectionTarget(
            name: '${start['label'] ?? UiText.t(context, 'Titik awal')}',
            lat: (start['lat'] as num).toDouble(),
            lng: (start['lng'] as num).toDouble(),
          );
          final dropOff = end is Map
              ? DirectionTarget(
                  name: '${end['label'] ?? UiText.t(context, 'Tujuan')}',
                  lat: (end['lat'] as num).toDouble(),
                  lng: (end['lng'] as num).toDouble(),
                )
              : null;
          final target = delivering && dropOff != null ? dropOff : pickup;
          final next = delivering ? null : dropOff;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DirectionsScreen(
                target: target,
                nextTarget: next,
                onPickupStarted: () => _setTripPhase(order, 'pickup'),
                onDeliveryStarted: () => _setTripPhase(order, 'delivering'),
              ),
            ),
          );
          return;
        }
        final driverId = order['driver_account_id'];
        final peer = widget.conversation['peer'];
        if (driverId is int) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OrderTrackScreen(
                order: order,
                driverAccountId: driverId,
                driverName: peer is Map
                    ? '${peer['display_name'] ?? ''}'
                    : UiText.t(context, 'Driver'),
              ),
            ),
          );
        }
        return;
      default:
        return;
    }
    try {
      final driverId = order['driver_account_id'];
      final ownsDriver = context.read<AuthStore>().accounts.any(
            (account) => account['account_id'] == driverId,
          );
      await context.read<AuthStore>().api.post(
            path,
            body,
            ownsDriver && driverId is int ? '$driverId' : null,
          );
      await _loadActiveOrder();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _setTripPhase(Map<String, dynamic> order, String phase) async {
    final id = order['order_id'];
    if (id is! int || '${order['trip_phase'] ?? ''}' == phase) return;
    try {
      await context.read<AuthStore>().api.post(
            'chat-orders/$id/phase',
            {'phase': phase},
            order['driver_account_id'] is int
                ? '${order['driver_account_id']}'
                : null,
          );
      await _loadActiveOrder();
    } catch (_) {}
  }

  Future<void> _rateOrder(Map<String, dynamic> order) async {
    var stars = 5;
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Beri penilaian')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setDialogState(() => stars = i),
                      icon: Icon(
                        i <= stars ? Icons.star : Icons.star_border,
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                ],
              ),
              TextField(
                controller: controller,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: UiText.t(dialogContext, 'Tulis ulasan…'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      ),
    );
    final text = controller.text;
    controller.dispose();
    if (ok != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'chat-orders/${order['order_id']}/rate',
        {'rating': stars, 'body': text.trim()},
      );
      chatOrdersRefreshTick.value++;
      await _loadActiveOrder();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/messages',
        query: {'limit': '50'},
      );
      if (!mounted) return;
      final items = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _messages
          ..clear()
          ..addAll(items);
        _lastId = items.isEmpty ? 0 : items.last['message_id'] as int;
        _hasMore = items.length >= 50;
      });
      ChatCache.save(_conversationId, _messages);
      if (items.isNotEmpty) _markRead(items.last);
      _scrollToBottom();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadConversation() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$_conversationId',
          );
      if (!mounted || data is! Map || data['conversation'] is! Map) return;
      final conversation = Map<String, dynamic>.from(
        data['conversation'] as Map,
      );
      setState(() {
        _groupTitle = '${conversation['title'] ?? ''}';
        widget.conversation['avatar_media_id'] =
            conversation['avatar_media_id'];
        _pinned = conversation['pinned'] == true;
        _muted = conversation['muted'] == true;
        _memberNames.clear();
        final members = conversation['members'];
        if (members is List) {
          for (final member in members) {
            if (member is Map) {
              _memberNames[member['user_id'] as int] =
                  '${member['display_name'] ?? ''}';
            }
          }
        }
      });
    } catch (_) {
      // Group details are best-effort.
    }
  }

  void _closeRoom() {
    if (widget.onClosed != null) {
      widget.onClosed!();
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openGroupInfo() async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => GroupInfoScreen(
          conversationId: _conversationId,
          initial: widget.conversation,
        ),
      ),
    );
    if (!mounted) return;
    if (result == 'left') {
      _closeRoom();
      return;
    }
    await _loadConversation();
  }

  void _onTypingChanged(String value) {
    ChatDrafts.set(_conversationId, value);
    _typingStop?.cancel();
    if (value.trim().isEmpty) {
      _sendTyping(false);
      return;
    }
    final now = DateTime.now();
    if (_lastTypingSent == null ||
        now.difference(_lastTypingSent!) > const Duration(seconds: 2)) {
      _lastTypingSent = now;
      _sendTyping(true);
    }
    _typingStop = Timer(const Duration(seconds: 3), () => _sendTyping(false));
  }

  Future<void> _sendTyping(bool isTyping) async {
    try {
      await context.read<AuthStore>().api.post(
        'conversations/$_conversationId/typing',
        {'is_typing': isTyping},
      );
    } catch (_) {
      // Typing is best-effort.
    }
  }

  Future<void> _pollNew() async {
    // Nothing cached/newest id unknown: do a full load instead of stopping.
    if (_lastId <= 0) {
      if (!_loading) _load();
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/messages',
        query: {'after_id': '$_lastId', 'limit': '50'},
      );
      if (!mounted || data is! Map || data['data'] is! List) return;
      Map<String, dynamic>? newest;
      for (final raw in data['data'] as List) {
        if (raw is Map) {
          final message = Map<String, dynamic>.from(raw);
          _upsert(message);
          newest = message;
        }
      }
      if (newest != null) {
        _markRead(newest);
        context.read<AuthStore>().markChatNotificationsRead(
              conversationId: _conversationId,
            );
      }
    } catch (_) {
      // Polling is best-effort.
    }
  }

  void _upsert(Map<String, dynamic> message, {bool playSound = true}) {
    final id = message['message_id'];
    if (id == null || !mounted) return;
    var isNew = false;
    setState(() {
      final index = _messages.indexWhere((item) => item['message_id'] == id);
      if (index >= 0) {
        _messages[index] = message;
      } else {
        isNew = true;
        _messages.add(message);
        _messages.sort((a, b) =>
            (a['message_id'] as int).compareTo(b['message_id'] as int));
      }
      if (id is int && id > _lastId) _lastId = id;
    });
    ChatCache.upsert(_conversationId, message);
    if (isNew && id is int) {
      _incomingIds.add(id);
      _incomingTimers[id]?.cancel();
      _incomingTimers[id] = Timer(const Duration(milliseconds: 600), () {
        _incomingIds.remove(id);
      });
      final myId = context.read<AuthStore>().user?['user_id'];
      if (playSound && message['sender_user_id'] != myId) {
        MessageSound.play();
      }
    }
    final mine =
        message['sender_user_id'] == context.read<AuthStore>().user?['user_id'];
    _scrollToBottom(force: mine);
  }

  Future<void> _markRead(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id == null || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .post('conversations/$_conversationId/read', {'message_id': id});
    } catch (_) {
      // Read state can be retried on the next poll.
    }
  }

  void _addPending(Map<String, dynamic> pending) {
    setState(() => _messages.add(pending));
    MessageSound.play();
    _scrollToBottom(force: true);
  }

  void _removePending(int localId) {
    if (!mounted) return;
    setState(() {
      _messages.removeWhere((item) => item['message_id'] == localId);
    });
  }

  void _markPendingFailed(int localId) {
    if (!mounted) return;
    setState(() {
      final index =
          _messages.indexWhere((item) => item['message_id'] == localId);
      if (index >= 0) _messages[index]['failed'] = true;
    });
  }

  Map<String, dynamic> _pendingMessage({
    required String type,
    required String body,
    int? mediaId,
  }) {
    final myId = context.read<AuthStore>().user?['user_id'];
    return {
      'message_id': _nextLocalId--,
      'conversation_id': _conversationId,
      'sender_user_id': myId,
      'sender_account_id': _sendAccountId,
      'type': type,
      'body': body,
      'media_id': mediaId,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'pending': true,
      'delivered_count': 0,
      'read_count': 0,
    };
  }

  Future<void> _startVoiceRecording() async {
    if (_recording || _sending) return;
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          showErrorSnack(
              context, UiText.t(context, 'Izin mikrofon diperlukan untuk merekam.'));
        }
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path,
      );
      _ampSub?.cancel();
      _ampSamples = [];
      try {
        _ampSub = _recorder
            .onAmplitudeChanged(const Duration(milliseconds: 120))
            .listen((amp) {
          final db = amp.current.isFinite ? amp.current : -55.0;
          _ampSamples.add(((db + 55) / 55).clamp(0.0, 1.0));
        }, onError: (_) {});
      } catch (_) {}
      _recordTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordPath = path;
        _recordElapsed = Duration.zero;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordElapsed += const Duration(seconds: 1));
        // Cap voice notes at 5 minutes so recordings stay small.
        if (_recordElapsed >= const Duration(minutes: 5)) {
          _finishVoiceRecording();
        }
      });
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, UiText.t(context, 'Gagal memulai rekaman.'));
      }
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _ampSub?.cancel();
    _ampSamples = [];
    _recordTimer?.cancel();
    try {
      await _recorder.stop();
    } catch (_) {}
    final path = _recordPath;
    if (path != null) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _recording = false;
        _recordPath = null;
        _recordElapsed = Duration.zero;
      });
    }
  }

  Future<void> _finishVoiceRecording() async {
    if (!_recording) return;
    _ampSub?.cancel();
    final waveform = encodeVoiceWaveform(_ampSamples, bars: 28);
    _ampSamples = [];
    _recordTimer?.cancel();
    String? path;
    try {
      path = await _recorder.stop() ?? _recordPath;
    } catch (_) {
      path = _recordPath;
    }
    final elapsed = _recordElapsed;
    if (mounted) {
      setState(() {
        _recording = false;
        _recordPath = null;
        _recordElapsed = Duration.zero;
      });
    }
    if (path == null || elapsed.inMilliseconds < 600) {
      if (path != null) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
      return;
    }
    final seconds = elapsed.inSeconds;
    await _sendVoiceNote(path, seconds, waveform);
  }

  Future<void> _sendVoiceNote(String path, int seconds, String waveform) async {
    if (_sending) return;
    final api = context.read<AuthStore>().api;
    final pending = _pendingMessage(type: 'audio', body: waveform);
    final localId = pending['message_id'] as int;
    _addPending(pending);
    setState(() => _sending = true);
    try {
      final media = await api.uploadFile(
        'media',
        filePath: path,
        purpose: 'chat',
      );
      final payload = media['media'];
      if (payload is! Map || payload['media_id'] is! int) {
        throw Exception(UiText.t(context, 'Upload lampiran gagal.'));
      }
      final data = await api.post(
        'conversations/$_conversationId/messages',
        {
          'type': 'audio',
          'media_id': payload['media_id'],
          'body': waveform,
          if (_replyTo?['message_id'] is int)
            'reply_to_message_id': _replyTo!['message_id'],
        },
        _sendAccountId?.toString(),
      );
      _removePending(localId);
      if (mounted) setState(() => _replyTo = null);
      if (data['message'] is Map) {
        final message = Map<String, dynamic>.from(data['message'] as Map);
        _upsert(message, playSound: false);
        await _markRead(message);
      }
      _scrollToBottom(force: true);
    } catch (error) {
      _markPendingFailed(localId);
      if (mounted) showErrorSnack(context, error);
    } finally {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (mounted) setState(() => _sending = false);
    }
  }

  String _formatVoiceDuration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty || _sending) return;
    _typingStop?.cancel();
    _sendTyping(false);
    final pending = _pendingMessage(type: 'text', body: text);
    final localId = pending['message_id'] as int;
    _addPending(pending);
    _message.clear();
    ChatDrafts.clear(_conversationId);
    setState(() => _sending = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/messages',
            {
              'type': 'text',
              'body': text,
              if (_replyTo?['message_id'] is int)
                'reply_to_message_id': _replyTo!['message_id'],
            },
            _sendAccountId?.toString(),
          );
      _removePending(localId);
      if (mounted) setState(() => _replyTo = null);
      if (data['message'] is Map) {
        final message = Map<String, dynamic>.from(data['message'] as Map);
        _upsert(message, playSound: false);
        await _markRead(message);
      }
    } catch (error) {
      _markPendingFailed(localId);
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _menuTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
    bool flipIcon = false,
  }) {
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 2,
      horizontalTitleGap: 12,
      leading: flipIcon
          ? Transform.flip(
              flipX: true,
              child: Icon(icon, size: 20, color: color),
            )
          : Icon(icon, size: 20, color: color),
      title: Text(
        label,
        style: TextStyle(fontSize: 13.5, color: color),
      ),
      onTap: onTap,
    );
  }

  void _syncDisappearTimer() {
    _disappearTimer?.cancel();
    if (_disappearSeconds <= 0) return;
    _disappearTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  String _disappearLabel(int seconds) {
    switch (seconds) {
      case 3600:
        return UiText.t(context, '1 jam');
      case 86400:
        return UiText.t(context, '24 jam');
      case 604800:
        return UiText.t(context, '7 hari');
      default:
        return UiText.t(context, 'Mati');
    }
  }

  Future<void> _chooseDisappear() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  UiText.t(sheetContext, 'Pesan sementara'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            for (final option in const [0, 3600, 86400, 604800])
              ListTile(
                dense: true,
                leading: Icon(
                  _disappearSeconds == option
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: _disappearSeconds == option
                      ? Theme.of(sheetContext).colorScheme.primary
                      : null,
                ),
                title: Text(_disappearLabel(option)),
                onTap: () => Navigator.of(sheetContext).pop(option),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/disappear',
            {'seconds': selected},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      final seconds =
          int.tryParse('${data['disappear_seconds'] ?? selected}') ?? selected;
      setState(() => _disappearSeconds = seconds);
      _syncDisappearTimer();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _disappearStrip(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              UiText.t(context, 'Pesan sementara aktif: {0}',
                  [_disappearLabel(_disappearSeconds)]),
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _isPinnedMessage(int id) =>
      _pinnedMessages.any((item) => item['message_id'] == id);

  void _applyPinnedResponse(Map<String, dynamic> data) {
    final list = data['pinned_messages'];
    if (list is List) {
      _pinnedMessages = list
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } else {
      final pinned = data['pinned_message'];
      _pinnedMessages =
          pinned is Map ? [Map<String, dynamic>.from(pinned)] : [];
    }
  }

  Future<void> _togglePinMessage(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id is! int) return;
    final isPinned = _isPinnedMessage(id);
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/pin-message',
            {'message_id': id, 'pinned': !isPinned},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      setState(() => _applyPinnedResponse(data));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _unpinMessage(int id) async {
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/pin-message',
            {'message_id': id, 'pinned': false},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      setState(() => _applyPinnedResponse(data));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _unpinAllMessages() async {
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/pin-message',
            {'message_id': null},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      setState(() => _applyPinnedResponse(data));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _showPinnedList() async {
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => SafeArea(
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) => SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.5,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${UiText.t(sheetContext, 'Pesan disematkan')} '
                          '(${_pinnedMessages.length})',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await _unpinAllMessages();
                        },
                        child: Text(UiText.t(sheetContext, 'Lepas sematan')),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _pinnedMessages.isEmpty
                      ? const SizedBox.shrink()
                      : ListView.separated(
                          itemCount: _pinnedMessages.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = _pinnedMessages[index];
                            final sender = '${item['sender_name'] ?? ''}';
                            final preview = messagePreview(item);
                            return ListTile(
                              dense: true,
                              leading:
                                  Icon(Icons.push_pin, color: scheme.primary),
                              title: Text(
                                sender.isNotEmpty
                                    ? '$sender: $preview'
                                    : preview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                              trailing: IconButton(
                                tooltip: UiText.t(sheetContext, 'Lepas sematan'),
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () async {
                                  final id = item['message_id'];
                                  if (id is! int) return;
                                  await _unpinMessage(id);
                                  if (sheetContext.mounted) {
                                    setSheetState(() {});
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pinnedBanner(BuildContext context) {
    if (_pinnedMessages.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final m = _pinnedMessages.first;
    final sender = '${m['sender_name'] ?? ''}';
    final preview = messagePreview(m);
    final count = _pinnedMessages.length;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: InkWell(
        onTap: _showPinnedList,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              Icon(Icons.push_pin, size: 16, color: scheme.primary),
              const SizedBox(width: 8),
              Container(width: 2, height: 28, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count > 1
                          ? '${UiText.t(context, 'Pesan disematkan')} ($count)'
                          : UiText.t(context, 'Pesan disematkan'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    Text(
                      sender.isNotEmpty ? '$sender: $preview' : preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: UiText.t(context, 'Lepas sematan'),
                visualDensity: VisualDensity.compact,
                onPressed: _unpinAllMessages,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMessageMenu(Map<String, dynamic> message) async {
    final mine =
        message['sender_user_id'] == context.read<AuthStore>().user?['user_id'];
    final canCopy = '${message['type']}' == 'text' &&
        '${message['body'] ?? ''}'.isNotEmpty &&
        message['deleted_at'] == null;
    final reactions = const ['❤️', '👍', '😂', '😮', '😢', '🙏'];
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final emoji in reactions)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () =>
                          Navigator.of(sheetContext).pop('react:$emoji'),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
            ),
            if (message['deleted_at'] == null)
              _menuTile(
                sheetContext,
                icon: Icons.reply,
                label: UiText.t(sheetContext, 'Balas'),
                onTap: () => Navigator.of(sheetContext).pop('reply'),
              ),
            if (message['deleted_at'] == null)
              _menuTile(
                sheetContext,
                icon: Icons.reply,
                flipIcon: true,
                label: UiText.t(sheetContext, 'Teruskan'),
                onTap: () => Navigator.of(sheetContext).pop('forward'),
              ),
            if (message['deleted_at'] == null &&
                message['message_id'] is int &&
                (message['message_id'] as int) > 0)
              _menuTile(
                sheetContext,
                icon: _isPinnedMessage(message['message_id'] as int)
                    ? Icons.push_pin
                    : Icons.push_pin_outlined,
                label: UiText.t(
                  sheetContext,
                  _isPinnedMessage(message['message_id'] as int)
                      ? 'Lepas sematan'
                      : 'Sematkan pesan',
                ),
                onTap: () => Navigator.of(sheetContext).pop('pin'),
              ),
            if (canCopy)
              _menuTile(
                sheetContext,
                icon: Icons.copy_outlined,
                label: UiText.t(sheetContext, 'Salin pesan'),
                onTap: () => Navigator.of(sheetContext).pop('copy'),
              ),
            if (mine)
              _menuTile(
                sheetContext,
                icon: Icons.delete_outline,
                label: UiText.t(sheetContext, 'Hapus pesan'),
                color: Theme.of(sheetContext).colorScheme.error,
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action.startsWith('react:')) {
      await _reactMessage(message, action.substring(6));
      return;
    }
    if (action == 'reply') {
      setState(() => _replyTo = message);
      _inputFocus.requestFocus();
      return;
    }
    if (action == 'forward') {
      await _forwardMessage(message);
      return;
    }
    if (action == 'pin') {
      await _togglePinMessage(message);
      return;
    }
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: '${message['body'] ?? ''}'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Pesan disalin.'))),
        );
      }
      return;
    }
    if (action != 'delete') return;
    final scope = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                UiText.t(sheetContext, 'Hapus pesan ini?'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _menuTile(
              sheetContext,
              icon: Icons.person_outline,
              label: UiText.t(sheetContext, 'Hapus untuk saya'),
              onTap: () => Navigator.of(sheetContext).pop('me'),
            ),
            _menuTile(
              sheetContext,
              icon: Icons.delete_outline,
              label: UiText.t(sheetContext, 'Hapus untuk semua'),
              color: Theme.of(sheetContext).colorScheme.error,
              onTap: () => Navigator.of(sheetContext).pop('all'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (scope == null || !mounted) return;
    await _deleteMessage(message, forEveryone: scope == 'all');
  }

  Future<void> _forwardMessage(Map<String, dynamic> message) async {
    final target = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const ForwardSheet(),
    );
    if (target == null || !mounted) return;
    final targetId = target['conversation_id'];
    if (targetId is! int) return;
    final type = '${message['type'] ?? 'text'}';
    Map<String, dynamic> payload;
    if (type == 'text') {
      payload = {'type': 'text', 'body': message['body']};
    } else if (type == 'location' && message['location'] is Map) {
      final location = Map<String, dynamic>.from(message['location'] as Map);
      payload = {
        'type': 'location',
        'lat': location['lat'],
        'lng': location['lng'],
        'label': location['label'],
      };
    } else if (message['media_id'] is int) {
      final mediaId = await _reuploadMedia(message['media_id'] as int);
      if (mediaId == null) {
        if (mounted) {
          showErrorSnack(context, UiText.t(context, 'Media gagal diteruskan.'));
        }
        return;
      }
      payload = {
        'type': type,
        'media_id': mediaId,
        'body': message['body'],
      };
    } else {
      return;
    }
    try {
      await context
          .read<AuthStore>()
          .api
          .post('conversations/$targetId/messages', payload);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Pesan diteruskan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  /// Received media belongs to the original sender, so forwarding downloads
  /// it and uploads a private copy before sending it to the new chat.
  Future<int?> _reuploadMedia(int mediaId) async {
    final api = context.read<AuthStore>().api;
    final token = api.accessToken;
    final response = await http.get(
      Uri.parse(AppConfig.absoluteUrl('/api/v1/media/$mediaId')),
      headers: token == null || token.isEmpty
          ? null
          : {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode >= 400 || response.bodyBytes.isEmpty) return null;
    final contentType = response.headers['content-type'] ?? '';
    final extension = contentType.contains('png')
        ? 'png'
        : contentType.contains('jpeg') || contentType.contains('jpg')
            ? 'jpg'
            : contentType.contains('gif')
                ? 'gif'
                : contentType.contains('pdf')
                    ? 'pdf'
                    : 'bin';
    final dir = Directory.systemTemp.createTempSync('sekitar_forward');
    try {
      final file = File('${dir.path}/forward.$extension')
        ..writeAsBytesSync(response.bodyBytes);
      final media = await api.uploadFile(
        'media',
        filePath: file.path,
        purpose: 'chat',
      );
      final payload = media['media'];
      return payload is Map && payload['media_id'] is int
          ? payload['media_id'] as int
          : null;
    } catch (_) {
      return null;
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _reactMessage(
    Map<String, dynamic> message,
    String emoji,
  ) async {
    final id = message['message_id'];
    if (id is! int || id <= 0) return;
    final current = message['my_reaction'];
    final next = current == emoji ? '' : emoji;
    try {
      final data = await context.read<AuthStore>().api.post(
        'messages/$id/reaction',
        {'reaction': next},
      );
      if (!mounted) return;
      setState(() {
        message['reactions'] = data['reactions'] is Map
            ? Map<String, dynamic>.from(data['reactions'] as Map)
            : <String, dynamic>{};
        message['my_reaction'] = data['my_reaction'];
      });
      ChatCache.upsert(_conversationId, message);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _evictMedia(int mediaId) async {
    final userId = context.read<AuthStore>().user?['user_id'] as int? ?? 0;
    await AppNetworkImage.evict(
      AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
      userId: userId,
    );
  }

  Future<void> _evictAllChatMedia() async {
    final ids = <int>{};
    for (final item in _messages) {
      final mediaId = item['media_id'];
      if (mediaId is int) ids.add(mediaId);
    }
    for (final id in ids) {
      await _evictMedia(id);
    }
  }

  Future<void> _deleteMessage(
    Map<String, dynamic> message, {
    required bool forEveryone,
  }) async {
    final id = message['message_id'];
    final mediaId = message['media_id'];
    if (id is! int || id <= 0) return;
    try {
      await context.read<AuthStore>().api.delete(
        'messages/$id',
        query: {'for_everyone': forEveryone ? '1' : '0'},
      );
      if (!mounted) return;
      if (mediaId is int) unawaited(_evictMedia(mediaId));
      if (forEveryone) {
        final deletedAt = DateTime.now().toUtc().toIso8601String();
        setState(() {
          final index =
              _messages.indexWhere((item) => item['message_id'] == id);
          if (index >= 0) {
            _messages[index]['deleted_at'] = deletedAt;
            _messages[index]['body'] = null;
            _messages[index]['media_id'] = null;
          }
        });
        ChatCache.markDeleted(_conversationId, {
          'message_id': id,
          'deleted_at': deletedAt,
        });
      } else {
        setState(() {
          _messages.removeWhere((item) => item['message_id'] == id);
        });
        ChatCache.removeMessage(_conversationId, id);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _loadLiveLocations() async {
    if (!mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$_conversationId/live-location',
          );
      if (!mounted) return;
      final items = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const <Map>[];
      final myId = context.read<AuthStore>().user?['user_id'];
      Map? mine;
      Map? firstOther;
      var others = 0;
      for (final item in items) {
        if (item['user_id'] == myId) {
          mine = item;
        } else {
          firstOther ??= item;
          others++;
        }
      }
      setState(() {
        _liveMineExpiresAt = mine?['expires_at']?.toString();
        _liveOthers = others;
        _liveOtherLat = (firstOther?['lat'] as num?)?.toDouble();
        _liveOtherLng = (firstOther?['lng'] as num?)?.toDouble();
        _liveOtherName = firstOther == null
            ? null
            : '${firstOther['display_name'] ?? ''}';
      });
    } catch (_) {
      // Live location state is best effort.
    }
  }

  Future<void> _openRealtimeSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(AppLocalizations.of(context).settingsTitle),
          ),
          body: const SettingsScreen(highlightRealtimeLocation: true),
        ),
      ),
    );
    if (mounted) _loadLiveLocations();
  }

  Future<void> _showRealtimeRequired() async {
    final l10n = AppLocalizations.of(context);
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.liveLocation),
        content: Text(l10n.liveNeedsRealtime),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.openSettings),
          ),
        ],
      ),
    );
    if (go == true) await _openRealtimeSettings();
  }

  Future<void> _showLocationSheet() async {
    final l10n = AppLocalizations.of(context);
    final auth = context.read<AuthStore>();
    final realtimeOn = auth.backgroundLocation && auth.locationConsent;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.location,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.my_location),
              title: Text(l10n.currentLocation),
              subtitle: Text(l10n.sendCurrentLocationBody),
              onTap: () => Navigator.of(sheetContext).pop('current'),
            ),
            const Divider(height: 1),
              ListTile(
                enabled: realtimeOn,
                leading: const Icon(Icons.share_location),
                title: Text(l10n.shareLiveOneHour),
                subtitle: Text(l10n.liveLocation),
                onTap: realtimeOn
                    ? () => Navigator.of(sheetContext).pop('live1')
                    : null,
              ),
              ListTile(
                enabled: realtimeOn,
                leading: const Icon(Icons.share_location),
                title: Text(l10n.shareLiveEightHours),
                subtitle: Text(l10n.liveLocation),
                onTap: realtimeOn
                    ? () => Navigator.of(sheetContext).pop('live8')
                    : null,
              ),
              if (!realtimeOn)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
                  decoration: BoxDecoration(
                    color: warningTone(sheetContext).bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: warningTone(sheetContext).border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.liveNeedsRealtime,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: warningTone(sheetContext).title,
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: () =>
                              Navigator.of(sheetContext).pop('settings'),
                          child: Text(l10n.openSettings),
                          style: TextButton.styleFrom(
                            foregroundColor: warningTone(sheetContext).icon,
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'current') {
      await _sendCurrentLocation();
    } else if (choice == 'live1') {
      await _shareLiveLocation(3600);
    } else if (choice == 'live8') {
      await _shareLiveLocation(28800);
    } else if (choice == 'settings') {
      await _openRealtimeSettings();
    }
  }

  Future<void> _sendCurrentLocation() async {
    if (_sending) return;
    final l10n = AppLocalizations.of(context);
    final auth = context.read<AuthStore>();
    setState(() => _sending = true);
    try {
      final position = await LocationService.current();
      if (position == null) {
        throw Exception(UiText.t(context, 'Lokasi GPS tidak tersedia.'));
      }
      final data = await auth.api.post(
        'conversations/$_conversationId/messages',
        {
          'type': 'location',
          'lat': position.latitude,
          'lng': position.longitude,
          'label': l10n.currentLocation,
        },
        _sendAccountId?.toString(),
      );
      if (data['message'] is Map) {
        final message = Map<String, dynamic>.from(data['message'] as Map);
        _upsert(message, playSound: false);
        await _markRead(message);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.locationShared)),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _shareLiveLocation(int seconds) async {
    final auth = context.read<AuthStore>();
    if (!auth.backgroundLocation || !auth.locationConsent) {
      await _showRealtimeRequired();
      return;
    }
    if (_liveBusy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _liveBusy = true);
    try {
      await auth.api.put('me/consents/location', {
        'granted': true,
        'policy_version': '1.0',
      });
      final position = await LocationService.current();
      if (position == null) {
        throw Exception(UiText.t(context, 'Lokasi GPS tidak tersedia.'));
      }
      final data = await auth.api.put(
        'conversations/$_conversationId/live-location',
        {
          'lat': position.latitude,
          'lng': position.longitude,
          'expires_in': seconds,
        },
      );
      final live = data['live_location'] is Map
          ? Map<String, dynamic>.from(data['live_location'] as Map)
          : null;
      if (mounted) {
        setState(() {
          _liveMineExpiresAt = live?['expires_at']?.toString();
          _liveBusy = false;
        });
      }
      await _loadLiveLocations();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.locationShared)),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _liveBusy = false);
    }
  }

  Future<void> _stopLiveLocation() async {
    if (_liveBusy) return;
    setState(() => _liveBusy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'conversations/$_conversationId/live-location',
          );
      if (mounted) setState(() => _liveMineExpiresAt = null);
      await _loadLiveLocations();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _liveBusy = false);
    }
  }

  Future<void> _openLiveMap() async {
    final peer = widget.conversation['peer'];
    final isGroup = widget.conversation['type'] == 'group';
    final title = isGroup
        ? (_groupTitle ?? UiText.t(context, 'Peta grup'))
        : (peer is Map
            ? '${peer['display_name'] ?? UiText.t(context, 'Peta')}'
            : UiText.t(context, 'Peta'));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupMapScreen(
          conversationId: _conversationId,
          title: title,
        ),
      ),
    );
    if (mounted) _loadLiveLocations();
  }

  void _showLocationPreview(Map location, bool mine) {
    final lat = (location['lat'] as num?)?.toDouble();
    final lng = (location['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final point = LatLng(lat, lng);
    final label = '${location['label'] ?? '$lat, $lng'}';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(sheetContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 260,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: point,
                      initialZoom: 16,
                    ),
                    children: [
                      const ThemeMapTileLayer(),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: point,
                            width: 46,
                            height: 46,
                            alignment: Alignment.topCenter,
                            child: const Icon(
                              Icons.location_on,
                              size: 46,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$lat, $lng',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(sheetContext)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                  if (!mine) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _directionsToLocation(label, lat, lng);
                        },
                        icon: const Icon(Icons.directions),
                        label: Text(AppLocalizations.of(context).directions),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  void _directionsFromLocation(Map location) {
    final lat = (location['lat'] as num?)?.toDouble();
    final lng = (location['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final label = '${location['label'] ?? AppLocalizations.of(context).location}';
    _directionsToLocation(label, lat, lng);
  }

  Future<void> _directionsToLocation(
    String name,
    double lat,
    double lng,
  ) async {
    final target = DirectionTarget(name: name, lat: lat, lng: lng);
    final previous = DirectionService.instance.active;
    if (previous != null &&
        (previous.name != target.name ||
            previous.lat != target.lat ||
            previous.lng != target.lng)) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Future<void> _pickAttachment() async {
    final draggable = DraggableScrollableController();
    final sheetSize = ValueNotifier<double>(0.42);
    void onSheetResize() {
      if (!draggable.isAttached) return;
      sheetSize.value = draggable.size;
    }

    draggable.addListener(onSheetResize);
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        controller: draggable,
        initialChildSize: 0.42,
        minChildSize: 0.3,
        maxChildSize: 0.94,
        builder: (context, controller) => AttachmentSheet(
          scrollController: controller,
          sheetSize: sheetSize,
          sheetController: draggable,
        ),
      ),
    );
    draggable.removeListener(onSheetResize);
    sheetSize.dispose();
    draggable.dispose();
    if (!mounted || result == null) return;
    final action = '${result['action']}';
    if (action == 'photo') {
      final asset = result['asset'];
      if (asset is AssetEntity) {
        final file = await asset.file;
        if (file == null || !mounted) return;
        await _sendAttachment(
          path: file.path,
          name: asset.title ?? file.uri.pathSegments.last,
          type: 'image',
        );
      } else {
        await _sendPhoto();
      }
    } else if (action == 'photos') {
      final assets = result['assets'];
      if (assets is List) {
        for (final asset in assets.whereType<AssetEntity>()) {
          final file = await asset.file;
          if (file == null || !mounted) continue;
          await _sendAttachment(
            path: file.path,
            name: asset.title ?? file.uri.pathSegments.last,
            type: 'image',
          );
        }
      }
    } else if (action == 'camera') {
      await _sendCameraPhoto();
    } else if (action == 'file') {
      await _sendFile();
    } else if (action == 'location') {
      await _showLocationSheet();
    } else if (action == 'contact') {
      await _sendContactCard();
    } else if (action == 'poll') {
      await _createPoll();
    }
  }

  Future<void> _sendCameraPhoto() async {
    if (_sending) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked == null || !mounted) return;
    await _sendAttachment(
      path: picked.path,
      name: picked.name,
      type: 'image',
    );
  }

  Future<void> _sendContactCard() async {
    List<Map<String, dynamic>> contacts = const [];
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (data is Map && data['data'] is List) {
        contacts = (data['data'] as List)
            .whereType<Map>()
            .map((item) => item['account'] is Map
                ? Map<String, dynamic>.from(item['account'] as Map)
                : Map<String, dynamic>.from(item))
            .toList();
      }
    } catch (_) {}
    if (!mounted) return;
    if (contacts.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Belum ada kontak'));
      return;
    }
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final account in contacts)
              ListTile(
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text('${account['display_name'] ?? ''}'),
                subtitle: Text('@${account['handle'] ?? ''}'),
                onTap: () => Navigator.of(sheetContext).pop(account),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    _message.text =
        '👤 ${selected['display_name'] ?? ''}\n@${selected['handle'] ?? ''}';
    await _send();
  }

  Future<void> _createPoll() async {
    final data = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const CreatePollScreen()),
    );
    if (data == null || !mounted) return;
    try {
      final response = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/messages',
            {
              'type': 'poll',
              'question': data['question'],
              'options': data['options'],
              'multiple': data['multiple'] == true,
            },
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      if (response['message'] is Map) {
        _upsert(Map<String, dynamic>.from(response['message'] as Map),
            playSound: false);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _votePoll(Map<String, dynamic> message, int optionIndex) async {
    final poll = message['poll'];
    final messageId = message['message_id'];
    if (poll is! Map || messageId is! int) return;
    final multiple = poll['multiple'] == true;
    final current =
        (poll['my_votes'] as List? ?? const []).whereType<int>().toList();
    final next = <int>[];
    if (multiple) {
      next.addAll(current);
      if (next.contains(optionIndex)) {
        next.remove(optionIndex);
      } else {
        next.add(optionIndex);
      }
    } else {
      next.add(optionIndex);
    }
    try {
      final response = await context.read<AuthStore>().api.post(
            'messages/$messageId/vote',
            {'options': next},
          );
      if (!mounted) return;
      final updated = response['poll'];
      if (updated is Map) {
        setState(() {
          message['poll'] = Map<String, dynamic>.from(updated);
        });
      }
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
      // The poll may have been deleted elsewhere; refresh so the stale card
      // disappears instead of failing every tap.
      await _load();
    }
  }

  Future<void> _sendPhoto() async {
    if (_sending) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked == null || !mounted) return;
    await _sendAttachment(
      path: picked.path,
      name: picked.name,
      type: 'image',
    );
  }

  Future<void> _sendFile() async {
    if (_sending) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'txt',
        'zip',
      ],
    );
    final file = result?.files.single;
    if (file == null || file.path == null || !mounted) return;
    await _sendAttachment(
      path: file.path!,
      name: file.name,
      type: 'file',
    );
  }

  Future<void> _sendAttachment({
    required String path,
    required String name,
    required String type,
  }) async {
    if (_sending) return;
    _typingStop?.cancel();
    _sendTyping(false);
    final api = context.read<AuthStore>().api;
    final uploadFailed = UiText.t(context, 'Upload lampiran gagal.');
    final pending = _pendingMessage(type: type, body: name);
    final localId = pending['message_id'] as int;
    _addPending(pending);
    setState(() => _sending = true);
    try {
      final media = await api.uploadFile(
        'media',
        filePath: path,
        purpose: 'chat',
      );
      final payload = media['media'];
      if (payload is! Map || payload['media_id'] is! int) {
        throw Exception(uploadFailed);
      }
      final data = await api.post(
        'conversations/$_conversationId/messages',
        {
          'type': type,
          'media_id': payload['media_id'],
          'body': name,
        },
        _sendAccountId?.toString(),
      );
      _removePending(localId);
      if (data['message'] is Map) {
        final message = Map<String, dynamic>.from(data['message'] as Map);
        _upsert(message, playSound: false);
        await _markRead(message);
      }
      _scrollToBottom(force: true);
    } catch (error) {
      _markPendingFailed(localId);
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool get _nearBottom {
    if (!_scroll.hasClients) return true;
    final position = _scroll.position;
    return position.maxScrollExtent - position.pixels < 140;
  }

  /// [force] scrolls even when the user is reading older messages (used for
  /// our own new message and the keyboard). The first positioning uses a
  /// jump, not an animation, so opening a chat no longer slides downwards.
  void _scrollToBottom({bool force = false, bool animate = true}) {
    _scrollAttempt(force: force, animate: animate, attempt: 0);
  }

  void _scrollAttempt({
    required bool force,
    required bool animate,
    required int attempt,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (!_initialScrollDone) {
        _scroll.jumpTo(target);
        // Images and lazily built slivers can grow after the first frame;
        // jump again a couple of times so the chat really starts at the
        // newest message. Stop as soon as the user scrolls.
        if (attempt < 10 && !_userInteracted) {
          Future.delayed(const Duration(milliseconds: 120), () {
            if (!mounted || _userInteracted) return;
            _scrollAttempt(force: true, animate: false, attempt: attempt + 1);
          });
        } else {
          _initialScrollDone = true;
        }
        return;
      }
      if (!force && !_nearBottom) return;
      if (force) _autoStickBottom = true;
      if (animate) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  void _onScroll() {
    _updateStickyDay();
    if (_scroll.hasClients) _autoStickBottom = _nearBottom;
    if (!_initialScrollDone) return;
    if (!_hasMore || _loadingOlder) return;
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > 220) return;
    _loadOlder();
  }

  /// Loads the previous page of messages when the user scrolls to the top,
  /// keeping the current position steady.
  void _updateStickyDay() {
    final scrollBox =
        _scrollViewKey.currentContext?.findRenderObject() as RenderBox?;
    if (scrollBox == null) return;
    final top = scrollBox.localToGlobal(Offset.zero).dy;
    String? label;
    for (final entry in _dateKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      if (box.localToGlobal(Offset.zero).dy <= top - 8) {
        label = entry.key;
      }
    }
    if (label != _stickyDayLabel && mounted) {
      setState(() => _stickyDayLabel = label);
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || _messages.isEmpty) return;
    final firstId = _messages.first['message_id'] as int?;
    if (firstId == null || firstId <= 0) return;
    setState(() => _loadingOlder = true);
    final beforeExtent =
        _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
    try {
      final data = await context.read<AuthStore>().api.get(
        'conversations/$_conversationId/messages',
        query: {'before_id': '$firstId', 'limit': '50'},
      );
      if (!mounted) return;
      final items = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final existing = _messages.map((item) => item['message_id']).toSet();
      final older = items
          .where((item) => !existing.contains(item['message_id']))
          .toList();
      setState(() {
        _messages.insertAll(0, older);
        _hasMore = items.length >= 50;
      });
      if (older.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scroll.hasClients) return;
          final afterExtent = _scroll.position.maxScrollExtent;
          final delta = afterExtent - beforeExtent;
          if (delta > 0) {
            _scroll.jumpTo(_scroll.position.pixels + delta);
          }
        });
      }
    } catch (_) {
      // Retry on the next scroll gesture.
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _loadContactState() async {
    final peer = widget.conversation['peer'];
    if (peer is! Map) return;
    final accountId = peer['account_id'];
    if (accountId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      final contacts = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const <Map>[];
      final isContact = contacts.any((item) => item['account_id'] == accountId);
      if (!mounted) return;
      setState(() {
        _peerAccountId = accountId;
        _peerIsContact = isContact;
      });
    } catch (_) {
      // Contact state is best-effort.
    }
  }

  Future<void> _addPeerContact() async {
    final accountId = _peerAccountId;
    if (accountId == null || _contactBusy) return;
    setState(() => _contactBusy = true);
    try {
      await context.read<AuthStore>().api.post('contacts', {
        'account_id': accountId,
      });
      if (!mounted) return;
      setState(() => _peerIsContact = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Kontak ditambahkan.'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _contactBusy = false);
    }
  }

  Future<void> _togglePin() async {
    try {
      final data = await context.read<AuthStore>().api.post(
        'conversations/$_conversationId/pin',
        {'pinned': !_pinned},
      );
      if (!mounted) return;
      setState(() => _pinned = data['pinned'] == true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _toggleMute() async {
    try {
      final data = await context.read<AuthStore>().api.post(
        'conversations/$_conversationId/mute',
        {'muted': !_muted},
      );
      if (!mounted) return;
      setState(() => _muted = data['muted'] == true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _clearAllMessages() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Bersihkan semua pesan?')),
        content: Text(
          UiText.t(
            dialogContext,
            'Pesan akan disembunyikan dari tampilan Anda saja. '
            'Anggota lain tidak terpengaruh.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Bersihkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .post('conversations/$_conversationId/clear');
      await _evictAllChatMedia();
      ChatCache.clear(_conversationId);
      if (!mounted) return;
      setState(() {
        _messages.clear();
        _pinnedMessages = [];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteOrLeave() async {
    final isGroup = widget.conversation['type'] == 'group';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(
          UiText.t(
            dialogContext,
            isGroup ? 'Keluar dari grup?' : 'Hapus percakapan?',
          ),
        ),
        content: Text(
          UiText.t(
            dialogContext,
            isGroup
                ? 'Anda akan keluar dari grup ini.'
                : 'Percakapan akan dihapus dari daftar Anda. Pesan baru dari kontak akan memunculkannya lagi.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              UiText.t(dialogContext, isGroup ? 'Keluar' : 'Hapus'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('conversations/$_conversationId');
      await _evictAllChatMedia();
      ChatCache.clear(_conversationId);
      if (mounted) _closeRoom();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 10),
          Flexible(child: Text(label)),
        ],
      ),
    );
  }

  Future<void> _showChatSearch() async {
    if (!mounted) return;
    setState(() {
      _chatSearchActive = true;
      _chatSearchQuery = '';
      _chatSearch.clear();
    });
  }

  void _closeChatSearch() {
    setState(() {
      _chatSearchActive = false;
      _chatSearchQuery = '';
      _chatSearch.clear();
    });
    _scrollToBottom(force: true);
  }

  List<Map<String, dynamic>> get _visibleMessages {
    Iterable<Map<String, dynamic>> source = _messages;
    if (_disappearSeconds > 0) {
      final cutoff =
          DateTime.now().subtract(Duration(seconds: _disappearSeconds));
      source = source.where((message) {
        final created =
            DateTime.tryParse('${message['created_at']}')?.toLocal();
        return created == null || !created.isBefore(cutoff);
      });
    }
    final q = _chatSearchQuery.trim().toLowerCase();
    if (!_chatSearchActive || q.isEmpty) return source.toList();
    return source.where((message) {
      if (message['deleted_at'] != null) return false;
      return '${message['body'] ?? ''}'.toLowerCase().contains(q);
    }).toList();
  }

  Widget _chatSearchBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasResults = _visibleMessages.isNotEmpty;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _chatSearch,
              autofocus: true,
              onChanged: (value) => setState(() => _chatSearchQuery = value),
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                isDense: true,
                hintText: UiText.t(context, 'Cari dalam percakapan…'),
                prefixIcon: const Icon(Icons.search, size: 18),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 36, minHeight: 36),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ),
          if (_chatSearchQuery.trim().isNotEmpty && !hasResults)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Text(
                UiText.t(context, 'Tidak ada pesan yang cocok.'),
                style: TextStyle(
                    fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
            ),
          IconButton(
            tooltip: UiText.t(context, 'Tutup'),
            onPressed: _closeChatSearch,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }

  Future<void> _showChatMediaGallery() async {
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null || token.isEmpty
        ? null
        : {'Authorization': 'Bearer $token'};
    bool alive(Map<String, dynamic> m) => m['deleted_at'] == null;
    final images = _messages
        .where((m) => alive(m) && m['type'] == 'image' && m['media_id'] is int)
        .toList()
        .reversed
        .toList();
    final files = _messages
        .where((m) => alive(m) && m['type'] == 'file' && m['media_id'] is int)
        .toList()
        .reversed
        .toList();
    final audios = _messages
        .where((m) => alive(m) && m['type'] == 'audio' && m['media_id'] is int)
        .toList()
        .reversed
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          var tab = _galleryTab;
          final scheme = Theme.of(sheetContext).colorScheme;
          Widget empty() => Center(
                child: Text(UiText.t(sheetContext, 'Belum ada media.')),
              );
          Widget content() {
            switch (tab) {
              case 'file':
                if (files.isEmpty) return empty();
                return ListView.separated(
                  itemCount: files.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = files[index];
                    final mediaId = file['media_id'] as int;
                    final name = '${file['body'] ?? ''}'.trim();
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.insert_drive_file_outlined),
                      title: Text(
                        name.isEmpty ? UiText.t(context, 'File') : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(timeAgoShort(file['created_at']),
                          style: const TextStyle(fontSize: 11.5)),
                      onTap: () => openChatMedia(
                        context,
                        mediaId,
                        token,
                        filename: name.isEmpty ? null : name,
                      ),
                    );
                  },
                );
              case 'audio':
                if (audios.isEmpty) return empty();
                return ListView.separated(
                  itemCount: audios.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final audio = audios[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          Icon(Icons.graphic_eq, color: scheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  timeAgoShort(audio['created_at']),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                _VoiceNoteBubble(
                                  mediaId: audio['media_id'] as int,
                                  token: token,
                                  color: scheme.primary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              default:
                if (images.isEmpty) return empty();
                return GridView.builder(
                  padding: const EdgeInsets.all(4),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: images.length,
                  itemBuilder: (context, index) {
                    final mediaId = images[index]['media_id'] as int;
                    final url = AppConfig.absoluteUrl('/api/v1/media/$mediaId');
                    return GestureDetector(
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        showPhotoViewer(context, url: url, headers: headers);
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: AppNetworkImage(
                          url: url,
                          headers: headers,
                          fit: BoxFit.cover,
                          lowQuality: true,
                          thumbnailWidth: 200,
                          persist: true,
                        ),
                      ),
                    );
                  },
                );
            }
          }

          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.7,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            UiText.t(sheetContext, 'Galeri media'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${images.length + files.length + audios.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        for (final entry in [
                          ('photo', 'Foto', images.length),
                          ('file', 'File', files.length),
                          ('audio', 'Audio', audios.length),
                        ])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              selected: tab == entry.$1,
                              onSelected: (_) {
                                _galleryTab = entry.$1;
                                setSheetState(() {});
                              },
                              label: Text(
                                '${UiText.t(sheetContext, entry.$2)} '
                                '${entry.$3}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Divider(height: 1),
                  Expanded(child: content()),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _chatMenuAction(String action) async {
    switch (action) {
      case 'pin':
        await _togglePin();
      case 'mute':
        await _toggleMute();
      case 'map':
        await _openGroupMap();
      case 'disappear':
        await _chooseDisappear();
      case 'search':
        await _showChatSearch();
      case 'media':
        await _showChatMediaGallery();
      case 'clear':
        await _clearAllMessages();
      case 'add_contact':
        await _addPeerContact();
      case 'block':
        final blockedId = _peerAccountId;
        if (blockedId != null) {
          final blocked = await blockAccountWithConfirmation(
            context,
            blockedId,
            name: peerName(widget.conversation),
          );
          if (blocked && mounted) {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          }
        }
      case 'report':
        final accountId = _peerAccountId;
        if (accountId != null) {
          await showReportAccountDialog(
            context,
            accountId: accountId,
            accountName: peerName(widget.conversation),
          );
        }
      case 'delete':
      case 'leave':
        await _deleteOrLeave();
    }
  }

  Future<void> _startDirectCall(String kind) async {
    final accountId = _peerAccountId;
    if (accountId == null) return;
    try {
      final result = await CallService.instance.startDirectCall(
        accountId: accountId,
        kind: kind,
        conversationId: _conversationId,
      );
      if (!mounted) return;
      if (result == null) {
        showErrorSnack(
          context,
          UiText.t(context, 'Panggilan tidak dapat dimulai.'),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CallStatusScreen(
            call: result['call'] as Map<String, dynamic>,
            jitsi: result['jitsi'] as Map<String, dynamic>,
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _startGroupCall(String kind) async {
    try {
      await CallService.instance.startGroupCall(
        _conversationId,
        kind: kind,
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openGroupMap() async {
    final auth = context.read<AuthStore>();
    Future<bool> readyToOpen() async {
      if (!auth.backgroundLocation || !auth.locationConsent) return false;
      try {
        final data = await auth.api.get(
          'conversations/$_conversationId/live-location',
        );
        final items = data is Map && data['data'] is List
            ? (data['data'] as List).whereType<Map>()
            : const <Map>[];
        final myId = auth.user?['user_id'];
        return items.any((item) => item['user_id'] == myId);
      } catch (_) {
        // Let the map show its own error state if the check fails.
        return true;
      }
    }

    Future<void> openGroupInfo() async {
      await Navigator.of(context).push<Object?>(
        MaterialPageRoute<Object?>(
          builder: (_) => GroupInfoScreen(
            conversationId: _conversationId,
            initial: widget.conversation,
            highlightLocationShare: true,
          ),
        ),
      );
    }

    if (!await readyToOpen()) {
      if (!mounted) return;
      await openGroupInfo();
      if (!mounted) return;
      if (!await readyToOpen()) {
        if (mounted) _loadConversation();
        return;
      }
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupMapScreen(
          conversationId: _conversationId,
          title: _groupTitle ?? UiText.t(context, 'Peta grup'),
        ),
      ),
    );
    if (mounted) _loadConversation();
  }

  /// Merges consecutive photos from the same sender (within a minute) so they
  /// render as one collage instead of separate bubbles.
  List<Object> _groupImageMessages(List<Map<String, dynamic>> messages) {
    final entries = <Object>[];
    var i = 0;
    while (i < messages.length) {
      final message = messages[i];
      final isImage = '${message['type']}' == 'image' &&
          message['media_id'] is int &&
          message['deleted_at'] == null;
      if (isImage) {
        final group = <Map<String, dynamic>>[message];
        final base = DateTime.tryParse('${message['created_at']}');
        var j = i + 1;
        while (j < messages.length) {
          final next = messages[j];
          if ('${next['type']}' != 'image' ||
              next['media_id'] is! int ||
              next['deleted_at'] != null ||
              next['sender_user_id'] != message['sender_user_id']) {
            break;
          }
          final at = DateTime.tryParse('${next['created_at']}');
          if (base != null && at != null && at.difference(base).inSeconds > 60) {
            break;
          }
          group.add(next);
          j++;
        }
        if (group.length > 1) {
          entries.add(group);
          i = j;
          continue;
        }
      }
      entries.add(message);
      i++;
    }
    return entries;
  }

  List<Widget> _buildMessageSlivers(
    BuildContext context,
    dynamic myId,
    String? token,
  ) {
    DateTime parseAt(Object? value) =>
        DateTime.tryParse('${value ?? ''}')?.toLocal() ?? DateTime.now();
    final timeline = <({DateTime at, int seq, String kind, Object data})>[];
    var seq = 0;
    for (final entry in _groupImageMessages(_visibleMessages)) {
      final first = entry is List<Map<String, dynamic>>
          ? entry.first
          : entry as Map<String, dynamic>;
      timeline.add((
        at: parseAt(first['created_at']),
        seq: seq++,
        kind: entry is List<Map<String, dynamic>> ? 'grid' : 'message',
        data: entry,
      ));
    }
    for (final order in _orderHistory.reversed.where(
        (row) => !['selesai', 'dibatalkan'].contains('${row['status']}'))) {
      timeline.add((
        at: parseAt(order['created_at']),
        seq: seq++,
        kind: 'chatOrder',
        data: order,
      ));
    }
    for (final job in _broadcastJobs.reversed.where(
        (row) => !['selesai', 'batal', 'kedaluwarsa']
            .contains('${row['status']}'))) {
      timeline.add((
        at: parseAt(job['created_at']),
        seq: seq++,
        kind: 'broadcast',
        data: job,
      ));
    }
    for (final order in _marketOrders.reversed) {
      timeline.add((
        at: parseAt(order['created_at']),
        seq: seq++,
        kind: 'market',
        data: order,
      ));
    }
    timeline.sort((a, b) {
      final cmp = a.at.compareTo(b.at);
      return cmp != 0 ? cmp : a.seq.compareTo(b.seq);
    });
    final dayEntries =
        <DateTime, List<({DateTime at, int seq, String kind, Object data})>>{};
    for (final item in timeline) {
      final day = DateTime(item.at.year, item.at.month, item.at.day);
      dayEntries.putIfAbsent(day, () => []).add(item);
    }

    final scheme = Theme.of(context).colorScheme;
    final slivers = <Widget>[];
    _dateKeys.clear();
    dayEntries.forEach((day, entries) {
      final label = chatDateLabel(day.toIso8601String());
      _dateKeys[label] = GlobalKey();
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Center(
              child: Container(
                key: _dateKeys[label],
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = entries[index];
                if (item.kind == 'chatOrder') {
                  return Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: _chatOrderCard(
                      context,
                      order: item.data as Map<String, dynamic>,
                    ),
                  );
                }
                if (item.kind == 'broadcast') {
                  final job = item.data as Map<String, dynamic>;
                  final jobId = job['job_id'];
                  if (jobId is! int) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: _BroadcastOrderCard(
                      key: ValueKey('broadcast-$jobId'),
                      jobId: jobId,
                      initial: job,
                      textColor: scheme.onSurface,
                      metaColor: scheme.onSurfaceVariant,
                      onChanged: _loadActiveOrder,
                    ),
                  );
                }
                if (item.kind == 'market') {
                  final order = item.data as Map<String, dynamic>;
                  final orderId = order['order_id'];
                  if (orderId is! int) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: _MarketOrderCard(
                      key: ValueKey('market-$orderId'),
                      order: order,
                      onChanged: _loadActiveOrder,
                    ),
                  );
                }
                final entry = item.data;
                if (entry is List<Map<String, dynamic>>) {
                  return _ImageGridBubble(
                    key: ValueKey('img-${entry.first['message_id']}'),
                    messages: entry,
                    mine: entry.first['sender_user_id'] == myId,
                    headers: token == null || token.isEmpty
                        ? null
                        : {'Authorization': 'Bearer $token'},
                    onLongPress: entry.first['message_id'] is int
                        ? () => _showMessageMenu(entry.first)
                        : null,
                  );
                }
                final message = entry as Map<String, dynamic>;
                final mine = message['sender_user_id'] == myId;
                final id = message['message_id'] as int?;
                final canInteract = id != null &&
                    id > 0 &&
                    message['deleted_at'] == null &&
                    message['pending'] != true;
                return _MessageBubble(
                  key: ValueKey(id),
                  message: message,
                  mine: mine,
                  token: token,
                  animate: id != null && _incomingIds.contains(id),
                  onLongPress:
                      canInteract ? () => _showMessageMenu(message) : null,
                  onReact: canInteract
                      ? (emoji) => _reactMessage(message, emoji)
                      : null,
                  onLocationTap: _showLocationPreview,
                  onLocationDirections: _directionsFromLocation,
                  onPollVote: _votePoll,
                  senderName: mine
                      ? null
                      : _memberNames[message['sender_user_id'] as int?],
                  quoted: message['reply_to_message_id'] is int
                      ? _messages.firstWhere(
                          (item) =>
                              item['message_id'] ==
                              message['reply_to_message_id'],
                          orElse: () => <String, dynamic>{},
                        )
                      : null,
                );
              },
              childCount: entries.length,
            ),
          ),
        ),
      );
    });
    return slivers;
  }

  Widget _chatOrderCard(
    BuildContext context, {
    required Map<String, dynamic> order,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final status = '${order['status'] ?? ''}';
    final accounts = context.read<AuthStore>().accounts;
    bool owns(dynamic id) =>
        id is int && accounts.any((account) => account['account_id'] == id);
    final driver = owns(order['driver_account_id']);
    final requester = owns(order['requester_account_id']);
    final requesterPrice = (order['requester_price'] as num?)?.toInt();
    final price = currentOrderPrice(order);
    final driverPlate = '${order['driver_vehicle_plate'] ?? ''}'.trim();
    final currency = '${order['currency'] ?? 'IDR'}';
    final locked = order['price_locked'] == true;
    final rating = order['rating'] as int?;
    final startData = order['start'] is Map
        ? Map<String, dynamic>.from(order['start'] as Map)
        : const <String, dynamic>{};
    final endData = order['end'] is Map
        ? Map<String, dynamic>.from(order['end'] as Map)
        : const <String, dynamic>{};
    final startLabel =
        '${startData['label'] ?? order['start_label'] ?? ''}'.trim();
    final endLabel = '${endData['label'] ?? order['end_label'] ?? ''}'.trim();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = dark ? const Color(0xFFF59E0B) : const Color(0xFFB45309);
    final green = dark ? const Color(0xFF16A34A) : const Color(0xFF166534);
    const statusLabels = {
      'mengirim': 'Mengirim',
      'terkirim': 'Terkirim',
      'ditawar': 'Ditawar',
      'disetujui': 'Disetujui',
      'batal_diminta': 'Minta batal',
      'dibatalkan': 'Dibatalkan',
      'selesai': 'Selesai',
    };
    final statusColor = switch (status) {
      'selesai' => green,
      'dibatalkan' => scheme.error,
      'disetujui' => scheme.primary,
      'ditawar' => amber,
      'batal_diminta' => scheme.error,
      _ => scheme.onSurfaceVariant,
    };
    final buttons = <Widget>[];
    void action(
      String name,
      IconData icon,
      String label, {
      bool primary = false,
      bool danger = false,
    }) {
      if (primary) {
        const style = ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 44)),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
          textStyle: WidgetStatePropertyAll(TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          )),
        );
        buttons.add(name == 'pay'
            ? FilledButton.icon(
                onPressed: () => _orderAction(name, order),
                style: style,
                icon: Icon(icon, size: 18),
                label: Text(UiText.t(context, label)),
              )
            : FilledButton.tonalIcon(
                onPressed: () => _orderAction(name, order),
                style: style,
                icon: Icon(icon, size: 18),
                label: Text(UiText.t(context, label)),
              ));
        return;
      }
      final color = danger ? scheme.error : scheme.onSurfaceVariant;
      buttons.add(TextButton.icon(
        onPressed: () => _orderAction(name, order),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 44),
        ),
        icon: Icon(icon, size: 18, color: color),
        label: Text(
          UiText.t(context, label),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ));
    }

    final lastOfferBy = '${order['last_offer_by']}';
    final waitingForRequester = status == 'ditawar' && lastOfferBy == 'driver';
    final waitingForDriver = status == 'ditawar' && lastOfferBy == 'requester';
    if (driver) {
      if (status == 'terkirim' || status == 'ditawar') {
        action('map', Icons.directions_outlined, 'Rute');
        if (requesterPrice != null) {
          action('accept', Icons.check_circle_outline, 'Setuju', primary: true);
        }
        if (!waitingForRequester) {
          action('offer', Icons.price_change_outlined, 'Tawar');
        }
        action('cancel', Icons.close, 'Batal', danger: true);
      } else if (status == 'disetujui') {
        action('map', Icons.directions, 'Rute', primary: true);
        action('finish', Icons.flag_outlined, 'Selesai');
        action('destination-report', Icons.report_gmailerrorred_outlined,
            'Tujuan tidak sesuai',
            danger: true);
        action('cancel', Icons.close, 'Batal', danger: true);
      } else if (status == 'batal_diminta') {
        action('approve-cancel', Icons.check, 'Setujui batal', primary: true);
        action('reject-cancel', Icons.block, 'Tolak');
      }
    } else if (requester) {
      if (status == 'terkirim') {
        // After sending: no price offer on this side, only the route.
        action('map', Icons.route_outlined, 'Jalur');
        action('cancel', Icons.close, 'Batal', danger: true);
      } else if (status == 'ditawar') {
        if (!waitingForDriver) {
          action('accept', Icons.check_circle_outline, 'Setuju', primary: true);
          if (!locked) action('counter', Icons.swap_horiz, 'Tawar balik');
        }
        action('map', Icons.route_outlined, 'Jalur');
        action('cancel', Icons.close, 'Batal', danger: true);
      } else if (status == 'disetujui') {
        action('map', Icons.route_outlined, 'Jalur');
        if ('${order['payment_status'] ?? 'unpaid'}' != 'paid') {
          action('pay', Icons.payments_outlined, 'Bayar', primary: true);
        }
        action('request-cancel', Icons.cancel_outlined, 'Minta batal',
            danger: true);
      } else if (status == 'selesai' && rating == null) {
        action('map', Icons.route_outlined, 'Jalur');
        buttons.add(FilledButton.icon(
          onPressed: () => _rateOrder(order),
          icon: const Icon(Icons.star_outline, size: 18),
          label: Text(
            UiText.t(context, 'Beri penilaian'),
            style: const TextStyle(fontSize: 12.5),
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
        ));
      }
    }
    if (['selesai', 'dibatalkan'].contains(status) &&
        !buttons.any((w) => w is IconButton)) {
      action('map', Icons.route_outlined, 'Jalur');
    }

    final statusText = UiText.t(
      context,
      status == 'ditawar' && '${order['last_offer_by'] ?? ''}' == 'driver'
          ? 'Penawaran driver'
          : status == 'dibatalkan'
              ? ('${order['cancelled_by'] ?? ''}' == 'driver'
                  ? 'Ditolak driver'
                  : '${order['cancelled_by'] ?? ''}' == 'system'
                      ? 'Kedaluwarsa'
                      : '${order['cancelled_by'] ?? ''}' == 'requester'
                          ? 'Dibatalkan pemesan'
                          : 'Dibatalkan')
              : status == 'disetujui'
                  ? ('${order['trip_phase'] ?? ''}' == 'delivering'
                      ? 'Sedang diantar'
                      : 'Sedang dijemput')
                  : (statusLabels[status] ?? 'Order'),
    );
    final unpaidApproved = status == 'disetujui' &&
        '${order['payment_status'] ?? 'unpaid'}' != 'paid';
    final canPulse = status == 'disetujui' &&
        widget.active &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final routeText = [
      if (startLabel.isNotEmpty) startLabel,
      if (endLabel.isNotEmpty) endLabel,
    ].join(' → ');
    final peer = widget.conversation['peer'];
    final peerType = peer is Map ? '${peer['type_code'] ?? ''}' : '';
    final vehicleType =
        '${order['vehicle'] ?? order['driver_type'] ?? peerType}'.toLowerCase();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SizedBox(
          width: double.infinity,
          child: Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PulseBuilder(
                        enabled: canPulse,
                        reverse: false,
                        duration: const Duration(milliseconds: 1500),
                        builder: (context, t) {
                          final glowT = 1 - (2 * t - 1).abs();
                          final chipAlpha = canPulse ? 0.14 + 0.10 * glowT : 0.14;
                          final edge = t < 0.15
                              ? t / 0.15
                              : (t > 0.85 ? (1 - t) / 0.15 : 1.0);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: chipAlpha),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (canPulse) ...[
                                  Opacity(
                                    opacity: 0.35 + 0.65 * edge,
                                    child: Transform.translate(
                                      offset: Offset(-4 + 8 * t, 0),
                                      child: SideVehicleIcon(
                                        type: vehicleType,
                                        size: 17,
                                        color: statusColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      if (unpaidApproved)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            UiText.t(context, 'Belum dibayar'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: amber,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if ((status == 'terkirim' || status == 'ditawar') &&
                    '${order['expires_at'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  CountdownText(
                    expiresAt: order['expires_at'],
                    onFinished: _loadActiveOrder,
                  ),
                ],
              ],
            ),
            if (startLabel.isNotEmpty || endLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.place_outlined,
                      size: 15, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Tooltip(
                      message: routeText,
                      child: Text(
                        routeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: UiText.t(
                                context, 'Jarak diverifikasi server'),
                            child: Icon(Icons.verified_rounded,
                                size: 16, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (((order['duration_s'] as num? ?? 0) / 60).round() >
                          0)
                        Text(
                          '· ${((order['duration_s'] as num? ?? 0) / 60).round()} ${UiText.t(context, 'mnt')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (chatMessageTime(order['created_at']).isNotEmpty)
                        Text(
                          '· ${chatMessageTime(order['created_at'])}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (price != null) ...[
                  const SizedBox(width: 8),
                  PulsePrice(
                    text: formatMoney(currency, price),
                    active: status == 'ditawar' &&
                        (() {
                          final by = '${order['last_offer_by'] ?? ''}';
                          return driver ? by == 'requester' : by == 'driver';
                        })(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: status == 'ditawar' &&
                              (() {
                                final by = '${order['last_offer_by'] ?? ''}';
                                return driver
                                    ? by == 'requester'
                                    : by == 'driver';
                              })()
                          ? amber
                          : scheme.primary,
                    ),
                  ),
                ],
              ],
            ),
            if (order['route_mismatch'] == true) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 15, color: amber),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      UiText.t(context,
                          'Jarak dari aplikasi tidak sesuai dengan rute server.'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: amber,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (order['driver_location_blocked'] == true) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.gps_off, size: 15, color: scheme.error),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      UiText.t(context,
                          'Driver diblokir 24 jam karena lokasi tidak valid.'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (status == 'disetujui' && '${order['payment_status'] ?? 'unpaid'}' == 'paid') ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.verified_outlined, size: 16, color: green),
                  const SizedBox(width: 5),
                  Text(
                    UiText.t(context, 'Sudah dibayar'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: green,
                    ),
                  ),
                ],
              ),
            ],
            if (requester && status == 'disetujui' && driverPlate.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.directions_car_outlined,
                      size: 15, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Text(
                    driverPlate,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ],
            if (status == 'selesai' && rating != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  for (var i = 1; i <= 5; i++)
                    Icon(
                      i <= rating ? Icons.star : Icons.star_border,
                      size: 15,
                      color: const Color(0xFFF59E0B),
                    ),
                  if ('${order['rating_body'] ?? ''}'.trim().isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${order['rating_body']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (buttons.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: buttons),
            ],
          ],
        ),
      ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveLocationBar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mine = _liveMineExpiresAt;
    final parts = <String>[
      if (mine != null) UiText.t(context, 'Anda'),
      if (_liveOthers > 0)
        '$_liveOthers ${UiText.t(context, 'anggota')}',
    ];
    return Material(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Icon(Icons.share_location, size: 18, color: scheme.onPrimaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                parts.isEmpty ? l10n.liveMembersSharing('$_liveOthers') : parts.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            if (mine != null) ...[
              CountdownText(
                expiresAt: mine,
                onFinished: _loadLiveLocations,
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: l10n.stopSharing,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: _liveBusy ? null : _stopLiveLocation,
                icon: Icon(Icons.stop_circle_outlined,
                    size: 20, color: scheme.onPrimaryContainer),
              ),
            ],
            if (mine == null &&
                _liveOthers == 1 &&
                _liveOtherLat != null &&
                _liveOtherLng != null)
              IconButton(
                tooltip: AppLocalizations.of(context).directions,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: () => _directionsToLocation(
                  (_liveOtherName?.isNotEmpty ?? false)
                      ? _liveOtherName!
                      : AppLocalizations.of(context).location,
                  _liveOtherLat!,
                  _liveOtherLng!,
                ),
                icon: Icon(Icons.directions,
                    size: 20, color: scheme.onPrimaryContainer),
              ),
            IconButton(
              tooltip: UiText.t(context, 'Lihat peta'),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: _openLiveMap,
              icon: Icon(Icons.map_outlined,
                  size: 20, color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_stickyDayLabel == null && _dateKeys.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateStickyDay());
    }
    final auth = context.watch<AuthStore>();
    final isGroup = widget.conversation['type'] == 'group';
    final peer = widget.conversation['peer'];
    final peerMap = peer is Map ? Map<String, dynamic>.from(peer) : null;
    final title = isGroup
        ? (_groupTitle?.isNotEmpty == true
            ? _groupTitle!
            : '${widget.conversation['title'] ?? UiText.t(context, 'Grup')}')
        : (peer is Map
            ? '${peer['display_name'] ?? ''}'
            : '${widget.conversation['title'] ?? UiText.t(context, 'Percakapan')}');
    final myId = auth.user?['user_id'];
    final typingLabel = _typingNames.isEmpty
        ? null
        : isGroup
            ? UiText.t(
                context,
                '{0} sedang mengetik…',
                [_typingNames.values.join(', ')],
              )
            : UiText.t(context, 'sedang mengetik…');
    final subtitle = typingLabel ??
        (isGroup
            ? UiText.t(
                context,
                '{0} anggota',
                ['${widget.conversation['member_count'] ?? ''}'],
              )
            : null);
    final groupAvatarId = widget.conversation['avatar_media_id'];
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        leadingWidth: 44,
        leading: widget.embedded
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: UiText.t(context, 'Kembali ke daftar chat'),
                onPressed: _closeRoom,
              )
            : null,
        titleSpacing: 0,
        title: GestureDetector(
          onTap: () {
            if (isGroup) {
              _openGroupInfo();
              return;
            }
            final accountId = peerMap?['account_id'];
            if (accountId is! int) return;
            openAccountProfile(
              context,
              accountId,
              initialName: '${peerMap?['display_name'] ?? ''}',
            );
          },
          child: Row(
            children: [
              if (isGroup)
                GroupAvatar(
                  mediaId: groupAvatarId as int?,
                  token: auth.api.accessToken,
                  radius: 16,
                )
              else
                AccountTypeAvatar(
                  account: peerMap,
                  radius: 16,
                  token: auth.api.accessToken,
                  showStatusDot: true,
                ),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!isGroup && peerMap?['verified'] == true) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified,
                            size: 14,
                            color: Color(0xFF16A34A),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: typingLabel != null
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.only(right: 2),
        actions: [
          // Groups only support video calls, so the voice button is hidden.
          if (!isGroup)
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                iconSize: 22,
                onPressed: () => _startDirectCall('voice'),
                icon: const Icon(Icons.call_outlined),
                tooltip: UiText.t(context, 'Panggilan suara'),
              ),
            ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              iconSize: 22,
              onPressed: () => isGroup
                  ? _startGroupCall('video')
                  : _startDirectCall('video'),
              icon: const Icon(Icons.videocam_outlined),
              tooltip: UiText.t(context, 'Panggilan video'),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              iconSize: 20,
              onPressed: () => _chatMenuAction('search'),
              icon: const Icon(Icons.search),
              tooltip: UiText.t(context, 'Cari pesan'),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            iconSize: 20,
            tooltip: UiText.t(context, 'Menu percakapan'),
            onSelected: _chatMenuAction,
            itemBuilder: (_) => [
              _menuItem(
                'pin',
                _pinned ? Icons.push_pin_outlined : Icons.push_pin,
                UiText.t(context, _pinned ? 'Lepas pin' : 'Pin percakapan'),
              ),
              if (isGroup)
                _menuItem(
                  'mute',
                  _muted
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  UiText.t(
                    context,
                    _muted ? 'Aktifkan notifikasi' : 'Bisukan notifikasi',
                  ),
                ),
              if (isGroup)
                _menuItem(
                  'map',
                  Icons.map_outlined,
                  UiText.t(context, 'Peta anggota'),
                ),
              _menuItem(
                'disappear',
                Icons.timer_outlined,
                UiText.t(context, 'Pesan sementara'),
              ),
              _menuItem(
                'search',
                Icons.search,
                UiText.t(context, 'Cari pesan'),
              ),
              _menuItem(
                'media',
                Icons.photo_library_outlined,
                UiText.t(context, 'Galeri media'),
              ),
              _menuItem(
                'clear',
                Icons.cleaning_services_outlined,
                UiText.t(context, 'Bersihkan semua pesan'),
              ),
              if (!isGroup && _peerAccountId != null && !_peerIsContact)
                _menuItem(
                  'add_contact',
                  Icons.person_add_alt_1,
                  UiText.t(context, 'Tambah ke kontak'),
                ),
              if (!isGroup && _peerAccountId != null)
                _menuItem(
                  'block',
                  Icons.block,
                  UiText.t(context, 'Blokir pengguna'),
                ),
              if (!isGroup && _peerAccountId != null)
                _menuItem(
                  'report',
                  Icons.flag_outlined,
                  UiText.t(context, 'Laporkan akun'),
                ),
              if (isGroup)
                _menuItem(
                  'leave',
                  Icons.logout,
                  UiText.t(context, 'Keluar dari grup'),
                ),
            ],
          ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
        children: [
          if (isGroup) _GroupCallBanner(conversationId: _conversationId),
          if (_liveMineExpiresAt != null || _liveOthers > 0)
            _buildLiveLocationBar(context),
          if (_disappearSeconds > 0 && !_chatSearchActive)
            _disappearStrip(context),
          if (_pinnedMessages.isNotEmpty) _pinnedBanner(context),
          if (_chatSearchActive) _chatSearchBar(context),
          Expanded(
            // Tapping anywhere in the message area dismisses the keyboard.
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: _loading
                ? const Center(child: CircularProgressIndicator())
                : (_messages.isEmpty &&
                        _orderHistory.isEmpty &&
                        _broadcastJobs.isEmpty &&
                        _marketOrders.isEmpty)
                    ? Center(child: Text(UiText.t(context, 'Belum ada pesan')))
                    : NotificationListener<ScrollMetricsNotification>(
                        onNotification: (notification) {
                          if (_autoStickBottom &&
                              !_userInteracted &&
                              _scroll.hasClients) {
                            final target = _scroll.position.maxScrollExtent;
                            if ((target - _scroll.position.pixels).abs() > 1) {
                              _scroll.jumpTo(target);
                            }
                          }
                          return false;
                        },
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: (notification) {
                            if (notification.direction !=
                                ScrollDirection.idle) {
                              _userInteracted = true;
                            }
                            return false;
                          },
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    // With few messages the content is shorter
                                    // than the viewport; anchor it to the bottom
                                    // so messages always start from above the
                                    // composer instead of hanging at the top.
                                    final anchorBottom = _messages.length < 40;
                                    final scrollView = CustomScrollView(
                                      key: _scrollViewKey,
                                      controller: _scroll,
                                      shrinkWrap: anchorBottom,
                                      slivers: [
                                        if (_loadingOlder)
                                          const SliverToBoxAdapter(
                                            child: Padding(
                                              padding: EdgeInsets.all(10),
                                              child: Center(
                                                child: SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ..._buildMessageSlivers(
                                          context,
                                          myId,
                                          auth.api.accessToken,
                                        ),
                                      ],
                                    );
                                    if (!anchorBottom) return scrollView;
                                    return Align(
                                      alignment: Alignment.bottomCenter,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxHeight: box.maxHeight,
                                        ),
                                        child: scrollView,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (_messages.isEmpty &&
                                  _orderHistory.isNotEmpty)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.chat_bubble_outline,
                                            size: 28,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant
                                                .withValues(alpha: 0.5),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            UiText.t(context, 'Belum ada pesan'),
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant
                                                  .withValues(alpha: 0.7),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (_stickyDayLabel != null)
                                Positioned(
                                  top: 4,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          _stickyDayLabel!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
              ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyTo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(7, 2, 2, 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(
                            left: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _replyTo!['sender_name'] != null
                                        ? '${_replyTo!['sender_name']}'
                                        : UiText.t(context, 'Balas'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                  ),
                                  Text(
                                    '${_replyTo!['type'] == 'text' ? (_replyTo!['body'] ?? '') : messagePreview(_replyTo)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, height: 1.15),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                  minWidth: 30, minHeight: 30),
                              onPressed: () =>
                                  setState(() => _replyTo = null),
                              icon: const Icon(Icons.close, size: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_recording)
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                      color: Theme.of(context)
                          .colorScheme
                          .errorContainer
                          .withValues(alpha: 0.35),
                      child: Row(
                        children: [
                          const Icon(Icons.fiber_manual_record,
                              color: Color(0xFFDC2626), size: 12),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${UiText.t(context, 'Merekam…')} '
                              '${_formatVoiceDuration(_recordElapsed)}',
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 44),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: _cancelVoiceRecording,
                            child: Text(UiText.t(context, 'Batal')),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 44),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: _finishVoiceRecording,
                            child: Text(
                                UiText.t(context, 'Kirim sekarang')),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_peerBusiness &&
                      MediaQuery.viewInsetsOf(context).bottom == 0)
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        iconSize: 20,
                        onPressed: _openBusinessMenu,
                        icon: const Icon(Icons.storefront_outlined),
                        tooltip: UiText.t(context, 'Bisnis'),
                      ),
                    ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      iconSize: 20,
                      onPressed: _sending ? null : _pickAttachment,
                      icon: const Icon(Icons.add),
                      tooltip: UiText.t(context, 'Kirim foto atau file'),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: TextField(
                      controller: _message,
                      focusNode: _inputFocus,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: UiText.t(context, 'Tulis pesan…'),
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.75),
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      onChanged: _onTypingChanged,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 2),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      visualDensity: VisualDensity.compact,
                      iconSize: 20,
                      tooltip: UiText.t(context, 'Rekam suara'),
                      onPressed:
                          _sending || _recording ? null : _startVoiceRecording,
                      icon: const Icon(Icons.mic_none),
                    ),
                  ),
                  const SizedBox(width: 2),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _message,
                    builder: (context, value, _) {
                      final scheme = Theme.of(context).colorScheme;
                      final canSend = value.text.trim().isNotEmpty && !_sending;
                      return SizedBox(
                        width: 44,
                        height: 44,
                        child: IconButton.filled(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          style: IconButton.styleFrom(
                            disabledBackgroundColor:
                                scheme.surfaceContainerHighest,
                            disabledForegroundColor:
                                scheme.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                          onPressed: canSend ? _send : null,
                          icon: _sending
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.send),
                        ),
                      );
                    },
                  ),
                ],
                  ),
                ],
              ),
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.token,
    this.senderName,
    this.quoted,
    this.animate = false,
    this.onLongPress,
    this.onReact,
    this.onLocationTap,
    this.onLocationDirections,
    this.onPollVote,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final String? token;
  final String? senderName;
  final Map<String, dynamic>? quoted;
  final bool animate;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onReact;
  final void Function(Map location, bool mine)? onLocationTap;
  final ValueChanged<Map>? onLocationDirections;
  final void Function(Map<String, dynamic> message, int optionIndex)?
      onPollVote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = mine
        ? (dark ? scheme.primaryContainer : scheme.primary)
        : (dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerHigh);
    final bubbleTextColor = mine
        ? (dark ? scheme.onPrimaryContainer : Colors.white)
        : scheme.onSurface;
    final bubbleMetaColor = mine
        ? (dark
            ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
            : Colors.white70)
        : scheme.onSurfaceVariant;
    final deleted = message['deleted_at'] != null;
    final type = '${message['type'] ?? 'text'}';
    final mediaId = message['media_id'];
    final location = message['location'];
    final headers = token == null || token!.isEmpty
        ? null
        : {'Authorization': 'Bearer $token'};
    final pending = message['pending'] == true;
    final failed = message['failed'] == true;
    final delivered = (message['delivered_count'] as int? ?? 0) > 0;
    final read = (message['read_count'] as int? ?? 0) > 0;
    final reactions = message['reactions'] is Map
        ? Map<String, dynamic>.from(message['reactions'] as Map)
        : <String, dynamic>{};

    if (!deleted && type == 'poll' && message['poll'] is Map) {
      return _PollBubble(
        message: message,
        mine: mine,
        pending: pending,
        failed: failed,
        delivered: delivered,
        read: read,
        onLongPress: onLongPress,
        onVote: onPollVote == null
            ? null
            : (index) => onPollVote!(message, index),
      );
    }

    // Images are sent without the coloured bubble: rounded photo with the
    // timestamp overlaid at the bottom-right, like most messengers.
    if (!deleted && type == 'image' && mediaId is int) {
      return _ImageMessageBubble(
        message: message,
        mine: mine,
        headers: headers,
        pending: pending,
        failed: failed,
        delivered: delivered,
        read: read,
        onLongPress: onLongPress,
      );
    }

    Widget content;
    if (deleted) {
      content = Text(
        UiText.t(context, 'Pesan ini dihapus'),
        style: TextStyle(
          fontStyle: FontStyle.italic,
          color: bubbleTextColor.withValues(alpha: 0.45),
        ),
      );
    } else if (type == 'image' && mediaId != null) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AppNetworkImage(
          url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
          headers: headers,
          width: 220,
          fit: BoxFit.cover,
          lowQuality: true,
          thumbnailWidth: 420,
          persist: true,
          errorWidget: Padding(
            padding: const EdgeInsets.all(8),
            child: Text(UiText.t(context, 'Gambar tidak tersedia')),
          ),
        ),
      );
    } else if (type == 'audio') {
      content = mediaId is int
          ? _VoiceNoteBubble(
              mediaId: mediaId,
              token: token,
              color: bubbleTextColor,
              waveform: decodeVoiceWaveform('${message['body'] ?? ''}'),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.hourglass_top,
                    size: 18, color: bubbleTextColor),
                const SizedBox(width: 8),
                Text(
                  UiText.t(context, 'Pesan suara'),
                  style: TextStyle(
                    color: bubbleTextColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            );
    } else if (type == 'file' && mediaId is int) {
      content = InkWell(
        onTap: () => openChatMedia(
          context,
          mediaId,
          token,
          filename: '${message['body'] ?? ''}',
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.insert_drive_file_outlined,
                size: 26, color: bubbleTextColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${message['body'] ?? UiText.t(context, 'File')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: bubbleTextColor,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.download, size: 14, color: bubbleMetaColor),
          ],
        ),
      );
    } else if (type == 'location' && location is Map) {
      final label =
          '${location['label'] ?? '${location['lat']}, ${location['lng']}'}';
      content = InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onLocationTap == null
            ? null
            : () => onLocationTap!(location, mine),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
          decoration: BoxDecoration(
            color: bubbleTextColor.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: bubbleTextColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.location_on,
                    size: 18, color: bubbleTextColor),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: bubbleTextColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      AppLocalizations.of(context).tapToViewMap,
                      style: TextStyle(
                        color: bubbleTextColor.withValues(alpha: 0.78),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (!mine && onLocationDirections != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: AppLocalizations.of(context).directions,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onLocationDirections!(location),
                  style: IconButton.styleFrom(
                    backgroundColor: bubbleTextColor.withValues(alpha: 0.12),
                    foregroundColor: bubbleTextColor,
                  ),
                  icon: const Icon(Icons.directions, size: 18),
                ),
              ],
            ],
          ),
        ),
      );
    } else {
      content = Text(
        '${message['body'] ?? ''}',
        style: TextStyle(
          color: bubbleTextColor,
          fontSize: 14.5,
          height: 1.35,
        ),
      );
    }

    Widget body = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          // Keep bubbles readable on tablets instead of spanning the width.
          maxWidth:
              (MediaQuery.sizeOf(context).width * 0.76).clamp(240.0, 560.0),
        ),
        margin: EdgeInsets.only(bottom: reactions.isNotEmpty ? 0 : 8),
        padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
        decoration: BoxDecoration(
          color: bubbleColor,
          border: mine
              ? null
              : Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                  width: 0.8,
                ),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 6),
            bottomRight: Radius.circular(mine ? 6 : 18),
          ),
          boxShadow: [
            BoxShadow(
              color: mine
                  ? scheme.primary.withValues(alpha: dark ? 0.28 : 0.18)
                  : Colors.black.withValues(alpha: dark ? 0.18 : 0.05),
              blurRadius: mine ? 12 : 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (quoted != null && quoted!.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 3),
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
                decoration: BoxDecoration(
                  color: bubbleTextColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border(
                    left: BorderSide(
                      color: bubbleTextColor.withValues(alpha: 0.7),
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  '${quoted!['sender_name'] != null && '${quoted!['sender_name']}'.trim().isNotEmpty ? '${quoted!['sender_name']}: ' : ''}'
                  '${quoted!['type'] == 'text' ? (quoted!['body'] ?? '') : messagePreview(quoted)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    color: bubbleTextColor.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
            if (senderName != null && senderName!.isNotEmpty) ...[
              Text(
                senderName!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 2),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: content),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chatMessageTime(message['created_at']),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: bubbleMetaColor,
                      ),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 3),
                      Icon(
                        failed
                            ? Icons.error_outline
                            : pending
                                ? Icons.schedule
                                : read || delivered
                                    ? Icons.done_all
                                    : Icons.done,
                        size: 12,
                        color: failed
                            ? Theme.of(context).colorScheme.error
                            : read
                                ? const Color(0xFF38BDF8)
                                : bubbleMetaColor,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (reactions.isNotEmpty) {
      final reactionBar = Container(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in reactions.entries)
                  if ((entry.value as num? ?? 0) > 0)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: onReact == null ? null : () => onReact!(entry.key),
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(minWidth: 40, minHeight: 36),
                        child: Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.45),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${entry.key}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${entry.value}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
      // Keep the reaction bar in the message flow so it never overlaps the
      // next bubble.
      body = Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          body,
          Transform.translate(
            offset: const Offset(0, -6),
            child: Padding(
              padding: EdgeInsets.only(
                left: mine ? 0 : 6,
                right: mine ? 6 : 0,
                bottom: 2,
              ),
              child: reactionBar,
            ),
          ),
        ],
      );
    }
    final interactive = onLongPress == null
        ? body
        : GestureDetector(onLongPress: onLongPress, child: body);
    if (!animate) return interactive;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      child: interactive,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 12),
          child: child,
        ),
      ),
    );
  }
}

String _wallClock(dynamic iso) {
  final parsed = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (parsed == null) return '';
  return DateFormat('HH:mm').format(parsed);
}

Widget _imageMetaOverlay(
  BuildContext context,
  Map<String, dynamic> message, {
  required bool mine,
  required bool pending,
  required bool failed,
  required bool delivered,
  required bool read,
}) {
  return Positioned(
    right: 5,
    bottom: 5,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _wallClock(message['created_at']),
            style: const TextStyle(fontSize: 9.5, color: Colors.white),
          ),
          if (mine) ...[
            const SizedBox(width: 3),
            Icon(
              failed
                  ? Icons.error_outline
                  : pending
                      ? Icons.schedule
                      : read || delivered
                          ? Icons.done_all
                          : Icons.done,
              size: 11,
              color: failed
                  ? Colors.redAccent
                  : read
                      ? const Color(0xFF7DD3FC)
                      : Colors.white,
            ),
          ],
        ],
      ),
    ),
  );
}

/// Single photo message: no coloured bubble, just the rounded image.
class _ImageMessageBubble extends StatelessWidget {
  const _ImageMessageBubble({
    required this.message,
    required this.mine,
    required this.headers,
    required this.pending,
    required this.failed,
    required this.delivered,
    required this.read,
    this.onLongPress,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final Map<String, String>? headers;
  final bool pending;
  final bool failed;
  final bool delivered;
  final bool read;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final mediaId = message['media_id'] as int;
    Widget body = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * 0.62).clamp(180.0, 300.0),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            children: [
              AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
                headers: headers,
                width: 240,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 480,
                persist: true,
                errorWidget: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(UiText.t(context, 'Gambar tidak tersedia')),
                ),
              ),
              _imageMetaOverlay(
                context,
                message,
                mine: mine,
                pending: pending,
                failed: failed,
                delivered: delivered,
                read: read,
              ),
            ],
          ),
        ),
      ),
    );
    return onLongPress == null
        ? body
        : GestureDetector(onLongPress: onLongPress, child: body);
  }
}

/// Collage of consecutive photos from the same sender (2×2 with +N).
class _ImageGridBubble extends StatelessWidget {
  const _ImageGridBubble({
    super.key,
    required this.messages,
    required this.mine,
    required this.headers,
    this.onLongPress,
  });

  final List<Map<String, dynamic>> messages;
  final bool mine;
  final Map<String, String>? headers;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    const double total = 240;
    const double gap = 2;
    const double cell = (total - gap) / 2;
    final shown = messages.take(4).toList();
    final remaining = messages.length - shown.length;
    final last = messages.last;
    final read = (last['read_count'] as int? ?? 0) > 0;
    final delivered = (last['delivered_count'] as int? ?? 0) > 0;
    Widget tile(Map<String, dynamic> message, int index) {
      final mediaId = message['media_id'] as int;
      final isLast = index == shown.length - 1;
      return GestureDetector(
        onTap: () => openChatMedia(
          context,
          mediaId,
          headers?['Authorization']?.replaceFirst('Bearer ', ''),
          filename: '${message['body'] ?? ''}',
        ),
        child: SizedBox(
          width: cell,
          height: cell,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
                headers: headers,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 320,
                persist: true,
                errorWidget: const ColoredBox(color: Colors.black12),
              ),
              if (isLast && remaining > 0)
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.45),
                  child: Center(
                    child: Text(
                      '+$remaining',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < shown.length; i += 2) {
      final pair = <Widget>[];
      for (var j = i; j < i + 2 && j < shown.length; j++) {
        if (pair.isNotEmpty) pair.add(const SizedBox(width: gap));
        pair.add(tile(shown[j], j));
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
      rows.add(Row(mainAxisSize: MainAxisSize.min, children: pair));
    }

    Widget body = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        width: total,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
            children: [
              Column(mainAxisSize: MainAxisSize.min, children: rows),
              _imageMetaOverlay(
                context,
                last,
                mine: mine,
                pending: last['pending'] == true,
                failed: last['failed'] == true,
                delivered: delivered,
                read: read,
              ),
            ],
          ),
          ),
        ),
      ),
    );
    return onLongPress == null
        ? body
        : GestureDetector(onLongPress: onLongPress, child: body);
  }
}

/// Poll message card with live counts and tappable options.
class _PollBubble extends StatelessWidget {
  const _PollBubble({
    required this.message,
    required this.mine,
    required this.pending,
    required this.failed,
    required this.delivered,
    required this.read,
    this.onLongPress,
    this.onVote,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final bool pending;
  final bool failed;
  final bool delivered;
  final bool read;
  final VoidCallback? onLongPress;
  final ValueChanged<int>? onVote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final poll = Map<String, dynamic>.from(message['poll'] as Map);
    final question = '${poll['question'] ?? ''}';
    final options =
        (poll['options'] as List? ?? const []).map((e) => '$e').toList();
    final counts = (poll['counts'] as List? ?? const [])
        .map((e) => (e as num?)?.toInt() ?? 0)
        .toList();
    final myVotes = (poll['my_votes'] as List? ?? const [])
        .whereType<int>()
        .toSet();
    final multiple = poll['multiple'] == true;
    final total = (poll['total_votes'] as num?)?.toInt() ??
        counts.fold<int>(0, (a, b) => a + b);

    Widget body = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * 0.76).clamp(240.0, 420.0),
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    question,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        multiple ? Icons.check_box_outlined : Icons.radio_button_checked,
                        size: 14,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        multiple
                            ? UiText.t(context, 'Pilih satu atau lebih')
                            : UiText.t(context, 'Pilih satu'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            for (var i = 0; i < options.length; i++)
              InkWell(
                onTap: onVote == null ? null : () => onVote!(i),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            multiple
                                ? (myVotes.contains(i)
                                    ? Icons.check_box
                                    : Icons.check_box_outline_blank)
                                : (myVotes.contains(i)
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked),
                            size: 19,
                            color: myVotes.contains(i)
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              options[i],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: myVotes.contains(i)
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          Text(
                            i < counts.length ? '${counts[i]}' : '0',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          value: total == 0
                              ? 0
                              : ((i < counts.length ? counts[i] : 0) / total)
                                  .clamp(0.0, 1.0),
                          backgroundColor:
                              scheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Divider(height: 1, thickness: 0.5),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
              child: Row(
                children: [
                  Text(
                    '$total ${UiText.t(context, 'suara')}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _wallClock(message['created_at']),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 3),
                    Icon(
                      failed
                          ? Icons.error_outline
                          : pending
                              ? Icons.schedule
                              : read || delivered
                                  ? Icons.done_all
                                  : Icons.done,
                      size: 12,
                      color: failed
                          ? scheme.error
                          : read
                              ? const Color(0xFF38BDF8)
                              : scheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return onLongPress == null
        ? body
        : GestureDetector(onLongPress: onLongPress, child: body);
  }
}

/// In-chat marker for an ongoing group call. Group calls never ring; members
/// only see this banner and join on demand.
class _GroupCallBanner extends StatelessWidget {
  const _GroupCallBanner({required this.conversationId});

  final int conversationId;

  Future<void> _join(BuildContext context, Map<String, dynamic> active) async {
    final callId = active['call_id'];
    if (callId is! int) return;
    try {
      await CallService.instance.joinGroupCall(conversationId, callId);
    } catch (error) {
      await CallService.instance.refreshGroupCall(conversationId);
      if (context.mounted &&
          CallService.instance.groupCall(conversationId) != null) {
        showErrorSnack(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: CallService.instance,
      builder: (context, _) {
        final active = CallService.instance.groupCall(conversationId);
        if (active == null) return const SizedBox.shrink();
        final participants = active['participant_count'] ?? 0;
        final joined = active['joined'] == true;
        final video = active['kind'] == 'video';
        return Material(
          color: scheme.primaryContainer,
          child: InkWell(
            onTap: () => _join(context, active),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    video ? Icons.videocam : Icons.call,
                    size: 20,
                    color: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Panggilan grup berlangsung'),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        Text(
                          UiText.t(
                            context,
                            '{0} peserta · ketuk untuk gabung',
                            ['$participants'],
                          ),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    UiText.t(context, joined ? 'Kembali' : 'Gabung'),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}


/// Marketplace order card (warung/jasa) rendered inside the direct chat
/// between the customer's personal account and the provider's business
/// account, mirroring the driver broadcast order card.
class _MarketOrderCard extends StatefulWidget {
  const _MarketOrderCard({
    super.key,
    required this.order,
    required this.onChanged,
  });

  final Map<String, dynamic> order;
  final Future<void> Function() onChanged;

  @override
  State<_MarketOrderCard> createState() => _MarketOrderCardState();
}

class _MarketOrderCardState extends State<_MarketOrderCard> {
  bool _busy = false;

  Map<String, dynamic> get _order => widget.order;
  int? get _orderId => _order['order_id'] as int?;

  bool _ownsAccount(BuildContext context, dynamic accountId) {
    if (accountId is! int) return false;
    return context
        .read<AuthStore>()
        .accounts
        .any((account) => account['account_id'] == accountId);
  }

  bool _isProvider(BuildContext context) {
    final provider = _order['provider'];
    return provider is Map &&
        _ownsAccount(context, provider['account_id']);
  }

  bool _isCustomer(BuildContext context) {
    final customer = _order['customer'];
    final userId = context.read<AuthStore>().user?['user_id'];
    return customer is Map && userId != null && customer['user_id'] == userId;
  }

  Future<void> _action(String action) async {
    final id = _orderId;
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('orders/$id/$action', {});
      await widget.onChanged();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay() async {
    final id = _orderId;
    if (id == null || _busy) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: _order, kind: 'market'),
      ),
    );
    if (mounted) await widget.onChanged();
  }

  Future<void> _openDetail() async {
    final id = _orderId;
    if (id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: id, initial: _order),
      ),
    );
    if (mounted) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final order = _order;
    final id = _orderId;
    if (id == null) return const SizedBox.shrink();
    final status = '${order['status'] ?? ''}';
    final type = '${order['type'] ?? ''}';
    final code = '${order['code'] ?? ''}';
    final currency = '${order['currency'] ?? 'IDR'}';
    final total = (order['total'] as num?) ?? 0;
    final providerRaw = order['provider'];
    final provider = providerRaw is Map
        ? Map<String, dynamic>.from(providerRaw)
        : <String, dynamic>{};
    final customerRaw = order['customer'];
    final customer = customerRaw is Map
        ? Map<String, dynamic>.from(customerRaw)
        : <String, dynamic>{};
    final isProvider = _isProvider(context);
    final isCustomer = _isCustomer(context);
    final businessName = '${provider['display_name'] ?? ''}'.trim();
    final customerName = '${customer['display_name'] ?? ''}'.trim();
    final handle = '${provider['handle'] ?? ''}'.trim();
    final time = chatMessageTime(order['created_at']);
    final title = businessName.isNotEmpty ? businessName : code;
    final subtitleParts = <String>[
      if (handle.isNotEmpty) '@$handle',
      if (isProvider && customerName.isNotEmpty) customerName,
      if (code.isNotEmpty && handle.isEmpty) code,
      if (time.isNotEmpty) time,
    ];
    final subtitle = subtitleParts.join(' · ');

    Color statusColor;
    switch (status) {
      case 'pending':
        statusColor = dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        break;
      case 'accepted':
        statusColor = dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
        break;
      case 'in_progress':
      case 'delivering':
        statusColor = dark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
        break;
      case 'completed':
        statusColor = dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        break;
      case 'cancelled':
        statusColor = dark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
        break;
      default:
        statusColor = scheme.onSurfaceVariant;
    }

    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final recordStatus = '${order['payment_record_status'] ?? ''}';
    final channel = '${order['payment_channel'] ?? ''}'.trim();
    final paid = paymentStatus == 'paid' || recordStatus == 'paid';
    final failed = paymentStatus == 'failed' || recordStatus == 'failed';
    final pendingPay = !paid && !failed && recordStatus == 'pending';
    final methodLabel = order['payment_method'] == 'cash'
        ? UiText.t(context, 'Tunai')
        : UiText.t(context, 'Transfer');
    final channelLabel =
        channel.isNotEmpty ? paymentChannelName(channel) : methodLabel;
    final String payLabel;
    final Color payColor;
    if (failed) {
      payLabel = '${UiText.t(context, 'Gagal')} · $channelLabel';
      payColor = dark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);
    } else if (paid) {
      payLabel = '${UiText.t(context, 'Lunas')} · $channelLabel';
      payColor = dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    } else if (pendingPay) {
      payLabel = '${UiText.t(context, 'Menunggu')} · $channelLabel';
      payColor = dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    } else {
      payLabel = '${UiText.t(context, 'Belum dibayar')} · $methodLabel';
      payColor = dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    }

    final itemsRaw = order['items'];
    final items = itemsRaw is List ? itemsRaw.whereType<Map>().toList() : [];
    final itemsSummary = items.take(3).map((item) {
      final qty = item['quantity'] ?? 1;
      final name = '${item['name'] ?? ''}';
      return '$qty× $name';
    }).join(', ');

    final transferUnpaid =
        order['payment_method'] == 'transfer' && !paid;

    Widget? primary;
    String? hint;
    if (isCustomer &&
        ['accepted', 'in_progress'].contains(status) &&
        transferUnpaid) {
      primary = FilledButton.icon(
        onPressed: _busy ? null : _pay,
        icon: const Icon(Icons.payments_outlined, size: 18),
        label: Text(UiText.t(context, 'Bayar sekarang')),
      );
    } else if (isProvider && status == 'pending') {
      primary = FilledButton(
        onPressed: _busy ? null : () => _action('accept'),
        child: Text(UiText.t(context, 'Terima order')),
      );
    } else if (isProvider && status == 'accepted') {
      primary = FilledButton(
        onPressed: _busy || transferUnpaid ? null : () => _action('progress'),
        child: Text(UiText.t(context, 'Mulai proses')),
      );
      if (transferUnpaid) {
        hint = UiText.t(
          context,
          'Menunggu pemesan menyelesaikan pembayaran transfer.',
        );
      }
    } else if (isProvider && status == 'in_progress' && type == 'food') {
      final hasDelivery = order['delivery'] is Map;
      primary = FilledButton(
        onPressed: _busy
            ? null
            : () => _action(hasDelivery ? 'deliver' : 'complete'),
        child: Text(
          UiText.t(context, hasDelivery ? 'Mulai antar' : 'Siap diambil'),
        ),
      );
    } else if (isProvider &&
        (status == 'delivering' ||
            (status == 'in_progress' && type != 'food'))) {
      primary = FilledButton(
        onPressed: _busy ? null : () => _action('complete'),
        child: Text(UiText.t(context, 'Selesaikan order')),
      );
    }

    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openDetail,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.storefront_outlined,
                      size: 19,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMoney(currency, total),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: status == 'cancelled'
                          ? scheme.error
                          : scheme.primary,
                      decoration: status == 'cancelled'
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _marketChip(
                    context,
                    orderStatusLabel(status),
                    statusColor,
                    icon: Icons.receipt_long_outlined,
                  ),
                  if (!(status == 'cancelled' && !paid))
                    _marketChip(
                      context,
                      payLabel,
                      payColor,
                      icon: paid
                          ? Icons.check_circle_outline
                          : failed
                              ? Icons.error_outline
                              : Icons.payments_outlined,
                    ),
                ],
              ),
              if (itemsSummary.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    itemsSummary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    hint,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (primary != null) primary,
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: _openDetail,
                    child: Text(UiText.t(context, 'Lihat detail')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _marketChip(
    BuildContext context,
    String label,
    Color color, {
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Chat order card for an automatic driver job; refreshes its status while the
/// conversation stays open so it does not show the status at creation time.
class _BroadcastOrderCard extends StatefulWidget {
  const _BroadcastOrderCard({
    super.key,
    required this.jobId,
    required this.initial,
    required this.textColor,
    required this.metaColor,
    this.onChanged,
  });

  final int jobId;
  final Map<String, dynamic> initial;
  final Color textColor;
  final Color metaColor;
  final VoidCallback? onChanged;

  @override
  State<_BroadcastOrderCard> createState() => _BroadcastOrderCardState();
}

class _BroadcastOrderCardState extends State<_BroadcastOrderCard> {
  late Map<String, dynamic> _job = Map<String, dynamic>.from(widget.initial);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final status = '${_job['status'] ?? ''}';
      if (['selesai', 'batal', 'kedaluwarsa'].contains(status)) return;
      _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'broadcast/${widget.jobId}',
          );
      if (!mounted) return;
      if (data is Map && data['job'] is Map) {
        setState(() {
          _job = {
            ..._job,
            ...Map<String, dynamic>.from(data['job'] as Map),
          };
        });
      }
    } catch (_) {}
  }

  Future<void> _rate() async {
    var stars = 5;
    final note = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Beri rating')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setDialogState(() => stars = i),
                      icon: Icon(
                        i <= stars ? Icons.star : Icons.star_border,
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                ],
              ),
              TextField(
                controller: note,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: UiText.t(dialogContext, 'Catatan (opsional)'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      note.dispose();
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${widget.jobId}/rate',
            {'rating': stars, 'body': note.text.trim()},
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      note.dispose();
    }
  }

  Future<bool> _confirm(String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tidak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _act(String path, Map<String, dynamic> body) async {
    try {
      await context.read<AuthStore>().api.post(
            path,
            body,
          );
      await _load();
      widget.onChanged?.call();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _setStatus(String action) async {
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${widget.jobId}/status',
            {'action': action},
          );
      await _load();
    } catch (_) {}
  }

  /// Requester "Jalur": mirror the chat order map page — directions to the
  /// pickup (then destination) while active, read-only tracking afterwards.
  Future<void> _openRequesterMap() async {
    final pickupLat = (_job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (_job['pickup_lng'] as num?)?.toDouble();
    final dropLat = (_job['drop_lat'] as num?)?.toDouble();
    final dropLng = (_job['drop_lng'] as num?)?.toDouble();
    final driverId = _job['driver_account_id'];
    if (driverId is int && pickupLat != null && pickupLng != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OrderTrackScreen(
            order: {
              'vehicle': _job['vehicle'],
              'start': {
                'lat': pickupLat,
                'lng': pickupLng,
                'label': _job['pickup_label'],
              },
              'end': {
                'lat': dropLat,
                'lng': dropLng,
                'label': _job['drop_label'],
              },
            },
            driverAccountId: driverId,
            driverName:
                '${(_job['driver'] is Map ? (_job['driver'] as Map)['display_name'] : null) ?? _job['driver_name'] ?? ''}',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BroadcastStatusScreen(jobId: widget.jobId),
      ),
    );
  }

  Future<void> _openDirections() async {
    final pickupLat = (_job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (_job['pickup_lng'] as num?)?.toDouble();
    final dropLat = (_job['drop_lat'] as num?)?.toDouble();
    final dropLng = (_job['drop_lng'] as num?)?.toDouble();
    if (pickupLat == null || pickupLng == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BroadcastStatusScreen(jobId: widget.jobId),
        ),
      );
      return;
    }
    final pickup = DirectionTarget(
      name: '${_job['pickup_label'] ?? UiText.t(context, 'Titik jemput')}',
      lat: pickupLat,
      lng: pickupLng,
    );
    final dropOff = dropLat != null && dropLng != null
        ? DirectionTarget(
            name: '${_job['drop_label'] ?? UiText.t(context, 'Tujuan')}',
            lat: dropLat,
            lng: dropLng,
          )
        : null;
    final status = '${_job['status']}';
    final delivering = ['diambil', 'mengantar'].contains(status);
    final target = delivering && dropOff != null ? dropOff : pickup;
    final next = delivering ? null : dropOff;
    DirectionService.instance.start(target);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(
          target: target,
          nextTarget: next,
          onPickupStarted: () async {
            if (status == 'ditugaskan') await _setStatus('to_pickup');
          },
          onDeliveryStarted: () async {
            if (status == 'ditugaskan') await _setStatus('to_pickup');
            if (status == 'ditugaskan' || status == 'menuju_pickup') {
              await _setStatus('picked');
            }
            if (status != 'mengantar') await _setStatus('delivering');
          },
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.read<AuthStore>();
    final userId = auth.user?['user_id'];
    final accountIds = auth.accounts.map((a) => a['account_id']).toSet();
    final isDriver = accountIds.contains(_job['driver_account_id']);
    final isRequester =
        userId != null && _job['requester_user_id'] == userId;
    final rawStatus = '${_job['status'] ?? ''}';
    final active = ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
        .contains(rawStatus);
    final canCancel = isRequester &&
        ['mencari', 'ditahan', 'ditugaskan', 'menuju_pickup', 'diambil']
            .contains(rawStatus);
    final statusLabel = broadcastStatusLabel(context, _job);
    final statusColor = switch (rawStatus) {
      'selesai' => const Color(0xFF16A34A),
      'batal' || 'kedaluwarsa' => scheme.error,
      'mencari' || 'ditahan' => const Color(0xFFF59E0B),
      'ditugaskan' ||
      'menuju_pickup' ||
      'diambil' ||
      'mengantar' =>
        scheme.primary,
      _ => scheme.onSurfaceVariant,
    };
    final price = _job['price'] as num?;
    final currency = '${_job['currency'] ?? 'IDR'}';
    final distanceKm =
        ((_job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
    final durationMin = ((_job['duration_s'] as num? ?? 0) / 60).round();
    final time = chatMessageTime(_job['created_at']);
    final paid = '${_job['payment_status'] ?? ''}' == 'paid';
    final pendingTransfer =
        '${_job['payment_record_status'] ?? ''}' == 'pending';
    final cashMarkable = isDriver && !paid && !pendingTransfer;
    final rating = _job['rating'] as int?;

    final buttons = <Widget>[];
    void action(
      IconData icon,
      String label,
      Future<void> Function() onTap, {
      bool primary = false,
      bool danger = false,
    }) {
      final color = danger
          ? scheme.error
          : (primary ? scheme.primary : scheme.onSurfaceVariant);
      buttons.add(TextButton.icon(
        onPressed: () => onTap(),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor:
              primary ? scheme.primary.withValues(alpha: 0.10) : null,
        ),
        icon: Icon(icon, size: 17, color: color),
        label: Text(
          UiText.t(context, label),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ));
    }

    if (active) {
      action(
        isDriver ? Icons.directions : Icons.route_outlined,
        isDriver ? 'Rute' : 'Jalur',
        () async {
          if (isDriver) {
            await _openDirections();
          } else {
            await _openRequesterMap();
          }
        },
        primary: isDriver,
      );
    }
    if (cashMarkable) {
      action(Icons.payments_outlined, 'Lunas tunai', () async {
        if (!await _confirm('Tandai lunas tunai?')) return;
        await _act(
          'broadcast/${widget.jobId}/payment',
          const {'status': 'paid'},
        );
      });
    }
    if (isRequester && active && !paid) {
      action(Icons.payments_outlined, 'Bayar', () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OrderPaymentScreen(order: _job, kind: 'broadcast'),
          ),
        );
        await _load();
      }, primary: true);
    }
    if (active && isDriver) {
      action(Icons.flag_outlined, 'Selesai', () async {
        if (!await _confirm('Selesaikan order?')) return;
        await _act(
          'broadcast/${widget.jobId}/status',
          const {'action': 'done'},
        );
      });
    }
    if (isDriver ? active : canCancel) {
      action(Icons.close, 'Batal', () async {
        if (!await _confirm('Batalkan order?')) return;
        await _act(
          'broadcast/${widget.jobId}/cancel',
          const <String, dynamic>{},
        );
      }, danger: true);
    }
    if (['selesai', 'batal', 'kedaluwarsa'].contains(rawStatus)) {
      action(Icons.route_outlined, 'Jalur', () async {
        await _openRequesterMap();
      });
    }
    if (isRequester && rawStatus == 'selesai' && rating == null) {
      buttons.add(FilledButton.icon(
        onPressed: _rate,
        icon: const Icon(Icons.star_outline, size: 16),
        label: Text(UiText.t(context, 'Beri penilaian')),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 36),
          visualDensity: VisualDensity.compact,
        ),
      ));
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: UiText.t(context, 'Jarak diverifikasi server'),
                    child: Icon(Icons.verified_outlined,
                        size: 14, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$distanceKm km',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (durationMin > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '· $durationMin ${UiText.t(context, 'mnt')}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (time.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      '· $time',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
              if (price != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatMoney(currency, price),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
              if (paid) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.verified_outlined,
                        size: 15, color: Color(0xFF16A34A)),
                    const SizedBox(width: 5),
                    Text(
                      UiText.t(context, 'Sudah dibayar'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF16A34A),
                      ),
                    ),
                  ],
                ),
              ],
              if (rawStatus == 'selesai' && rating != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= rating ? Icons.star : Icons.star_border,
                        size: 15,
                        color: const Color(0xFFF59E0B),
                      ),
                    if ('${_job['rating_body'] ?? ''}'.trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${_job['rating_body']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (buttons.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: buttons),
              ],
            ],
          ),
        ),
    );
  }
}

/// Only one voice note should play at a time across the whole chat.
final ValueNotifier<int?> _activeVoiceMediaId = ValueNotifier<int?>(null);

/// Voice message bubble: plays the uploaded audio with a progress bar.
class _VoiceNoteBubble extends StatefulWidget {
  const _VoiceNoteBubble({
    required this.mediaId,
    required this.token,
    required this.color,
    this.waveform = const [],
  });

  final int mediaId;
  final String? token;
  final Color color;
  final List<int> waveform;

  @override
  State<_VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<_VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  bool _loading = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<Duration>? _posSub;

  @override
  void initState() {
    super.initState();
    _activeVoiceMediaId.addListener(_onActiveChanged);
  }

  void _onActiveChanged() {
    if (!mounted) return;
    if (_activeVoiceMediaId.value != widget.mediaId && _playing) {
      _player.pause();
      setState(() => _playing = false);
    }
  }

  @override
  void dispose() {
    _activeVoiceMediaId.removeListener(_onActiveChanged);
    if (_activeVoiceMediaId.value == widget.mediaId) {
      _activeVoiceMediaId.value = null;
    }
    _stateSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
    try {
      if (_playing) {
        await _player.pause();
        if (_activeVoiceMediaId.value == widget.mediaId) {
          _activeVoiceMediaId.value = null;
        }
        if (mounted) setState(() => _playing = false);
        return;
      }
      if (_activeVoiceMediaId.value != widget.mediaId) {
        _activeVoiceMediaId.value = widget.mediaId;
      }
      if (_duration <= Duration.zero) {
        setState(() => _loading = true);
        final token = widget.token;
        await _player.setUrl(
          AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}'),
          headers: token == null || token.isEmpty
              ? null
              : {'Authorization': 'Bearer $token'},
        );
        _posSub?.cancel();
        _posSub = _player.positionStream.listen((pos) {
          if (mounted) setState(() => _position = pos);
        });
        _stateSub?.cancel();
        _stateSub = _player.playerStateStream.listen((state) {
          if (!mounted) return;
          if (state.processingState == ProcessingState.completed) {
            if (_activeVoiceMediaId.value == widget.mediaId) {
              _activeVoiceMediaId.value = null;
            }
            setState(() {
              _playing = false;
              _position = Duration.zero;
            });
            _player.seek(Duration.zero).then((_) => _player.pause());
          }
        });
        if (mounted) {
          setState(() {
            _loading = false;
            _duration = _player.duration ?? Duration.zero;
          });
        }
      }
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (mounted) setState(() => _playing = true);
      // play() completes only when playback ends; do not block the UI state.
      unawaited(_player.play());
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _playing = false;
        });
        showErrorSnack(
            context, UiText.t(context, 'Media tidak dapat diputar.'));
      }
    }
  }

  void _seekTo(double dx) {
    final total = _duration.inMilliseconds;
    if (total <= 0) return;
    final ratio = (dx / 120.0).clamp(0.0, 1.0);
    final target = Duration(milliseconds: (total * ratio).round());
    setState(() => _position = target);
    _player.seek(target);
  }

  String _fmt(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final total = _duration.inMilliseconds;
    final progress = total > 0
        ? (_position.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    return InkWell(
      onTap: _toggle,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: _loading
                    ? CircularProgressIndicator(strokeWidth: 2, color: color)
                    : Icon(
                        _playing
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        size: 30,
                        color: color,
                      ),
              ),
            ),
            const SizedBox(width: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  () {
                    if (_playing || _position > Duration.zero) {
                      return '${_fmt(_position)} / ${_fmt(_duration)}';
                    }
                    if (_duration > Duration.zero) {
                      return _fmt(_duration);
                    }
                    return UiText.t(context, 'Pesan suara');
                  }(),
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) => _seekTo(details.localPosition.dx),
                  onHorizontalDragUpdate: (details) =>
                      _seekTo(details.localPosition.dx),
                  child: SizedBox(
                    width: 120,
                    height: 44,
                    child: Center(
                      child: SizedBox(
                        width: 120,
                        height: 24,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            if (widget.waveform.isEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: SizedBox(
                                  width: 120,
                                  height: 3,
                                  child: Stack(
                                    children: [
                                      Container(
                                        color: color.withValues(alpha: 0.25),
                                      ),
                                      FractionallySizedBox(
                                        widthFactor: progress,
                                        child: Container(color: color),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  for (var i = 0;
                                      i < widget.waveform.length;
                                      i++)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 0.8),
                                        child: Container(
                                          height: 4 +
                                              (widget.waveform[i] / 9) * 20,
                                          decoration: BoxDecoration(
                                            color:
                                                (i / widget.waveform.length) <=
                                                        progress
                                                    ? color
                                                    : color
                                                        .withValues(alpha: 0.4),
                                            borderRadius:
                                                BorderRadius.circular(1.5),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            Positioned(
                              left: (progress * 114).clamp(0.0, 114.0),
                              child: Container(
                                width: 6,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(3),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
