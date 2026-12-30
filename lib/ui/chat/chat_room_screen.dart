import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';

import '../../config.dart';
import '../../core/api_exception.dart';
import '../../state/network_status.dart';
import '../../core/ws_client.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../../services/media_opener.dart';
import '../../services/message_sound.dart';
import '../../services/custom_gif_store.dart';
import '../../services/link_preview_service.dart';
import '../../services/code_block_parser.dart';
import '../../state/auth_store.dart';
import '../../state/chat_cache.dart';
import 'attachment_sheet.dart';
import 'create_poll_screen.dart';
import 'voice_waveform_bar.dart';
import 'message_reaction_bar.dart';
import '../../services/e2ee_service.dart';
import '../../state/chat_presence.dart';
import '../calls/call_status_screen.dart';
import '../common.dart';
import '../orders/broadcast_status_screen.dart';
import '../orders/order_payment_screen.dart';
import '../widgets/app_network_image.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/cancel_reason_dialog.dart';
import '../widgets/countdown_text.dart';
import '../widgets/price_offer_dialog.dart';
import '../widgets/message_ticks.dart';
import '../widgets/highlight_text.dart';
import '../widgets/link_preview_card.dart';
import '../widgets/code_block_card.dart';
import 'code_composer_sheet.dart';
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
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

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
  final Set<int> _dismissedSafety = <int>{};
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
  final ValueNotifier<List<double>> _recordWave = ValueNotifier(const []);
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
  final Map<String, Map<String, dynamic>> _contactAccountsByHandle = {};
  final Map<String, Map<String, dynamic>> _resolvedAccountsByHandle = {};
  final Set<String> _lookupContactPending = {};
  final Set<String> _addingContactHandles = {};
  bool _paused = false;
  bool _pinned = false;
  bool _muted = false;
  bool _hasMore = false;
  bool _loadingOlder = false;
  bool _initialScrollDone = false;
  bool _userInteracted = false;
  bool _autoStickBottom = true;
  bool _showScrollDown = false;
  String? _liveMineExpiresAt;
  bool _e2ee = false;
  bool _hasRemoteE2eeBackup = false;
  List<Map<String, dynamic>> _scheduled = [];
  List<Map<String, dynamic>> _callSchedules = [];
  NetworkStatus? _networkStatus;
  bool _flushingQueue = false;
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
    _networkStatus = context.read<NetworkStatus>();
    _networkStatus?.addListener(_onNetworkChanged);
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
      if ('${event['event']}' == 'call_schedule.updated') {
        _loadCallSchedules();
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
          if (['order', 'order_action'].contains('${message['type']}')) {
            _loadActiveOrder();
          }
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
          showAppToast(context, UiText.t(
                context,
                nextPayment == 'paid'
                    ? 'Pembayaran diterima'
                    : 'Pembayaran gagal'), error: true);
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
    // Paint cached messages immediately when they are already in memory.
    // On first open after a restart, hydrate the cache off the UI thread and
    // defer non-essential network work until after the first frame.
    final cached = ChatCache.messages(_conversationId);
    if (ChatCache.has(_conversationId) && cached.isNotEmpty) {
      _messages.addAll(cached);
      _lastId = ChatCache.lastId(_conversationId);
      _loading = false;
      _hasMore = true;
      _scrollToBottom();
      _markRead(_messages.last);
      _pollNew();
    } else if (ChatCache.has(_conversationId)) {
      _load();
    } else {
      _hydrateCacheThenLoad();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadE2ee();
      _loadScheduled();
      _loadCallSchedules();
      _flushQueue();
      _loadActiveOrder();
      _loadLiveLocations();
      if (widget.conversation['type'] == 'group') {
        _loadConversation();
      } else {
        _loadContactState();
      }
    });
    _startPoll();
  }

  Future<void> _hydrateCacheThenLoad() async {
    await ChatCache.hydrateAsync(_conversationId);
    if (!mounted) return;
    final cached = ChatCache.messages(_conversationId);
    if (ChatCache.has(_conversationId) && cached.isNotEmpty) {
      setState(() {
        _messages
          ..clear()
          ..addAll(cached);
        _lastId = ChatCache.lastId(_conversationId);
        _hasMore = true;
        _loading = false;
      });
      _scrollToBottom();
      _markRead(_messages.last);
      _pollNew();
    } else {
      await _load();
    }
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
    _networkStatus?.removeListener(_onNetworkChanged);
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
    _recordWave.dispose();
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
    final action = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_peerDriver)
                ListTile(leading: const Icon(FluentIcons.taxi), title: Text(UiText.t(sheetContext, 'Order')), onPressed: () => Navigator.of(sheetContext).pop('order'))
              else
                ListTile(leading: const Icon(FluentIcons.info), title: Text(UiText.t(sheetContext, 'Belum ada menu'))),
            ],
          ),
        ),
      ));
    if (action == 'order' && mounted) {
      final result = await Navigator.of(context).push<Map<String, dynamic>>(
        FluentPageRoute(
          builder: (_) => ChatOrderScreen(
            conversationId: _conversationId,
            driverAccountId: accountId,
            driverName: peer is Map ? '${peer['display_name'] ?? ''}' : '',
          ),
        ),
      );
      if (result != null && mounted) {
        await _loadActiveOrder();
        await _load();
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
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(
                UiText.t(dialogContext, 'Tujuan tidak sesuai?')),
            content: Text(UiText.t(dialogContext,
                'Order akan dibatalkan dan dilaporkan. Lanjutkan?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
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
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title:
                Text(UiText.t(dialogContext, labels[action] ?? 'Lanjutkan?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        path = 'chat-orders/$id/$action';
      case 'cash':
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Tandai lunas tunai?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        path = 'chat-orders/$id/payment';
        body = {'status': 'paid'};
      case 'offer':
      case 'counter':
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
          FluentPageRoute(builder: (_) => OrderPaymentScreen(order: order)),
        );
        await _loadActiveOrder();
        if (changed == true && context.mounted) {
          await context.read<AuthStore>().refresh();
        }
        return;
      case 'map':
        final driverId = order['driver_account_id'];
        final ownsDriver = context.read<AuthStore>().accounts.any(
              (account) => account['account_id'] == driverId,
            );
        final start = order['start'];
        if (ownsDriver &&
            '${order['status']}' == 'disetujui' &&
            start is Map) {
          final end = order['end'];
          final delivering = '${order['trip_phase'] ?? ''}' == 'delivering';
          final routeRef = 'chat_order_${order['order_id']}';
          final pickup = DirectionTarget(
            name: '${start['label'] ?? UiText.t(context, 'Titik awal')}',
            lat: (start['lat'] as num).toDouble(),
            lng: (start['lng'] as num).toDouble(),
            ref: routeRef,
          );
          final dropOff = end is Map
              ? DirectionTarget(
                  name: '${end['label'] ?? UiText.t(context, 'Tujuan')}',
                  lat: (end['lat'] as num).toDouble(),
                  lng: (end['lng'] as num).toDouble(),
                  ref: routeRef,
                )
              : null;
          final target = delivering && dropOff != null ? dropOff : pickup;
          final next = delivering ? null : dropOff;
          await Navigator.of(context).push(
            FluentPageRoute<void>(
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
        final peer = widget.conversation['peer'];
        if (driverId is int) {
          await Navigator.of(context).push(
            FluentPageRoute<void>(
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
      FluentPageRoute<Object?>(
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
      _recordWave.value = const [];
      try {
        _ampSub = _recorder
            .onAmplitudeChanged(const Duration(milliseconds: 120))
            .listen((amp) {
          final db = amp.current.isFinite ? amp.current : -55.0;
          _ampSamples.add(((db + 55) / 55).clamp(0.0, 1.0));
          final recent = _ampSamples.length > 48
              ? _ampSamples.sublist(_ampSamples.length - 48)
              : _ampSamples;
          _recordWave.value = List<double>.of(recent);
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
    _recordWave.value = const [];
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
    _recordWave.value = const [];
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
      Map<String, dynamic> media;
      String messageBody = waveform;
      if (_e2ee) {
        final plain = await File(path).readAsBytes();
        final encrypted = E2eeService.encryptBytes(_conversationId, plain);
        if (encrypted == null) {
          throw Exception(UiText.t(
              context, 'Kunci rahasia diperlukan untuk media ini.'));
        }
        media = await api.uploadBytes(
          'media',
          bytes: encrypted,
          filename: 'voice.m4a',
          purpose: 'chat',
        );
        messageBody = '${E2eeService.mediaPrefix}$waveform';
      } else {
        media = await api.uploadFile(
          'media',
          filePath: path,
          purpose: 'chat',
        );
      }
      final payload = media['media'];
      if (payload is! Map || payload['media_id'] is! int) {
        throw Exception(UiText.t(context, 'Upload lampiran gagal.'));
      }
      final data = await api.post(
        'conversations/$_conversationId/messages',
        {
          'type': 'audio',
          'media_id': payload['media_id'],
          'body': messageBody,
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

  void _onNetworkChanged() {
    if (_networkStatus?.online == true) {
      _flushQueue();
    }
  }

  String get _chatQueueKey => 'sekitar_chat_queue_$_conversationId';

  Future<void> _loadScheduled() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'messages/scheduled',
            query: {'conversation_id': '$_conversationId'},
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _scheduled = rows);
    } catch (_) {}
  }

  Future<void> _queueOutgoing(String text, int? replyId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_chatQueueKey);
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          list.addAll(decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e)));
        }
      } catch (_) {}
    }
    list.add({
      'body': text,
      if (replyId != null) 'reply_to_message_id': replyId,
      'queued_at': DateTime.now().toUtc().toIso8601String(),
    });
    await prefs.setString(_chatQueueKey, jsonEncode(list));
  }

  Future<void> _flushQueue() async {
    if (_flushingQueue || _networkStatus?.online == false) return;
    _flushingQueue = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chatQueueKey);
      if (raw == null || raw.isEmpty) return;
      List<Map<String, dynamic>> list = [];
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          list = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      } catch (_) {
        await prefs.remove(_chatQueueKey);
        return;
      }
      final remaining = <Map<String, dynamic>>[];
      var sent = 0;
      for (final item in list) {
        final body = '${item['body'] ?? ''}';
        if (body.isEmpty) continue;
        try {
          final data = await context.read<AuthStore>().api.post(
                'conversations/$_conversationId/messages',
                {
                  'type': 'text',
                  'body': body,
                  if (item['reply_to_message_id'] is int)
                    'reply_to_message_id': item['reply_to_message_id'],
                },
                _sendAccountId?.toString(),
              );
          if (data['message'] is Map) {
            _upsert(
              Map<String, dynamic>.from(data['message'] as Map),
              playSound: false,
            );
          }
          sent++;
        } catch (error) {
          final code = error is ApiException ? error.code : '';
          if (['network_error', 'timeout', 'tls_error', 'offline'].contains(code)) {
            remaining.add(item);
            remaining.addAll(list.sublist(list.indexOf(item) + 1));
            break;
          }
        }
      }
      if (remaining.isEmpty) {
        await prefs.remove(_chatQueueKey);
      } else {
        await prefs.setString(_chatQueueKey, jsonEncode(remaining));
      }
      if (sent > 0 && mounted) {
        showAppToast(context, UiText.t(context, 'Pesan tertunda terkirim.'));
      }
    } finally {
      _flushingQueue = false;
    }
  }

  Future<void> _openScheduled() async {
    await _loadScheduled();
    if (!mounted) return;
    await showAppSheet(context: context, isScrollControlled: true, builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Future<void> refresh() async {
            await _loadScheduled();
            if (sheetContext.mounted) setSheetState(() {});
          }

          Future<void> create() async {
            final controller = TextEditingController();
            final now = DateTime.now();
            var when = now.add(const Duration(hours: 1));
            String? dialogError;
            final saved = await showAppDialog<bool>(
              context: context,
              builder: (dialogContext) => StatefulBuilder(
                builder: (dialogContext, setDialogState) {
                  final scheme = _schemeOf(dialogContext);
                  final timeText =
                      '${formatMediumDate(dialogContext, when)} · '
                      '${_TimeValue.fromDateTime(when).format(dialogContext)}';
                  final future = when.isAfter(DateTime.now());
                  return AppAlertDialog(
                    title: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            FluentIcons.clock,
                            size: 16,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            UiText.t(dialogContext, 'Jadwalkan pesan'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    content: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            UiText.t(dialogContext, 'Isi pesan'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextBox(
                            controller: controller,
                            maxLines: 3,
                            minLines: 2,
                            style: const TextStyle(fontSize: 13.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            onChanged: (_) {
                              if (dialogError != null) {
                                setDialogState(() => dialogError = null);
                              } else {
                                setDialogState(() {});
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          Text(
                            UiText.t(dialogContext, 'Kirim pada'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          HoverButton(
                            onPressed: () async {
                              final date = await _showFluentDatePicker(
                                context: context,
                                initialDate: when,
                                firstDate: now,
                                lastDate: now.add(const Duration(days: 30)),
                              );
                              if (date == null) return;
                              final time = await _showFluentTimePicker(
                                context: context,
                                initialTime: _TimeValue.fromDateTime(when),
                              );
                              if (time == null) return;
                              setDialogState(() {
                                when = DateTime(
                                  date.year,
                                  date.month,
                                  date.day,
                                  time.hour,
                                  time.minute,
                                );
                                dialogError = null;
                              });
                            },
                            builder: (context, states) {
                              final hovered =
                                  states.isHovered || states.isFocused;
                              final pressed = states.isPressed;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: pressed
                                      ? scheme.surfaceContainerHighest
                                      : hovered
                                          ? scheme.surfaceContainerHighest
                                          : scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: hovered
                                        ? scheme.primary.withValues(alpha: 0.35)
                                        : scheme.outlineVariant,
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      FluentIcons.calendar,
                                      size: 16,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        timeText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      FluentIcons.chevron_right,
                                      size: 14,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          if (!future || dialogError != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  FluentIcons.error_badge,
                                  size: 14,
                                  color: scheme.error,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    !future
                                        ? UiText.t(
                                            dialogContext,
                                            'Waktu kirim harus di masa depan.',
                                          )
                                        : dialogError!,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    actions: [
                      SizedBox(
                        height: 34,
                        child: Button(
                          style: _buttonStyle(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: Text(
                            UiText.t(dialogContext, 'Batal'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 34,
                        child: FilledButton(
                          style: _buttonStyle(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                          ),
                          onPressed:
                              future && controller.text.trim().isNotEmpty
                                  ? () => Navigator.of(dialogContext).pop(true)
                                  : null,
                          child: Text(
                            UiText.t(dialogContext, 'Jadwalkan'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
            final text = controller.text.trim();
            controller.dispose();
            if (saved != true || text.isEmpty || !mounted) return;
            if (!when.isAfter(DateTime.now())) {
              showErrorSnack(
                context,
                UiText.t(context, 'Waktu kirim harus di masa depan.'),
              );
              return;
            }
            try {
              await context.read<AuthStore>().api.post(
                    'conversations/$_conversationId/messages/schedule',
                    {
                      'body': text,
                      'send_at': when.toUtc().toIso8601String(),
                    },
                    _sendAccountId?.toString(),
                  );
              await refresh();
              if (mounted) {
                showAppToast(context, UiText.t(context, 'Pesan dijadwalkan.'));
              }
            } catch (error) {
              if (mounted) showErrorSnack(context, error);
            }
          }

          final items = _scheduled;
          final media = MediaQuery.sizeOf(sheetContext);
          final landscape = media.width > media.height;
          final scheme = _schemeOf(sheetContext);

          Widget scheduleCard(Map<String, dynamic> item) {
            final at = DateTime.tryParse('${item['send_at'] ?? ''}')?.toLocal();
            final timeText = at == null
                ? '${item['send_at'] ?? ''}'
                : '${formatMediumDate(sheetContext, at)} '
                    '${_TimeValue.fromDateTime(at).format(sheetContext)}';
            return Container(
              padding: const EdgeInsets.fromLTRB(9, 7, 4, 7),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.outlineVariant,
                  width: 0.7,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.clock,
                      size: 15,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${item['body'] ?? ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              FluentIcons.calendar,
                              size: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                timeText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 2),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: Tooltip(
                      message: UiText.t(sheetContext, 'Batalkan'),
                      child: IconButton(
                        onPressed: () async {
                          try {
                            await context.read<AuthStore>().api.delete(
                                  'messages/scheduled/${item['scheduled_id']}',
                                  accountId: _sendAccountId?.toString(),
                                );
                            await refresh();
                          } catch (error) {
                            if (mounted) showErrorSnack(context, error);
                          }
                        },
                        style: ButtonStyle(
                          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                          foregroundColor: WidgetStatePropertyAll(
                            scheme.error,
                          ),
                          backgroundColor: WidgetStateProperty.resolveWith(
                            (states) => states.isHovered || states.isPressed
                                ? scheme.error.withValues(alpha: 0.10)
                                : Colors.transparent,
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        icon: const Icon(FluentIcons.delete, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: media.height * (landscape ? 0.84 : 0.72),
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 8, 7),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              FluentIcons.clock,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              UiText.t(sheetContext, 'Pesan terjadwal'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          if (items.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${items.length}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: 32,
                            child: FilledButton(
                              style: _buttonStyle(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: create,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(FluentIcons.add, size: 14),
                                  const SizedBox(width: 4),
                                  Text(
                                    UiText.t(sheetContext, 'Buat jadwal'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: Tooltip(
                              message: UiText.t(sheetContext, 'Tutup'),
                              child: IconButton(
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
                                style: const ButtonStyle(
                                  padding:
                                      WidgetStatePropertyAll(EdgeInsets.zero),
                                ),
                                icon: Icon(
                                  FluentIcons.chrome_close,
                                  size: 17,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 0.5, color: scheme.outlineVariant),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.10),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                FluentIcons.clock,
                                size: 24,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              UiText.t(
                                sheetContext,
                                'Belum ada pesan terjadwal.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              UiText.t(
                                sheetContext,
                                'Jadwalkan pesan agar terkirim otomatis nanti.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Flexible(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final twoColumns = constraints.maxWidth >= 480 &&
                                items.length >= 2;
                            if (twoColumns) {
                              return SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  8,
                                  10,
                                  4,
                                ),
                                child: GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  padding: EdgeInsets.zero,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                    mainAxisExtent: 74,
                                  ),
                                  itemCount: items.length,
                                  itemBuilder: (context, index) =>
                                      scheduleCard(items[index]),
                                ),
                              );
                            }
                            return ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, index) =>
                                  scheduleCard(items[index]),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ));
    await _loadScheduled();
  }

  Future<void> _loadE2ee() async {
    await E2eeService.load(_conversationId);
    if (!mounted) return;
    final enabled = E2eeService.enabled(_conversationId);
    setState(() => _e2ee = enabled);
    if (enabled) {
      await _syncE2eeBackup(silent: true);
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$_conversationId/e2ee-backup',
          );
      if (!mounted) return;
      setState(() =>
          _hasRemoteE2eeBackup = data is Map && '${data['envelope'] ?? ''}'.isNotEmpty);
    } catch (_) {}
  }

  Future<void> _syncE2eeBackup({bool silent = false}) async {
    final recovery = await E2eeService.createRecovery(_conversationId);
    if (recovery == null) return;
    try {
      await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/e2ee-backup',
            {'envelope': recovery.envelope},
          );
      if (mounted) setState(() => _hasRemoteE2eeBackup = true);
    } catch (error) {
      if (!silent && mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _showRecoveryKeyDialog() async {
    final recovery = await E2eeService.createRecovery(_conversationId);
    if (recovery == null) return;
    try {
      await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/e2ee-backup',
            {'envelope': recovery.envelope},
          );
      if (mounted) setState(() => _hasRemoteE2eeBackup = true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(title: Text(UiText.t(dialogContext, 'Kunci pemulihan')), content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(
                dialogContext,
                'Simpan kode ini di tempat aman. Kode ini memulihkan kunci chat rahasia di perangkat lain tanpa mengirim kunci ke server.',
              ),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _schemeOf(dialogContext).surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                recovery.code,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              UiText.t(
                dialogContext,
                'Cadangan terenkripsi sudah tersimpan di server untuk akun ini.',
              ),
              style: TextStyle(
                fontSize: 11,
                color: _schemeOf(dialogContext).onSurfaceVariant,
              ),
            ),
          ],
        ), actions: [
          Button(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: recovery.code));
            },
            child: Text(UiText.t(dialogContext, 'Salin')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Tutup')),
          ),
        ]));
  }

  Future<void> _restoreFromRecovery() async {
    final controller = TextEditingController();
    final code = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(title: Text(UiText.t(dialogContext, 'Pulihkan kunci rahasia')), content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(
                dialogContext,
                'Masukkan kode pemulihan dari perangkat lain. Kunci akan dipulihkan dari cadangan terenkripsi di server.',
              ),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(dialogContext, 'Kode pemulihan'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: controller, autofocus: true)]),
          ],
        ), actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(UiText.t(dialogContext, 'Pulihkan')),
          ),
        ]));
    controller.dispose();
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$_conversationId/e2ee-backup',
          );
      final envelope = data is Map ? '${data['envelope'] ?? ''}' : '';
      if (envelope.isEmpty) {
        if (mounted) {
          showErrorSnack(
            context,
            UiText.t(context, 'Belum ada cadangan kunci untuk percakapan ini.'),
          );
        }
        return;
      }
      final ok = await E2eeService.restoreFromRecovery(
        _conversationId,
        code,
        envelope,
      );
      if (!mounted) return;
      if (!ok) {
        showErrorSnack(context, UiText.t(context, 'Kode pemulihan salah.'));
        return;
      }
      setState(() {
        _e2ee = true;
        _hasRemoteE2eeBackup = true;
      });
      showAppToast(context, UiText.t(context, 'Kunci rahasia dipulihkan.'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _configureE2ee() async {
    final passphrase = TextEditingController();
    final repeat = TextEditingController();
    var showPass = false;
    var showRepeat = false;
    String? errorText;
    final enable = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final scheme = _schemeOf(dialogContext);
          final landscape = MediaQuery.sizeOf(dialogContext).width >
              MediaQuery.sizeOf(dialogContext).height;

          Widget field({
            required String label,
            required TextEditingController controller,
            required bool obscure,
            required VoidCallback onToggle,
          }) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                TextBox(
                  controller: controller,
                  obscureText: obscure,
                  style: const TextStyle(fontSize: 13),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  prefix: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 10),
                    child: Icon(FluentIcons.lock, size: 15),
                  ),
                  suffix: IconButton(
                    icon: Icon(
                      obscure ? FluentIcons.red_eye : FluentIcons.hide,
                      size: 16,
                    ),
                    onPressed: onToggle,
                  ),
                  onChanged: (_) {
                    if (errorText != null) {
                      setDialogState(() => errorText = null);
                    }
                  },
                ),
              ],
            );
          }

          final passField = field(
            label: UiText.t(dialogContext, 'Kode rahasia'),
            controller: passphrase,
            obscure: !showPass,
            onToggle: () => setDialogState(() => showPass = !showPass),
          );
          final repeatField = field(
            label: UiText.t(dialogContext, 'Ulangi kode rahasia'),
            controller: repeat,
            obscure: !showRepeat,
            onToggle: () => setDialogState(() => showRepeat = !showRepeat),
          );

          return AppAlertDialog(
            title: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    FluentIcons.lock,
                    size: 16,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    UiText.t(dialogContext, 'Chat rahasia'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(
                    dialogContext,
                    'Pesan teks, voice note, gambar, dan file dienkripsi end-to-end dengan kode rahasia. Kedua pihak harus memakai kode yang sama. Lokasi, panggilan, dan kartu order tidak ikut dienkripsi.',
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (_e2ee) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.55),
                        width: 0.7,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(dialogContext, 'Sidik jari kunci'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          E2eeService.fingerprint(_conversationId),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                            letterSpacing: 0.8,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          UiText.t(
                            dialogContext,
                            'Cocokkan sidik jari ini dengan lawan bicara untuk memastikan kunci sama.',
                          ),
                          style: TextStyle(
                            fontSize: 10.5,
                            height: 1.3,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: Button(
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      onPressed: () =>
                          Navigator.of(dialogContext).pop('recovery'),
                      child: _btnChild(
                        const Icon(FluentIcons.password_field, size: 16),
                        Text(
                          UiText.t(dialogContext, 'Kunci pemulihan'),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ),
                ],
                if (!_e2ee) ...[
                  const SizedBox(height: 12),
                  if (landscape)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: passField),
                        const SizedBox(width: 8),
                        Expanded(child: repeatField),
                      ],
                    )
                  else ...[
                    passField,
                    const SizedBox(height: 8),
                    repeatField,
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: scheme.error.withValues(alpha: 0.35),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            FluentIcons.error_badge,
                            size: 15,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              errorText!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: Button(
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      onPressed: () =>
                          Navigator.of(dialogContext).pop('restore'),
                      child: _btnChild(
                        const Icon(FluentIcons.history, size: 16),
                        Flexible(
                          child: Text(
                            UiText.t(
                              dialogContext,
                              'Pulihkan dari kunci pemulihan',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (_e2ee)
                SizedBox(
                  height: 36,
                  child: Button(
                    style: _buttonStyle(
                      foregroundColor: scheme.error,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(false),
                    child: Text(
                      UiText.t(dialogContext, 'Matikan mode rahasia'),
                      style: TextStyle(fontSize: 12.5, color: scheme.error),
                    ),
                  ),
                ),
              SizedBox(
                height: 36,
                child: Button(
                  style: _buttonStyle(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text(
                    UiText.t(dialogContext, 'Batal'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
              if (!_e2ee)
                SizedBox(
                  height: 36,
                  child: FilledButton(
                    style: _buttonStyle(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () {
                      final p = passphrase.text;
                      final r = repeat.text;
                      String? error;
                      if (p.length < 4) {
                        error = UiText.t(
                          dialogContext,
                          'Kode rahasia minimal 4 karakter.',
                        );
                      } else if (p != r) {
                        error = UiText.t(
                          dialogContext,
                          'Kode rahasia tidak sama.',
                        );
                      }
                      if (error != null) {
                        setDialogState(() => errorText = error);
                        return;
                      }
                      Navigator.of(dialogContext).pop(true);
                    },
                    child: Text(
                      UiText.t(dialogContext, 'Aktifkan'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
    final enteredPassphrase = passphrase.text;
    passphrase.dispose();
    repeat.dispose();
    if (enable == null) return;
    if (enable == 'recovery') {
      await _showRecoveryKeyDialog();
      return;
    }
    if (enable == 'restore') {
      await _restoreFromRecovery();
      return;
    }
    if (enable == true) {
      await E2eeService.setPassphrase(_conversationId, enteredPassphrase);
      await _syncE2eeBackup(silent: true);
      if (mounted) {
        setState(() {
          _e2ee = true;
          _hasRemoteE2eeBackup = true;
        });
        showAppToast(context, UiText.t(
                context,
                'Mode rahasia aktif. Kedua pihak harus memakai kode rahasia yang sama.',
              ),);
      }
      await _showRecoveryKeyDialog();
    } else {
      await E2eeService.disable(_conversationId);
      if (mounted) {
        setState(() => _e2ee = false);
        showAppToast(context, UiText.t(context, 'Mode rahasia dinonaktifkan.'));
      }
    }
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
    final outgoing = _e2ee
        ? (E2eeService.encrypt(_conversationId, text) ?? text)
        : text;
    setState(() => _sending = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/messages',
            {
              'type': 'text',
              'body': outgoing,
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
      final code = error is ApiException ? error.code : '';
      if (['network_error', 'timeout', 'tls_error', 'offline'].contains(code)) {
        _removePending(localId);
        final replyId = _replyTo?['message_id'] is int
            ? _replyTo!['message_id'] as int
            : null;
        await _queueOutgoing(text, replyId);
        if (mounted) {
          setState(() => _replyTo = null);
          showAppToast(context, UiText.t(
                  context,
                  'Tidak ada koneksi. Pesan akan dikirim saat online.',
                ),);
        }
      } else {
        _markPendingFailed(localId);
        if (mounted) showErrorSnack(context, error);
      }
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
    return ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16), leading: flipIcon
          ? Transform.flip(
              flipX: true,
              child: Icon(icon, size: 20, color: color),
            )
          : Icon(icon, size: 20, color: color), title: Text(
        label,
        style: TextStyle(fontSize: 13.5, color: color),
      ), onPressed: onTap);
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

  Widget _buildDisappearSheet(BuildContext sheetContext) {
    final scheme = _schemeOf(sheetContext);
    final media = MediaQuery.sizeOf(sheetContext);
    final wide = media.width > media.height && media.width >= 520;
    final options = [
      (0, FluentIcons.timer),
      (3600, FluentIcons.clock),
      (86400, FluentIcons.history),
      (604800, FluentIcons.calendar),
    ];

    Widget optionCard(int seconds, IconData icon, {bool compact = false}) {
      final selected = _disappearSeconds == seconds;
      final label = _disappearLabel(seconds);
      return HoverButton(
        onPressed: () => Navigator.of(sheetContext).pop(seconds),
        builder: (context, states) {
          final active = states.isHovered || states.isPressed;
          return Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.12)
                  : active
                      ? scheme.surfaceContainerHighest
                      : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.5)
                    : scheme.outlineVariant.withValues(alpha: 0.55),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: compact ? 26 : 30,
                  height: compact ? 26 : 30,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: compact ? 14 : 16,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 12.5 : 13.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
                Icon(
                  selected
                      ? FluentIcons.radio_btn_on
                      : FluentIcons.radio_btn_off,
                  size: 18,
                  color: selected
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ],
            ),
          );
        },
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.timer,
                  size: 17,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  UiText.t(sheetContext, 'Pesan sementara'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: _iconBtn(
                  tooltip: UiText.t(sheetContext, 'Tutup'),
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(FluentIcons.chrome_close),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (wide) ...[
            Row(
              children: [
                Expanded(child: optionCard(0, options[0].$2, compact: true)),
                const SizedBox(width: 6),
                Expanded(child: optionCard(3600, options[1].$2, compact: true)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: optionCard(86400, options[2].$2, compact: true)),
                const SizedBox(width: 6),
                Expanded(child: optionCard(604800, options[3].$2, compact: true)),
              ],
            ),
          ] else
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              optionCard(options[i].$1, options[i].$2),
            ],
        ],
      ),
    );
  }

  Future<void> _chooseDisappear() async {
    final selected = await showAppSheet(
      context: context,
      builder: (sheetContext) => _buildDisappearSheet(sheetContext),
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
    final scheme = _schemeOf(context);
    return Container(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          Icon(FluentIcons.timer, size: 14, color: scheme.onSurfaceVariant),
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
    final scheme = _schemeOf(context);
    await showAppSheet(context: context, isScrollControlled: true, builder: (sheetContext) => SafeArea(
        top: false,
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
                      Button(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await _unpinAllMessages();
                        },
                        child: Text(UiText.t(sheetContext, 'Lepas sematan')),
                      ),
                    ],
                  ),
                ),
                const Divider(size: 1),
                Expanded(
                  child: _pinnedMessages.isEmpty
                      ? const SizedBox.shrink()
                      : ListView.separated(
                          itemCount: _pinnedMessages.length,
                          separatorBuilder: (_, __) =>
                              const Divider(size: 1),
                          itemBuilder: (context, index) {
                            final item = _pinnedMessages[index];
                            final sender = '${item['sender_name'] ?? ''}';
                            final preview = messagePreview(item);
                            return ListTile(leading:
                                  Icon(FluentIcons.pinned, color: scheme.primary), title: Text(
                                sender.isNotEmpty
                                    ? '$sender: $preview'
                                    : preview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ), trailing: _iconBtn(tooltip: UiText.t(sheetContext, 'Lepas sematan'), icon: const Icon(FluentIcons.cancel, size: 18), onPressed: () async {
                                  final id = item['message_id'];
                                  if (id is! int) return;
                                  await _unpinMessage(id);
                                  if (sheetContext.mounted) {
                                    setSheetState(() {});
                                  }
                                }));
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ));
  }

  Widget _pinnedBanner(BuildContext context) {
    if (_pinnedMessages.isEmpty) return const SizedBox.shrink();
    final scheme = _schemeOf(context);
    final m = _pinnedMessages.first;
    final sender = '${m['sender_name'] ?? ''}';
    final preview = messagePreview(m);
    final count = _pinnedMessages.length;
    return _Surface(color: scheme.surfaceContainerHigh, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _showPinnedList, child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              Icon(FluentIcons.pinned, size: 16, color: scheme.primary),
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
              _iconBtn(tooltip: UiText.t(context, 'Lepas sematan'), visualDensity: VisualDensity.compact, onPressed: _unpinAllMessages, icon: const Icon(FluentIcons.cancel, size: 18)),
            ],
          ),
        )));
  }

  Future<void> _showMessageMenu(Map<String, dynamic> message) async {
    final mine =
        message['sender_user_id'] == context.read<AuthStore>().user?['user_id'];
    final canCopy = '${message['type']}' == 'text' &&
        '${message['body'] ?? ''}'.isNotEmpty &&
        message['deleted_at'] == null;
    final reactions = const ['❤️', '👍', '😂', '😮', '😢', '🙏'];
    final type = '${message['type']}';
    final body = '${message['body'] ?? ''}';
    final canEdit = mine &&
        type == 'text' &&
        !body.startsWith('sticker:') &&
        message['deleted_at'] == null &&
        message['message_id'] is int &&
        (message['message_id'] as int) > 0;
    final canRemoveMedia = mine &&
        ['image', 'file', 'audio'].contains(type) &&
        message['media_id'] != null &&
        message['deleted_at'] == null &&
        message['message_id'] is int &&
        (message['message_id'] as int) > 0;
    final canTranslate = type == 'text' &&
        message['deleted_at'] == null &&
        !body.startsWith('e2ee:v1:') &&
        message['message_id'] is int &&
        (message['message_id'] as int) > 0;
    final canClosePoll = mine &&
        type == 'poll' &&
        message['poll'] is Map &&
        (message['poll'] as Map)['closed'] != true &&
        message['deleted_at'] == null &&
        message['message_id'] is int &&
        (message['message_id'] as int) > 0;
    final action = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReactionPickerRow(
              emojis: reactions,
              selected: '${message['my_reaction'] ?? ''}',
              onSelected: (emoji) =>
                  Navigator.of(sheetContext).pop('react:$emoji'),
            ),
            if (message['deleted_at'] == null)
              _menuTile(
                sheetContext,
                icon: FluentIcons.reply,
                label: UiText.t(sheetContext, 'Balas'),
                onTap: () => Navigator.of(sheetContext).pop('reply'),
              ),
            if (message['deleted_at'] == null)
              _menuTile(
                sheetContext,
                icon: FluentIcons.reply,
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
                    ? FluentIcons.pinned
                    : FluentIcons.pin,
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
                icon: FluentIcons.copy,
                label: UiText.t(sheetContext, 'Salin pesan'),
                onTap: () => Navigator.of(sheetContext).pop('copy'),
              ),
            if (canTranslate)
              _menuTile(
                sheetContext,
                icon: FluentIcons.translate,
                label: UiText.t(sheetContext, 'Terjemahkan'),
                onTap: () => Navigator.of(sheetContext).pop('translate'),
              ),
            if (canEdit)
              _menuTile(
                sheetContext,
                icon: FluentIcons.edit,
                label: UiText.t(sheetContext, 'Edit pesan'),
                onTap: () => Navigator.of(sheetContext).pop('edit'),
              ),
            if (canRemoveMedia)
              _menuTile(
                sheetContext,
                icon: FluentIcons.hide,
                label: UiText.t(sheetContext, 'Hapus media'),
                onTap: () => Navigator.of(sheetContext).pop('remove_media'),
              ),
            if (canClosePoll)
              _menuTile(
                sheetContext,
                icon: FluentIcons.lock,
                label: UiText.t(sheetContext, 'Tutup poll'),
                onTap: () => Navigator.of(sheetContext).pop('close_poll'),
              ),
            if (mine)
              _menuTile(
                sheetContext,
                icon: FluentIcons.delete,
                label: UiText.t(sheetContext, 'Hapus pesan'),
                color: _schemeOf(sheetContext).error,
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ));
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
        showAppToast(context, UiText.t(context, 'Pesan disalin.'));
      }
      return;
    }
    if (action == 'translate') {
      await _translateMessage(message);
      return;
    }
    if (action == 'edit') {
      await _editMessage(message);
      return;
    }
    if (action == 'remove_media') {
      await _removeMessageMedia(message);
      return;
    }
    if (action == 'close_poll') {
      await _closePoll(message);
      return;
    }
    if (action != 'delete') return;
    final scope = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
              icon: FluentIcons.contact,
              label: UiText.t(sheetContext, 'Hapus untuk saya'),
              onTap: () => Navigator.of(sheetContext).pop('me'),
            ),
            _menuTile(
              sheetContext,
              icon: FluentIcons.delete,
              label: UiText.t(sheetContext, 'Hapus untuk semua'),
              color: _schemeOf(sheetContext).error,
              onTap: () => Navigator.of(sheetContext).pop('all'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ));
    if (scope == null || !mounted) return;
    await _deleteMessage(message, forEveryone: scope == 'all');
  }

  Future<void> _translateMessage(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id is! int) return;
    final lang = Localizations.localeOf(context).languageCode;
    await showAppDialog(context: context, builder: (dialogContext) {
        final scheme = _schemeOf(dialogContext);
        return AppAlertDialog(title: Row(
            children: [
              const Icon(FluentIcons.translate, size: 20),
              const SizedBox(width: 8),
              Text(UiText.t(dialogContext, 'Terjemahan')),
            ],
          ), content: FutureBuilder<Map<String, dynamic>>(
            future: context.read<AuthStore>().api.post(
                  'messages/$id/translate',
                  {'lang': lang},
                ),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: ProgressRing()),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  UiText.t(dialogContext, 'Terjemahan tidak tersedia saat ini.'),
                  style: TextStyle(color: scheme.error),
                );
              }
              final translation =
                  '${(snapshot.data ?? const {})['translation'] ?? ''}';
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    translation,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Button(onPressed: () {
                        Clipboard.setData(ClipboardData(text: translation));
                        Navigator.of(dialogContext).pop();
                      }, child: _btnChild(const Icon(FluentIcons.copy, size: 16), Text(UiText.t(dialogContext, 'Salin pesan')))),
                  ),
                ],
              );
            },
          ), actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ]);
      });
  }

  Future<void> _editMessage(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id is! int) return;
    final controller = TextEditingController(text: '${message['body'] ?? ''}');
    final text = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(title: Text(UiText.t(dialogContext, 'Edit pesan')), content: TextBox(controller: controller, autofocus: true, maxLines: 4, placeholder: UiText.t(dialogContext, 'Tulis pesan…')), actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ]));
    controller.dispose();
    if (text == null || text.isEmpty || !mounted) return;
    try {
      final editBody = (_e2ee ||
              E2eeService.isEncrypted('${message['body']}'))
          ? (E2eeService.encrypt(_conversationId, text) ?? text)
          : text;
      final data = await context.read<AuthStore>().api.patch(
            'messages/$id',
            {'body': editBody},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      if (data['message'] is Map) {
        _upsert(
          Map<String, dynamic>.from(data['message'] as Map),
          playSound: false,
        );
      }
      showAppToast(context, UiText.t(context, 'Pesan diperbarui.'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _removeMessageMedia(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id is! int) return;
    final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(title: Text(UiText.t(dialogContext, 'Hapus media')), content: Text(
          UiText.t(dialogContext, 'Media akan dihapus dari pesan ini.'),
        ), actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ]));
    if (ok != true || !mounted) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'messages/$id/remove-media',
            const {},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      if (data['message'] is Map) {
        _upsert(
          Map<String, dynamic>.from(data['message'] as Map),
          playSound: false,
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _closePoll(Map<String, dynamic> message) async {
    final id = message['message_id'];
    if (id is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'messages/$id/poll/close',
            const {},
            _sendAccountId?.toString(),
          );
      if (!mounted) return;
      final poll = data['poll'];
      if (poll is Map) {
        setState(() {
          final index =
              _messages.indexWhere((item) => item['message_id'] == id);
          if (index >= 0) {
            _messages[index]['poll'] = Map<String, dynamic>.from(poll);
          }
        });
        final index = _messages.indexWhere((item) => item['message_id'] == id);
        if (index >= 0) ChatCache.upsert(_conversationId, _messages[index]);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendCodeBlock() async {
    final data = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const CodeComposerSheet(),
    );
    if (data == null || !mounted) return;
    final language = '${data['language'] ?? ''}'.trim();
    final code = '${data['code'] ?? ''}'.trim();
    if (code.isEmpty) return;
    _message.text = '```' '$language\n$code\n' '```';
    await _send();
  }

  Future<void> _sendGif() async {
    final selected = await showAppSheet<_GifPickResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _GifPickerSheet(),
    );
    if (selected == null || !mounted) return;
    final local = selected.local;
    if (local != null) {
      Uint8List? bytes;
      if (local.bytesBase64 != null) {
        try {
          bytes = base64Decode(local.bytesBase64!);
        } catch (_) {}
      }
      await _sendAttachment(
        path: local.path ?? '',
        name: local.name,
        type: 'image',
        bytes: bytes,
      );
      return;
    }
    final url = selected.url;
    if (url == null || url.isEmpty) return;
    _message.text = 'gif:$url';
    await _send();
  }

  Future<void> _sendSticker() async {
    const stickers = [
      '😀', '😂', '🥰', '😍', '😎', '🤔', '😢', '😡', '👍', '👏', '🙏', '💪',
      '❤️', '🔥', '🎉', '✨', '👍🏻', '🤝', '👌', '🙌', '😴', '🤩', '😇', '🤗',
      '😜', '🤪', '🥳', '😭', '🥺', '😤', '💯', '✅', '❌', '⚡', '🌟', '💬',
    ];
    final sticker = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: GridView.count(
            shrinkWrap: true,
            crossAxisCount: 6,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (final emoji in stickers)
                GestureDetector(onTap: () => Navigator.of(sheetContext).pop(emoji), child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 28)),
                  )),
            ],
          ),
        ),
      ));
    if (sticker == null || !mounted) return;
    _message.text = 'sticker:$sticker';
    await _send();
  }

  Future<void> _forwardMessage(Map<String, dynamic> message) async {
    if (E2eeService.isEncrypted('${message['body']}')) {
      showErrorSnack(
        context,
        UiText.t(context, 'Pesan terenkripsi tidak dapat diteruskan.'),
      );
      return;
    }
    final target = await showAppSheet(context: context, isScrollControlled: true, builder: (_) => const ForwardSheet());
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
        showAppToast(context, UiText.t(context, 'Pesan diteruskan.'));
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
      FluentPageRoute<void>(
        builder: (_) => AppScaffold(appBar: AppBar(leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(AppLocalizations.of(context).settingsTitle)), body: const SettingsScreen(highlightRealtimeLocation: true)),
      ),
    );
    if (mounted) _loadLiveLocations();
  }

  Future<void> _showRealtimeRequired() async {
    final l10n = AppLocalizations.of(context);
    final go = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.liveLocation),
        content: Text(l10n.liveNeedsRealtime),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.openSettings),
          ),
        ],
      ));
    if (go == true) await _openRealtimeSettings();
  }

  Widget _buildLocationSheet(
    BuildContext sheetContext,
    AppLocalizations l10n,
    bool realtimeOn,
  ) {
    final scheme = _schemeOf(sheetContext);
    final theme = FluentTheme.of(sheetContext);
    final dark = theme.brightness == Brightness.dark;
    final media = MediaQuery.sizeOf(sheetContext);
    final wide = media.width > media.height && media.width >= 520;
    final warning = warningTone(sheetContext);

    Widget option({
      required IconData icon,
      required String title,
      required String subtitle,
      required String value,
      required Color accent,
      bool enabled = true,
    }) {
      return HoverButton(
        onPressed: enabled
            ? () => Navigator.of(sheetContext).pop(value)
            : null,
        builder: (context, states) {
          final hovered =
              enabled && (states.isHovered || states.isPressed);
          final fg = enabled
              ? scheme.onSurface
              : scheme.onSurfaceVariant.withValues(alpha: 0.55);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: hovered
                  ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
                  : scheme.surfaceContainerLow.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.65),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? 0.24 : 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: enabled
                        ? accent
                        : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.25,
                          color: enabled
                              ? scheme.onSurfaceVariant
                              : scheme.onSurfaceVariant
                                  .withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: Icon(
                      FluentIcons.chevron_right,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    Widget warningCard() {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: warning.bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: warning.border),
        ),
        child: Row(
          children: [
            Icon(FluentIcons.info, size: 17, color: warning.icon),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.liveNeedsRealtime,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: warning.title,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 34,
              child: Button(
                style: _buttonStyle(
                  foregroundColor: warning.icon,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                ),
                onPressed: () =>
                    Navigator.of(sheetContext).pop('settings'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.settings, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      l10n.openSettings,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final currentOption = option(
      icon: FluentIcons.location,
      title: l10n.currentLocation,
      subtitle: l10n.sendCurrentLocationBody,
      value: 'current',
      accent: scheme.primary,
    );
    final liveOneOption = option(
      icon: FluentIcons.clock,
      title: l10n.shareLiveOneHour,
      subtitle: l10n.liveLocation,
      value: 'live1',
      accent: context.sekitar.success,
      enabled: realtimeOn,
    );
    final liveEightOption = option(
      icon: FluentIcons.history,
      title: l10n.shareLiveEightHours,
      subtitle: l10n.liveLocation,
      value: 'live8',
      accent: context.sekitar.info,
      enabled: realtimeOn,
    );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: dark ? 0.24 : 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.location,
                      size: 17,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    l10n.location,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: currentOption),
                  const SizedBox(width: 8),
                  Expanded(child: liveOneOption),
                  const SizedBox(width: 8),
                  Expanded(child: liveEightOption),
                ],
              )
            else ...[
              currentOption,
              const SizedBox(height: 6),
              liveOneOption,
              const SizedBox(height: 6),
              liveEightOption,
            ],
            if (!realtimeOn) ...[
              const SizedBox(height: 10),
              warningCard(),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showLocationSheet() async {
    final l10n = AppLocalizations.of(context);
    final auth = context.read<AuthStore>();
    final realtimeOn = auth.backgroundLocation && auth.locationConsent;
    final choice = await showAppSheet(
      context: context,
      builder: (sheetContext) =>
          _buildLocationSheet(sheetContext, l10n, realtimeOn),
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
        showAppToast(context, l10n.locationShared);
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
        showAppToast(context, l10n.locationShared);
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
      FluentPageRoute<void>(
        builder: (_) => GroupMapScreen(
          conversationId: _conversationId,
          title: title,
        ),
      ),
    );
    if (mounted) _loadLiveLocations();
  }

  Widget _buildLocationPreview(
    BuildContext sheetContext, {
    required String label,
    required double lat,
    required double lng,
    required bool mine,
    required LatLng point,
  }) {
    final scheme = _schemeOf(sheetContext);
    final media = MediaQuery.sizeOf(sheetContext);
    final wide = media.width > media.height && media.width >= 520;
    final mapHeight = wide
        ? (media.height * 0.5).clamp(170.0, 220.0)
        : (media.height * 0.28).clamp(180.0, 250.0);

    final map = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        children: [
          SizedBox(
            height: mapHeight,
            width: double.infinity,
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
                      width: 42,
                      height: 42,
                      alignment: Alignment.topCenter,
                      child: Icon(
                        FluentIcons.location,
                        size: 42,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                FluentIcons.location,
                size: 18,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 26),
          child: Text(
            '$lat, $lng',
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        if (!mine) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            width: wide ? null : double.infinity,
            child: FilledButton(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _directionsToLocation(label, lat, lng);
              },
              child: _btnChild(
                const Icon(FluentIcons.map_directions, size: 16),
                Text(AppLocalizations.of(sheetContext).directions),
              ),
            ),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: map),
                const SizedBox(width: 14),
                SizedBox(
                  width: 210,
                  height: mapHeight,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: info,
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                map,
                const SizedBox(height: 10),
                info,
              ],
            ),
    );
  }

  void _showLocationPreview(Map location, bool mine) {
    final lat = (location['lat'] as num?)?.toDouble();
    final lng = (location['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final point = LatLng(lat, lng);
    final label = _localizedLocationLabel(context, location);
    showAppSheet(
      context: context,
      builder: (sheetContext) => _buildLocationPreview(
        sheetContext,
        label: label,
        lat: lat,
        lng: lng,
        mine: mine,
        point: point,
      ),
    );
  }

  void _directionsFromLocation(Map location) {
    final lat = (location['lat'] as num?)?.toDouble();
    final lng = (location['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final label = _localizedLocationLabel(context, location);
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
      final replace = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ));
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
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
    final media = MediaQuery.sizeOf(context);
    final landscapeSheet = media.width > media.height;
    final result = await showAppSheet(context: context, isScrollControlled: true, safeArea: false, builder: (_) => DraggableScrollableSheet(
        expand: false,
        controller: draggable,
        initialChildSize: landscapeSheet ? 0.92 : 0.42,
        minChildSize: 0.3,
        maxChildSize: 0.94,
        builder: (context, controller) => AttachmentSheet(
          scrollController: controller,
          sheetSize: sheetSize,
          sheetController: draggable,
        ),
      ));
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
    } else if (action == 'web_photos') {
      await _sendWebPhotos();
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
    } else if (action == 'code') {
      await _sendCodeBlock();
    } else if (action == 'sticker') {
      await _sendSticker();
    } else if (action == 'gif') {
      await _sendGif();
    }
  }

  Future<void> _sendWebPhotos() async {
    if (_sending) return;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked.isEmpty || !mounted) return;
    for (final file in picked) {
      if (!mounted) return;
      await _sendAttachment(
        path: file.path,
        name: file.name,
        type: 'image',
      );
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
    final selected = await showAppSheet<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ContactPickerSheet(contacts: contacts),
    );
    if (selected == null || !mounted) return;
    _message.text =
        '👤 ${selected['display_name'] ?? ''}\n@${selected['handle'] ?? ''}';
    await _send();
  }

  Future<void> _createPoll() async {
    final data = await Navigator.of(context).push<Map<String, dynamic>>(
      FluentPageRoute(builder: (_) => const CreatePollScreen()),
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
              'anonymous': data['anonymous'] == true,
              if (data['closes_at'] != null) 'closes_at': data['closes_at'],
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
    Uint8List? bytes,
  }) async {
    List<int>? webBytes;
    if (kIsWeb) {
      try {
        webBytes = bytes ?? await XFile(path).readAsBytes();
      } catch (_) {}
    }
    Uint8List? localImageBytes;
    if (type == 'image') {
      try {
        localImageBytes = Uint8List.fromList(
          webBytes ?? await XFile(path).readAsBytes(),
        );
      } catch (_) {}
    }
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
      final encryptMedia =
          _e2ee && (type == 'image' || type == 'file');
      Map<String, dynamic> media;
      String messageBody = name;
      if (encryptMedia) {
        final plain = await XFile(path).readAsBytes();
        final encrypted = E2eeService.encryptBytes(_conversationId, plain);
        if (encrypted == null) {
          throw Exception(UiText.t(context, 'Kunci rahasia diperlukan untuk membuka media ini.'));
        }
        media = await api.uploadBytes(
          'media',
          bytes: encrypted,
          filename: name,
          purpose: 'chat',
        );
        messageBody = '${E2eeService.mediaPrefix}$name';
      } else if (webBytes != null) {
        media = await api.uploadBytes(
          'media',
          bytes: webBytes,
          filename: name,
          purpose: 'chat',
        );
      } else {
        media = await api.uploadFile(
          'media',
          filePath: path,
          purpose: 'chat',
        );
      }
      final payload = media['media'];
      if (payload is! Map || payload['media_id'] is! int) {
        throw Exception(uploadFailed);
      }
      if (type == 'image' && localImageBytes != null) {
        final mediaUrl =
            AppConfig.absoluteUrl('/api/v1/media/${payload['media_id']}');
        final userId =
            context.read<AuthStore>().user?['user_id'] as int? ?? 0;
        unawaited(AppNetworkImage.preload(
          mediaUrl,
          localImageBytes,
          userId: userId,
        ));
      }
      final data = await api.post(
        'conversations/$_conversationId/messages',
        {
          'type': type,
          'media_id': payload['media_id'],
          'body': messageBody,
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
    if (_showScrollDown && mounted) {
      setState(() => _showScrollDown = false);
    }
    if (force) {
      _userInteracted = false;
      _autoStickBottom = true;
    }
    _scrollAttempt(force: force, animate: animate, attempt: 0);
  }

  void _jumpToBottom() {
    if (_showScrollDown && mounted) {
      setState(() => _showScrollDown = false);
    }
    _userInteracted = false;
    _autoStickBottom = true;
    _scrollToBottom(force: true);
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
    if (_scroll.hasClients) {
      _autoStickBottom = _nearBottom;
      final showDown =
          _scroll.position.maxScrollExtent - _scroll.position.pixels > 24;
      if (showDown != _showScrollDown && mounted) {
        setState(() => _showScrollDown = showDown);
      }
    }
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
    final accountId = peer is Map ? peer['account_id'] : null;
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      final contacts = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const <Map>[];
      final byHandle = <String, Map<String, dynamic>>{};
      for (final item in contacts) {
        final raw = item['account'] is Map
            ? Map<String, dynamic>.from(item['account'] as Map)
            : Map<String, dynamic>.from(item);
        final handle = '${raw['handle'] ?? ''}'.trim().toLowerCase();
        if (handle.isEmpty) continue;
        byHandle[handle] = raw;
      }
      final isContact = accountId is int &&
          contacts.any((item) => item['account_id'] == accountId);
      if (!mounted) return;
      setState(() {
        _contactAccountsByHandle
          ..clear()
          ..addAll(byHandle);
        if (accountId is int) {
          _peerAccountId = accountId;
          _peerIsContact = isContact;
        }
      });
    } catch (_) {
      // Contact state is best-effort.
    }
  }

  Future<void> _resolveContactHandle(String handle) async {
    final key = handle.trim().toLowerCase();
    if (key.isEmpty) return;
    if (_contactAccountsByHandle.containsKey(key) ||
        _resolvedAccountsByHandle.containsKey(key) ||
        _lookupContactPending.contains(key)) {
      return;
    }
    _lookupContactPending.add(key);
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/lookup',
            query: {'handle': key},
          );
      final account = data is Map && data['account'] is Map
          ? Map<String, dynamic>.from(data['account'] as Map)
          : null;
      if (!mounted) return;
      if (account != null) {
        setState(() => _resolvedAccountsByHandle[key] = account);
      }
    } catch (_) {
      // Unknown/deleted accounts keep the fallback initials card.
    } finally {
      _lookupContactPending.remove(key);
    }
  }

  Future<void> _addContactByHandle(
    String handle,
    Map<String, dynamic> account,
  ) async {
    final key = handle.trim().toLowerCase();
    final accountId = account['account_id'];
    if (key.isEmpty ||
        accountId is! int ||
        _addingContactHandles.contains(key)) {
      return;
    }
    setState(() => _addingContactHandles.add(key));
    try {
      await context.read<AuthStore>().api.post('contacts', {
        'account_id': accountId,
      });
      if (!mounted) return;
      setState(() {
        _contactAccountsByHandle[key] = account;
        _addingContactHandles.remove(key);
        if (_peerAccountId == accountId) _peerIsContact = true;
      });
      showAppToast(context, UiText.t(context, 'Kontak ditambahkan.'));
    } catch (error) {
      if (mounted) {
        setState(() => _addingContactHandles.remove(key));
        showErrorSnack(context, error);
      }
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
      showAppToast(context, UiText.t(context, 'Kontak ditambahkan.'));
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
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Bersihkan semua pesan?')),
        content: Text(
          UiText.t(
            dialogContext,
            'Pesan akan disembunyikan dari tampilan Anda saja. '
            'Anggota lain tidak terpengaruh.',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Bersihkan')),
          ),
        ],
      ));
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
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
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
          Button(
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
      ));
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

  ({String value, IconData icon, String label}) _menuItem(
    String value,
    IconData icon,
    String label,
  ) {
    return (value: value, icon: icon, label: label);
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
    final scheme = _schemeOf(context);
    final hasResults = _visibleMessages.isNotEmpty;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: TextBox(controller: _chatSearch, autofocus: true, onChanged: (value) => setState(() => _chatSearchQuery = value), style: const TextStyle(fontSize: 13.5), placeholder: UiText.t(context, 'Cari dalam percakapan…'), prefix: const Padding(padding: EdgeInsetsDirectional.only(start: 10), child: Icon(FluentIcons.search, size: 18))),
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
          _iconBtn(tooltip: UiText.t(context, 'Tutup'), onPressed: _closeChatSearch, icon: const Icon(FluentIcons.cancel, size: 20)),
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

    await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final tab = _galleryTab;
          final scheme = _schemeOf(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final wide = media.width > media.height && media.width >= 520;
          final sheetWidth = media.width < 620 ? media.width : 620.0;
          final columns = wide ? 5 : 3;
          final gridTile =
              (sheetWidth - 16 - (columns - 1) * 4) / columns;
          final imageRows = images.isEmpty
              ? 0
              : (images.length + columns - 1) ~/ columns;
          final contentHeight = switch (tab) {
            'file' => files.isEmpty ? 88.0 : files.length * 58.0,
            'audio' => audios.isEmpty ? 88.0 : audios.length * 76.0,
            _ => images.isEmpty
                ? 88.0
                : imageRows * gridTile + (imageRows - 1) * 4 + 14,
          };
          final maxHeight = media.height * (wide ? 0.84 : 0.68);
          final sheetHeight = (94.0 + contentHeight).clamp(150.0, maxHeight);

          final total = images.length + files.length + audios.length;
          final tabs = [
            ('photo', 'Foto', images.length, FluentIcons.photo),
            ('file', 'File', files.length, FluentIcons.document),
            ('audio', 'Audio', audios.length, FluentIcons.equalizer),
          ];

          Widget empty() => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      FluentIcons.folder,
                      size: 26,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      UiText.t(sheetContext, 'Belum ada media.'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );

          Widget content() {
            switch (tab) {
              case 'file':
                if (files.isEmpty) return empty();
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                  itemCount: files.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final file = files[index];
                    final mediaId = file['media_id'] as int;
                    final name = '${file['body'] ?? ''}'.trim();
                    return HoverButton(
                      onPressed: () => openChatMedia(
                        context,
                        mediaId,
                        token,
                        filename: name.isEmpty ? null : name,
                      ),
                      builder: (context, states) {
                        final active =
                            states.isHovered || states.isPressed;
                        return Container(
                          height: 54,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: active
                                ? scheme.surfaceContainerHighest
                                : scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: scheme.outlineVariant
                                  .withValues(alpha: 0.55),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color:
                                      scheme.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Icon(
                                  FluentIcons.document,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name.isEmpty
                                          ? UiText.t(context, 'File')
                                          : name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    Text(
                                      timeAgoShort(file['created_at']),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                FluentIcons.chevron_right,
                                size: 15,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              case 'audio':
                if (audios.isEmpty) return empty();
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                  itemCount: audios.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final audio = audios[index];
                    return Container(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              scheme.outlineVariant.withValues(alpha: 0.55),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              FluentIcons.equalizer,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  timeAgoShort(audio['created_at']),
                                  style: TextStyle(
                                    fontSize: 11,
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
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: images.length,
                  itemBuilder: (context, index) {
                    final mediaId = images[index]['media_id'] as int;
                    final url = AppConfig.absoluteUrl('/api/v1/media/$mediaId');
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        showPhotoViewer(context, url: url, headers: headers);
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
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

          return SizedBox(
            height: sheetHeight,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          UiText.t(sheetContext, 'Galeri media'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$total',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: _iconBtn(
                          tooltip: UiText.t(sheetContext, 'Tutup'),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(FluentIcons.chrome_close),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 34,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        for (final entry in tabs) ...[
                          ToggleButton(
                            checked: tab == entry.$1,
                            onChanged: (_) {
                              _galleryTab = entry.$1;
                              setSheetState(() {});
                            },
                            style: ToggleButtonThemeData(
                              checkedButtonStyle: _buttonStyle(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: BorderSide(color: scheme.primary),
                                ),
                              ),
                              uncheckedButtonStyle: _buttonStyle(
                                backgroundColor:
                                    scheme.surfaceContainerLow
                                        .withValues(alpha: 0.55),
                                foregroundColor: scheme.onSurfaceVariant,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: BorderSide(
                                    color: scheme.outlineVariant
                                        .withValues(alpha: 0.75),
                                  ),
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  entry.$4,
                                  size: 14,
                                  color: tab == entry.$1
                                      ? scheme.onPrimary
                                      : scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${UiText.t(sheetContext, entry.$2)} ${entry.$3}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: tab == entry.$1
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: tab == entry.$1
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(child: SafeArea(top: false, child: content())),
              ],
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
      case 'schedule_call':
        await _openScheduleCall();
      case 'disappear':
        await _chooseDisappear();
      case 'e2ee':
        await _configureE2ee();
      case 'schedule':
        await _openScheduled();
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
        callerAccountId: _sendAccountId,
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
        FluentPageRoute<void>(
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

  Future<void> _loadCallSchedules() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/$_conversationId/call-schedules',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _callSchedules = rows);
    } catch (_) {}
  }

  Future<void> _openScheduleCall() async {
    final title = TextEditingController(
      text: UiText.t(context, 'Panggilan grup'),
    );
    var when = DateTime.now().add(const Duration(hours: 1));
    final saved = await showAppDialog(context: context, builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(title: Text(UiText.t(dialogContext, 'Jadwalkan panggilan grup')), content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(dialogContext, 'Judul panggilan'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: title, maxLength: 120)]),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () async {
                          final now = DateTime.now();
                          final picked = await _showFluentDatePicker(
                            context: dialogContext,
                            initialDate: when,
                            firstDate: DateTime(now.year, now.month, now.day),
                            lastDate: now.add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              when = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                                when.hour,
                                when.minute,
                              );
                            });
                          }
                        }, child: _btnChild(const Icon(FluentIcons.calendar, size: 17), Text(
                          '${when.day.toString().padLeft(2, '0')}/'
                          '${when.month.toString().padLeft(2, '0')}/'
                          '${when.year}',
                          style: const TextStyle(fontSize: 12),
                        ))),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(onPressed: () async {
                        final picked = await _showFluentTimePicker(
                          context: dialogContext,
                          initialTime: _TimeValue.fromDateTime(when),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            when = DateTime(
                              when.year,
                              when.month,
                              when.day,
                              picked.hour,
                              picked.minute,
                            );
                          });
                        }
                      }, child: _btnChild(const Icon(FluentIcons.clock, size: 17), Text(
                        _TimeValue.fromDateTime(when).format(dialogContext),
                        style: const TextStyle(fontSize: 12),
                      ))),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    UiText.t(
                      dialogContext,
                      'Semua anggota grup akan mendapat pengingat sebelum panggilan dimulai.',
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: _schemeOf(dialogContext).onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ), actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ]),
      ));
    final value = title.text.trim();
    title.dispose();
    if (saved != true || !mounted) return;
    if (!when.isAfter(DateTime.now())) {
      showErrorSnack(
        context,
        UiText.t(context, 'Waktu panggilan harus di masa depan.'),
      );
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
            'conversations/$_conversationId/call-schedules/create',
            {
              'title': value.isEmpty ? UiText.t(context, 'Panggilan grup') : value,
              'scheduled_at': when.toUtc().toIso8601String(),
            },
          );
      await _loadCallSchedules();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Panggilan dijadwalkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _cancelCallSchedule(Map<String, dynamic> schedule) async {
    try {
      await context.read<AuthStore>().api.delete(
            'call-schedules/${schedule['schedule_id']}',
          );
      await _loadCallSchedules();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Jadwal panggilan dibatalkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _callScheduleStrip(BuildContext context) {
    if (_callSchedules.isEmpty || widget.conversation['type'] != 'group') {
      return const SizedBox.shrink();
    }
    final scheme = _schemeOf(context);
    return Column(
      children: [
        for (final schedule in _callSchedules) Builder(
          builder: (context) {
            final at = DateTime.tryParse('${schedule['scheduled_at'] ?? ''}')?.toLocal();
            final due = at != null && !at.isAfter(DateTime.now());
            final timeLabel = at == null
                ? ''
                : '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')} '
                    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
            return _Surface(color: scheme.tertiaryContainer, child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      FluentIcons.event,
                      size: 18,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${schedule['title'] ?? ''} · $timeLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                          Text(
                            '${schedule['creator_name'] ?? ''} · ${UiText.t(context, due ? 'Sudah waktunya' : 'Panggilan terjadwal')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onTertiaryContainer.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Button(
                      style: _buttonStyle(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => _startGroupCall('video'),
                      child: Text(
                        UiText.t(context, 'Mulai'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (schedule['is_mine'] == true)
                      _iconBtn(tooltip: UiText.t(context, 'Batalkan jadwal'), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32), onPressed: () => _cancelCallSchedule(schedule), icon: Icon(
                          FluentIcons.cancel,
                          size: 17,
                          color: scheme.onTertiaryContainer,
                        )),
                  ],
                ),
              ));
          },
        ),
      ],
    );
  }

  Future<void> _startGroupCall(String kind) async {
    try {
      await CallService.instance.startGroupCall(
        _conversationId,
        kind: kind,
        callerAccountId: _sendAccountId,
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
        FluentPageRoute<Object?>(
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
      FluentPageRoute<void>(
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
    timeline.sort((a, b) {
      final cmp = a.at.compareTo(b.at);
      return cmp != 0 ? cmp : a.seq.compareTo(b.seq);
    });
    final seenExpired = <String>{};
    timeline.removeWhere((item) {
      if (item.kind != 'message' || item.data is! Map<String, dynamic>) {
        return false;
      }
      final m = item.data as Map<String, dynamic>;
      if ('${m['type'] ?? ''}' != 'order_action') return false;
      final data = decodeOrderMessageBody(m['body']);
      if ('${data['action'] ?? ''}' != 'expired') return false;
      final key = '${data['kind'] ?? 'chat'}:${data['order_id'] ?? data['job_id'] ?? ''}';
      return !seenExpired.add(key);
    });
    dynamic lastOrderEventMessageId;
    for (final item in timeline) {
      if (item.kind != 'message' || item.data is! Map<String, dynamic>) {
        continue;
      }
      final m = item.data as Map<String, dynamic>;
      final type = '${m['type'] ?? ''}';
      if (type != 'order' && type != 'order_action') continue;
      final data = decodeOrderMessageBody(m['body']);
      if (type == 'order_action' && '${data['action'] ?? ''}' == 'expired') {
        continue;
      }
      lastOrderEventMessageId = m['message_id'];
    }
    final dayEntries =
        <DateTime, List<({DateTime at, int seq, String kind, Object data})>>{};
    for (final item in timeline) {
      final day = DateTime(item.at.year, item.at.month, item.at.day);
      dayEntries.putIfAbsent(day, () => []).add(item);
    }

    final scheme = _schemeOf(context);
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
                final entry = item.data;
                if (entry is List<Map<String, dynamic>>) {
                  return _ImageGridBubble(
                    key: ValueKey('img-${entry.first['message_id']}'),
                    messages: entry,
                    mine: entry.first['sender_user_id'] == myId,
                    conversationId: _conversationId,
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
                final mtype = '${message['type'] ?? 'text'}';
                if (mtype == 'order') {
                  final data = decodeOrderMessageBody(message['body']);
                  final live = _liveOrderForMessageBody(data);
                  if (live != null) {
                    final kind = '${data['kind'] ?? ''}';
                    final isBroadcast = kind == 'broadcast';
                    final isMarket = kind == 'market';
                    final provider = live['provider'] is Map
                        ? Map<String, dynamic>.from(live['provider'] as Map)
                        : const <String, dynamic>{};
                    final customer = live['customer'] is Map
                        ? Map<String, dynamic>.from(live['customer'] as Map)
                        : const <String, dynamic>{};
                    final order = isBroadcast
                        ? <String, dynamic>{
                            ...live,
                            'order_id': live['job_id'],
                            'code': '${data['code'] ?? live['code'] ?? ''}',
                            'driver_price': live['price'],
                            'requester_price': null,
                            'currency': live['currency'] ?? 'IDR',
                            'start': {
                              'lat': live['pickup_lat'],
                              'lng': live['pickup_lng'],
                              'label': live['pickup_label'] ??
                                  data['pickup_label'],
                            },
                            'end': {
                              'lat': live['drop_lat'],
                              'lng': live['drop_lng'],
                              'label':
                                  live['drop_label'] ?? data['drop_label'],
                            },
                          }
                        : isMarket
                            ? <String, dynamic>{
                                ...live,
                                'order_id': live['order_id'],
                                'code':
                                    '${data['code'] ?? live['code'] ?? ''}',
                                'driver_price': live['total'],
                                'requester_price': null,
                                'currency': live['currency'] ?? 'IDR',
                                'driver_account_id': provider['account_id'] ??
                                    live['provider_account_id'],
                                'requester_account_id':
                                    customer['account_id'] ??
                                        live['customer_account_id'],
                              }
                            : live;
                    final accounts = context.read<AuthStore>().accounts;
                    final driverId = order['driver_account_id'];
                    final isDriver = accounts.any(
                      (account) => account['account_id'] == driverId,
                    );
                    final startData = order['start'] is Map
                        ? Map<String, dynamic>.from(order['start'] as Map)
                        : const <String, dynamic>{};
                    final endData = order['end'] is Map
                        ? Map<String, dynamic>.from(order['end'] as Map)
                        : const <String, dynamic>{};
                    final start = '${startData['label'] ?? order['start_label'] ?? data['start_label'] ?? data['pickup_label'] ?? ''}'
                        .trim();
                    final end = '${endData['label'] ?? order['end_label'] ?? data['end_label'] ?? data['drop_label'] ?? ''}'
                        .trim();
                    final from = start.isEmpty
                        ? UiText.t(context, 'Titik awal')
                        : start;
                    final to =
                        end.isEmpty ? UiText.t(context, 'Tujuan') : end;
                    String systemText;
                    if (isMarket) {
                      final items = live['items'] is List
                          ? (live['items'] as List).whereType<Map>().toList()
                          : const <Map>[];
                      final summary = items.take(3).map((item) {
                        final qty = item['quantity'] ?? 1;
                        final name = '${item['name'] ?? ''}'.trim();
                        return '$qty× $name';
                      }).where((text) => text.trim() != '×').join(', ');
                      systemText = summary.isNotEmpty
                          ? summary
                          : UiText.t(context, 'Order');
                    } else {
                      systemText = isDriver
                          ? UiText.t(
                              context,
                              'Hey Kamu dapet Order Baru Dari {0} ke {1}',
                              [from, to],
                            )
                          : UiText.t(
                              context,
                              'Order baru dari {0} ke {1}',
                              [from, to],
                            );
                    }
                    String? courierText;
                    if (isMarket && live['courier'] is Map) {
                      final courier = Map<String, dynamic>.from(
                          live['courier'] as Map);
                      final courierName =
                          '${courier['driver_name'] ?? ''}'.trim();
                      final courierPlate =
                          '${courier['driver_plate'] ?? ''}'.trim();
                      if (courierName.isNotEmpty) {
                        final statusLabel = broadcastStatusLabel(context, {
                          'status': '${courier['status'] ?? ''}',
                          'kind': '${courier['kind'] ?? 'delivery'}',
                        });
                        courierText = [
                          '${UiText.t(context, 'Kurir')}: $courierName',
                          if (courierPlate.isNotEmpty) courierPlate,
                          if (statusLabel.isNotEmpty) statusLabel,
                        ].join(' · ');
                      }
                    }
                    String? statusLine;
                    if (isMarket) {
                      final statusRaw = '${live['status'] ?? ''}';
                      final paid = '${live['payment_status'] ?? ''}' == 'paid' ||
                          '${live['payment_record_status'] ?? ''}' == 'paid';
                      final pendingPay =
                          '${live['payment_record_status'] ?? ''}' == 'pending';
                      final statusLabel = UiText.t(
                        context,
                        switch (statusRaw) {
                          'pending' => 'Menunggu konfirmasi',
                          'accepted' => 'Diterima',
                          'in_progress' => 'Diproses',
                          'delivering' => 'Diantar',
                          'completed' => 'Selesai',
                          'cancelled' => 'Dibatalkan',
                          _ => 'Status',
                        },
                      );
                      final parts = <String>[statusLabel];
                      if (statusRaw != 'cancelled') {
                        if (paid) {
                          parts.add(UiText.t(context, 'Lunas'));
                        } else if (pendingPay) {
                          parts.add(UiText.t(context, 'Menunggu'));
                        } else {
                          parts.add(UiText.t(context, 'Belum dibayar'));
                        }
                      }
                      statusLine =
                          '${UiText.t(context, 'Status')}: ${parts.join(' · ')}';
                    }
                    final actionsPanel = message['message_id'] ==
                            lastOrderEventMessageId
                        ? _actionsForOrderMessage(context, data, live,
                            alignRight: mine)
                        : null;
                    return Padding(
                      key: ValueKey('order-${message['message_id']}'),
                      padding: const EdgeInsets.only(top: 4, bottom: 4),
                      child: _chatOrderCard(
                        context,
                        order: order,
                        systemText: systemText,
                        alignRight: mine,
                        timeText: chatMessageTime(message['created_at']),
                        orderCodeOverride:
                            '${data['code'] ?? order['code'] ?? ''}',
                        distanceM: (data['distance_m'] as num?)?.toInt() ??
                            (order['distance_m'] as num?)?.toInt(),
                        driverDistanceM:
                            (data['driver_distance_m'] as num?)?.toInt(),
                        courierText: courierText,
                        statusLine: statusLine,
                        actionsPanel: actionsPanel,
                      ),
                    );
                  }
                  final start = '${data['start_label'] ?? data['pickup_label'] ?? ''}'.trim();
                  final end = '${data['end_label'] ?? data['drop_label'] ?? ''}'.trim();
                  final fallbackCode = '${data['code'] ?? ''}'.trim();
                  return _OrderFallbackBubble(
                    message: message,
                    mine: mine,
                    text: start.isNotEmpty && end.isNotEmpty
                        ? UiText.t(
                            context,
                            'Hey Kamu dapet Order Baru Dari {0} ke {1}',
                            [start, end],
                          )
                        : [
                            if (fallbackCode.isNotEmpty)
                              fallbackCode
                            else
                              UiText.t(context, 'Order'),
                            formatMoney('${data['currency'] ?? 'IDR'}', (data['amount'] as num?) ?? 0),
                          ].join(' · '),
                  );
                }
                if (mtype == 'order_action') {
                  final data = decodeOrderMessageBody(message['body']);
                  final isSystem = data['system'] == true ||
                      '${data['action'] ?? ''}' == 'expired';
                  Widget? actionsPanel;
                  if (message['message_id'] == lastOrderEventMessageId) {
                    final live = _liveOrderForMessageBody(data);
                    if (live != null) {
                      actionsPanel = _actionsForOrderMessage(
                        context,
                        data,
                        live,
                        alignRight: mine,
                      );
                    }
                  }
                  return _OrderActionBubble(
                    key: ValueKey('order-action-${message['message_id']}'),
                    message: message,
                    mine: mine,
                    system: isSystem,
                    actionsPanel: actionsPanel,
                    text: orderActionText(
                      (text) => UiText.t(context, text),
                      data,
                    ),
                  );
                }
                if (mtype == 'call') {
                  return _CallBubble(
                    key: ValueKey('call-${message['message_id']}'),
                    message: message,
                    mine: mine,
                    data: decodeOrderMessageBody(message['body']),
                  );
                }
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
                  conversationId: _conversationId,
                  animate: id != null && _incomingIds.contains(id),
                  onLongPress:
                      canInteract ? () => _showMessageMenu(message) : null,
                  onReact: canInteract
                      ? (emoji) => _reactMessage(message, emoji)
                      : null,
                  onLocationTap: _showLocationPreview,
                  onLocationDirections: _directionsFromLocation,
                  onPollVote: _votePoll,
                  contactAccounts: _contactAccountsByHandle,
                  resolvedContacts: _resolvedAccountsByHandle,
                  addingContacts: _addingContactHandles,
                  onLookupContact: _resolveContactHandle,
                  onAddContact: _addContactByHandle,
                  searchQuery: _chatSearchActive ? _chatSearchQuery : null,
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
    String? systemText,
    bool alignRight = false,
    Widget? actionsPanel,
    String? timeText,
    String? orderCodeOverride,
    int? distanceM,
    int? driverDistanceM,
    String? courierText,
    String? statusLine,
  }) {
    final scheme = _schemeOf(context);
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
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final orderCode =
        (orderCodeOverride ?? '${order['code'] ?? ''}').trim();
    final green = dark ? context.sekitar.success : context.sekitar.successText;
    final bubbleText = systemText ??
        '${UiText.t(context, 'Order')} · ${price != null ? formatMoney(currency, price) : ''}';
    final initialOffer = requesterPrice != null && requesterPrice > 0
        ? requesterPrice
        : null;
    final metaParts = <String>[
      if (initialOffer != null)
        '${UiText.t(context, 'Penawaran awal')} ${formatMoney(currency, initialOffer)}',
      if (price != null && (initialOffer == null || price != initialOffer))
        formatMoney(currency, price),
      if (driver && driverDistanceM != null && driverDistanceM > 0)
        '${UiText.t(context, 'Jarak penjemputan')} ${formatDistance(driverDistanceM)}',
      if (distanceM != null && distanceM > 0)
        '${UiText.t(context, 'Jarak pengantaran')} ${formatDistance(distanceM)}',
    ];
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              margin: EdgeInsets.only(
                top: 4,
                bottom: 3,
                left: alignRight ? 28 : 0,
                right: alignRight ? 0 : 28,
              ),
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(alignRight ? 16 : 4),
                  bottomRight: Radius.circular(alignRight ? 4 : 16),
                ),
                border: Border.all(
                  color: scheme.tertiary.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (orderCode.isNotEmpty) ...[
                    Text(
                      orderCode,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    bubbleText,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                      color: scheme.onTertiaryContainer.withValues(alpha: 0.8),
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onTertiaryContainer.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  if (statusLine != null && statusLine.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      statusLine,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                  if (courierText != null && courierText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          FluentIcons.delivery_truck,
                          size: 14,
                          color: scheme.onTertiaryContainer,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            courierText,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: scheme.onTertiaryContainer
                                  .withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (timeText != null && timeText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        timeText,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onTertiaryContainer.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ],
                  if (status == 'disetujui' &&
                      '${order['payment_status'] ?? 'unpaid'}' == 'paid') ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(FluentIcons.completed, size: 14, color: green),
                        const SizedBox(width: 4),
                        Text(
                          UiText.t(context, 'Sudah dibayar'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: green,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (requester &&
                      status == 'disetujui' &&
                      driverPlate.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(FluentIcons.car,
                            size: 14, color: scheme.onTertiaryContainer),
                        const SizedBox(width: 4),
                        Text(
                          driverPlate,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (actionsPanel != null) actionsPanel,
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? _liveOrderForMessageBody(
      Map<String, dynamic> data) {
    if ('${data['kind'] ?? ''}' == 'broadcast') {
      final id = data['job_id'];
      for (final row in _broadcastJobs) {
        if (row['job_id'] == id) return row;
      }
      return null;
    }
    final id = data['order_id'];
    if ('${data['kind'] ?? ''}' == 'market') {
      for (final row in _marketOrders) {
        if (row['order_id'] == id) return row;
      }
      return null;
    }
    for (final row in _orderHistory) {
      if (row['order_id'] == id) return row;
    }
    return null;
  }

  Widget? _actionsForOrderMessage(
    BuildContext context,
    Map<String, dynamic> data,
    Map<String, dynamic> live, {
    bool alignRight = false,
  }) {
    if ('${data['kind'] ?? ''}' == 'broadcast') {
      return _broadcastActionsPanel(context, live, alignRight: alignRight);
    }
    if ('${data['kind'] ?? ''}' == 'market') {
      return _marketActionsPanel(context, live, alignRight: alignRight);
    }
    return _orderActionsPanel(context, live, alignRight: alignRight);
  }

  Widget? _marketActionsPanel(
    BuildContext context,
    Map<String, dynamic> order, {
    bool alignRight = false,
  }) {
    final scheme = _schemeOf(context);
    final status = '${order['status'] ?? ''}';
    if (status == 'cancelled') return null;
    final auth = context.read<AuthStore>();
    final userId = auth.user?['user_id'];
    final customer = order['customer'] is Map
        ? Map<String, dynamic>.from(order['customer'] as Map)
        : const <String, dynamic>{};
    final isCustomer = userId != null &&
        ((customer['user_id'] ?? order['customer_user_id']) == userId);
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : const <String, dynamic>{};
    final providerAccountId =
        provider['account_id'] ?? order['provider_account_id'];
    final isProvider = auth.accounts
        .any((account) => account['account_id'] == providerAccountId);
    final type = '${order['type'] ?? ''}';
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final recordStatus = '${order['payment_record_status'] ?? ''}';
    final paid = paymentStatus == 'paid' || recordStatus == 'paid';
    final transferUnpaid =
        '${order['payment_method'] ?? 'cash'}' == 'transfer' && !paid;
    final hasDelivery = order['delivery'] is Map;
    final buttons = <Widget>[];
    Widget menuRow(
      IconData icon,
      String label,
      String action, {
      bool primary = false,
      bool danger = false,
    }) {
      final color = danger
          ? scheme.error
          : (primary ? scheme.primary : scheme.onSurface);
      return GestureDetector(onTap: () => _marketAction(order, action), child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    UiText.t(context, label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ));
    }

    if (isProvider) {
      if (status == 'pending') {
        buttons.add(menuRow(FluentIcons.completed, 'Terima order', 'accept',
            primary: true));
        buttons.add(menuRow(FluentIcons.cancel, 'Tolak', 'reject', danger: true));
      } else if (status == 'accepted') {
        if (!transferUnpaid) {
          buttons.add(menuRow(
              FluentIcons.play, 'Mulai proses', 'progress',
              primary: true));
        }
        if (!paid && '${order['payment_method'] ?? 'cash'}' == 'cash') {
          buttons.add(menuRow(
              FluentIcons.payment_card, 'Tandai sudah dibayar', 'cash'));
        }
      } else if (status == 'in_progress') {
        if (type == 'food' && hasDelivery) {
          buttons.add(menuRow(
              FluentIcons.delivery_truck, 'Mulai antar', 'deliver',
              primary: true));
        } else {
          buttons.add(menuRow(
              FluentIcons.flag, 'Selesaikan order', 'complete',
              primary: true));
        }
        if (!paid && '${order['payment_method'] ?? 'cash'}' == 'cash') {
          buttons.add(menuRow(
              FluentIcons.payment_card, 'Tandai sudah dibayar', 'cash'));
        }
      } else if (status == 'delivering') {
        buttons.add(menuRow(
            FluentIcons.flag, 'Selesaikan order', 'complete',
            primary: true));
        if (!paid && '${order['payment_method'] ?? 'cash'}' == 'cash') {
          buttons.add(menuRow(
              FluentIcons.payment_card, 'Tandai sudah dibayar', 'cash'));
        }
      } else if (status == 'completed' &&
          !paid &&
          '${order['payment_method'] ?? 'cash'}' == 'cash') {
        buttons.add(menuRow(
            FluentIcons.payment_card, 'Tandai sudah dibayar', 'cash',
            primary: true));
      }
    } else if (isCustomer) {
      if (transferUnpaid &&
          ['accepted', 'in_progress'].contains(status)) {
        buttons.add(menuRow(
            FluentIcons.payment_card, 'Bayar sekarang', 'pay',
            primary: true));
      }
      if (['pending', 'accepted'].contains(status)) {
        buttons.add(menuRow(FluentIcons.cancel, 'Batal', 'cancel', danger: true));
      }
    }
    if (buttons.isEmpty) return null;
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: IntrinsicWidth(
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < buttons.length; i++) ...[
                  if (i > 0)
                    Divider(size: 1, style: DividerThemeData(thickness: 0.5, decoration: BoxDecoration(color: scheme.outlineVariant.withValues(alpha: 0.5)))),
                  buttons[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _marketAction(
      Map<String, dynamic> order, String action) async {
    final id = order['order_id'];
    if (id is! int) return;
    final api = context.read<AuthStore>().api;
    if (action == 'pay') {
      final changed = await Navigator.of(context).push<bool>(
        FluentPageRoute(
          builder: (_) => OrderPaymentScreen(
            order: order,
            kind: 'market',
          ),
        ),
      );
      await _loadActiveOrder();
      if (changed == true && mounted) {
        await context.read<AuthStore>().refresh();
      }
      return;
    }
    try {
      if (action == 'reject') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Tolak order?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        await api.post('orders/$id/reject', {'reason_code': 'other'});
      } else if (action == 'cash') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Tandai lunas tunai?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        await api.post('orders/$id/payment', {'status': 'paid'});
      } else if (action == 'cancel') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Batalkan order?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        await api.post('orders/$id/cancel', {'reason': ''});
      } else {
        await api.post('orders/$id/$action', const <String, dynamic>{});
      }
      await _loadActiveOrder();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget? _broadcastActionsPanel(
    BuildContext context,
    Map<String, dynamic> job, {
    bool alignRight = false,
  }) {
    final scheme = _schemeOf(context);
    final status = '${job['status'] ?? ''}';
    if (const ['batal', 'kedaluwarsa'].contains(status)) return null;
    final auth = context.read<AuthStore>();
    final accounts = auth.accounts;
    bool owns(dynamic id) =>
        id is int && accounts.any((account) => account['account_id'] == id);
    final isDriver = owns(job['driver_account_id']);
    final userId = auth.user?['user_id'];
    final isRequester =
        userId != null && job['requester_user_id'] == userId;
    final active = const ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
        .contains(status);
    final paid = '${job['payment_status'] ?? ''}' == 'paid' ||
        '${job['payment_record_status'] ?? ''}' == 'paid';
    final canRequesterCancel = const [
      'ditugaskan',
      'menuju_pickup',
      'diambil',
    ].contains(status);
    final buttons = <Widget>[];
    Widget menuRow(
      IconData icon,
      String label,
      String action, {
      bool primary = false,
      bool danger = false,
    }) {
      final color = danger
          ? scheme.error
          : (primary ? scheme.primary : scheme.onSurface);
      return GestureDetector(onTap: () => _broadcastAction(job, action), child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    UiText.t(context, label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ));
    }

    if (isDriver) {
      if (active) {
        buttons.add(menuRow(FluentIcons.map_directions, 'Rute', 'map',
            primary: true));
      }
      if (!paid && (active || status == 'selesai')) {
        buttons.add(menuRow(FluentIcons.payment_card, 'Bayar cash', 'cash',
            primary: status == 'selesai'));
      }
      if (active) {
        buttons.add(menuRow(FluentIcons.flag, 'Selesai', 'done'));
        buttons.add(menuRow(FluentIcons.error_badge,
            'Tujuan tidak sesuai', 'destination_report',
            danger: true));
        buttons.add(menuRow(FluentIcons.cancel, 'Batal', 'cancel', danger: true));
      }
    } else if (isRequester) {
      if (active) {
        buttons.add(menuRow(FluentIcons.map_directions, 'Jalur', 'map'));
      }
      if (!paid && (active || status == 'selesai')) {
        buttons.add(
            menuRow(FluentIcons.payment_card, 'Bayar', 'pay', primary: true));
      }
      if (canRequesterCancel) {
        buttons.add(menuRow(FluentIcons.cancel, 'Batal', 'cancel', danger: true));
      }
    }
    if (buttons.isEmpty) return null;
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: IntrinsicWidth(
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < buttons.length; i++) ...[
                  if (i > 0)
                    Divider(size: 1, style: DividerThemeData(thickness: 0.5, decoration: BoxDecoration(color: scheme.outlineVariant.withValues(alpha: 0.5)))),
                  buttons[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _broadcastAction(
      Map<String, dynamic> job, String action) async {
    final id = job['job_id'];
    if (id is! int) return;
    final driverId = job['driver_account_id'];
    final accountHeader = driverId is int ? '$driverId' : null;
    final api = context.read<AuthStore>().api;
    if (action == 'map') {
      await _openBroadcastMap(job);
      return;
    }
    if (action == 'pay') {
      final changed = await Navigator.of(context).push<bool>(
        FluentPageRoute(builder: (_) => OrderPaymentScreen(
          order: job,
          kind: 'broadcast',
        )),
      );
      await _loadActiveOrder();
      if (changed == true && mounted) {
        await context.read<AuthStore>().refresh();
      }
      return;
    }
    try {
      if (action == 'destination_report') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Tujuan tidak sesuai?')),
            content: Text(UiText.t(dialogContext,
                'Order akan dibatalkan dan dilaporkan. Lanjutkan?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        await api.post(
          'broadcast/$id/status',
          {'action': 'cancel', 'cancel_code': 'destination_report'},
          accountHeader,
        );
        await _loadActiveOrder();
        return;
      }
      if (action == 'cancel') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Batalkan order?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        final isDriver = context.read<AuthStore>().accounts.any(
              (account) => account['account_id'] == driverId,
            );
        if (isDriver) {
          await api.post(
            'broadcast/$id/status',
            {'action': 'cancel'},
            accountHeader,
          );
        } else {
          await api.post('broadcast/$id/cancel', const <String, dynamic>{});
        }
        await _loadActiveOrder();
        return;
      }
      if (action == 'cash') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Tandai lunas tunai?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
        await api.post(
          'broadcast/$id/payment',
          {'status': 'paid'},
          accountHeader,
        );
        await _loadActiveOrder();
        return;
      }
      if (action == 'done') {
        final ok = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Selesaikan order?')),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tidak')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya')),
              ),
            ],
          ));
        if (ok != true) return;
      }
      await api.post(
        'broadcast/$id/status',
        {'action': action},
        accountHeader,
      );
      await _loadActiveOrder();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBroadcastMap(Map<String, dynamic> job) async {
    final pickupLat = (job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (job['pickup_lng'] as num?)?.toDouble();
    final dropLat = (job['drop_lat'] as num?)?.toDouble();
    final dropLng = (job['drop_lng'] as num?)?.toDouble();
    final driverId = job['driver_account_id'];
    final isDriver = context.read<AuthStore>().accounts.any(
          (account) => account['account_id'] == driverId,
        );
    if (isDriver && pickupLat != null && pickupLng != null) {
      final pickup = DirectionTarget(
        name: '${job['pickup_label'] ?? UiText.t(context, 'Titik awal')}',
        lat: pickupLat,
        lng: pickupLng,
        ref: 'broadcast_${job['job_id']}',
      );
      final dropOff = dropLat != null && dropLng != null
          ? DirectionTarget(
              name: '${job['drop_label'] ?? UiText.t(context, 'Tujuan')}',
              lat: dropLat,
              lng: dropLng,
              ref: 'broadcast_${job['job_id']}',
            )
          : null;
      final delivering = '${job['status'] ?? ''}' == 'mengantar';
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => DirectionsScreen(
            target: delivering && dropOff != null ? dropOff : pickup,
            nextTarget: delivering ? null : dropOff,
            onPickupStarted: () => _postBroadcastStatus(job, 'to_pickup'),
            onDeliveryStarted: () => _postBroadcastStatus(job, 'delivering'),
          ),
        ),
      );
      return;
    }
    if (driverId is int) {
      final driver = job['driver'];
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => OrderTrackScreen(
            order: {
              'vehicle': job['vehicle'],
              'start': {
                'lat': pickupLat,
                'lng': pickupLng,
                'label': job['pickup_label'],
              },
              'end': {
                'lat': dropLat,
                'lng': dropLng,
                'label': job['drop_label'],
              },
            },
            driverAccountId: driverId,
            driverName: driver is Map
                ? '${driver['display_name'] ?? ''}'
                : UiText.t(context, 'Driver'),
          ),
        ),
      );
      return;
    }
    final jobId = job['job_id'];
    if (jobId is int) {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => BroadcastStatusScreen(jobId: jobId),
        ),
      );
    }
  }

  Future<void> _postBroadcastStatus(
      Map<String, dynamic> job, String action) async {
    final id = job['job_id'];
    if (id is! int) return;
    final driverId = job['driver_account_id'];
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/$id/status',
            {'action': action},
            driverId is int ? '$driverId' : null,
          );
      await _loadActiveOrder();
    } catch (_) {}
  }

  Widget? _orderActionsPanel(
    BuildContext context,
    Map<String, dynamic> order, {
    bool alignRight = false,
  }) {
    final scheme = _schemeOf(context);
    final status = '${order['status'] ?? ''}';
    if (const ['dibatalkan', 'kedaluwarsa', 'batal'].contains(status)) {
      return null;
    }
    final accounts = context.read<AuthStore>().accounts;
    bool owns(dynamic id) =>
        id is int && accounts.any((account) => account['account_id'] == id);
    final driver = owns(order['driver_account_id']);
    final requester = owns(order['requester_account_id']);
    final requesterPrice = (order['requester_price'] as num?)?.toInt();
    final locked = order['price_locked'] == true;
    final paid = '${order['payment_status'] ?? 'unpaid'}' == 'paid' ||
        '${order['payment_record_status'] ?? ''}' == 'paid';
    final buttons = <Widget>[];
    Widget menuRow(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool primary = false,
      bool danger = false,
    }) {
      final color = danger
          ? scheme.error
          : (primary ? scheme.primary : scheme.onSurface);
      return GestureDetector(onTap: onTap, child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ));
    }

    void action(
      String name,
      IconData icon,
      String label, {
      bool primary = false,
      bool danger = false,
    }) {
      buttons.add(menuRow(
        icon,
        UiText.t(context, label),
        () => _orderAction(name, order),
        primary: primary,
        danger: danger,
      ));
    }

    final lastOfferBy = '${order['last_offer_by']}';
    final waitingForRequester = status == 'ditawar' && lastOfferBy == 'driver';
    final waitingForDriver = status == 'ditawar' && lastOfferBy == 'requester';
    if (driver) {
      if (status == 'terkirim' || status == 'ditawar') {
        action('map', FluentIcons.map_directions, 'Rute');
        if (requesterPrice != null) {
          action('accept', FluentIcons.completed, 'Setuju', primary: true);
        }
        if (!waitingForRequester) {
          action('offer', FluentIcons.money, 'Tawar');
        }
        action('cancel', FluentIcons.cancel, 'Batal', danger: true);
      } else if (status == 'disetujui') {
        action('map', FluentIcons.map_directions, 'Rute', primary: true);
        final paid = '${order['payment_status'] ?? 'unpaid'}' == 'paid' ||
            '${order['payment_record_status'] ?? ''}' == 'paid';
        if (!paid) {
          action('cash', FluentIcons.payment_card, 'Bayar cash');
        }
        action('finish', FluentIcons.flag, 'Selesai');
        action('destination-report', FluentIcons.error_badge,
            'Tujuan tidak sesuai',
            danger: true);
        action('cancel', FluentIcons.cancel, 'Batal', danger: true);
      } else if (status == 'selesai' && !paid) {
        action('cash', FluentIcons.payment_card, 'Bayar cash', primary: true);
      } else if (status == 'batal_diminta') {
        action('approve-cancel', FluentIcons.check_mark, 'Setujui batal', primary: true);
        action('reject-cancel', FluentIcons.blocked, 'Tolak');
      }
    } else if (requester) {
      if (status == 'terkirim') {
        action('map', FluentIcons.map_directions, 'Jalur');
        action('cancel', FluentIcons.cancel, 'Batal', danger: true);
      } else if (status == 'ditawar') {
        if (!waitingForDriver) {
          action('accept', FluentIcons.completed, 'Setuju', primary: true);
          if (!locked) action('counter', FluentIcons.repeat_all, 'Tawar balik');
        }
        action('map', FluentIcons.map_directions, 'Jalur');
        action('cancel', FluentIcons.cancel, 'Batal', danger: true);
      } else if (status == 'disetujui') {
        action('map', FluentIcons.map_directions, 'Jalur');
        if (!paid) {
          action('pay', FluentIcons.payment_card, 'Bayar', primary: true);
        }
        action('request-cancel', FluentIcons.cancel, 'Minta batal',
            danger: true);
      } else if (status == 'selesai' && !paid) {
        action('pay', FluentIcons.payment_card, 'Bayar', primary: true);
      }
    }
    if (buttons.isEmpty) return null;
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: IntrinsicWidth(
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < buttons.length; i++) ...[
                  if (i > 0)
                    Divider(size: 1, style: DividerThemeData(thickness: 0.5, decoration: BoxDecoration(color: scheme.outlineVariant.withValues(alpha: 0.5)))),
                  buttons[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveLocationBar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _schemeOf(context);
    final mine = _liveMineExpiresAt;
    final parts = <String>[
      if (mine != null) UiText.t(context, 'Anda'),
      if (_liveOthers > 0)
        '$_liveOthers ${UiText.t(context, 'anggota')}',
    ];
    return _Surface(color: scheme.primaryContainer, child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Icon(FluentIcons.location, size: 18, color: scheme.onPrimaryContainer),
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
              _iconBtn(tooltip: l10n.stopSharing, visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34), onPressed: _liveBusy ? null : _stopLiveLocation, icon: Icon(FluentIcons.circle_stop,
                    size: 20, color: scheme.onPrimaryContainer)),
            ],
            if (mine == null &&
                _liveOthers == 1 &&
                _liveOtherLat != null &&
                _liveOtherLng != null)
              _iconBtn(tooltip: AppLocalizations.of(context).directions, visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34), onPressed: () => _directionsToLocation(
                  (_liveOtherName?.isNotEmpty ?? false)
                      ? _liveOtherName!
                      : AppLocalizations.of(context).location,
                  _liveOtherLat!,
                  _liveOtherLng!,
                ), icon: Icon(FluentIcons.map_directions,
                    size: 20, color: scheme.onPrimaryContainer)),
            _iconBtn(tooltip: UiText.t(context, 'Lihat peta'), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 34, minHeight: 34), onPressed: _openLiveMap, icon: Icon(FluentIcons.map_layers,
                  size: 20, color: scheme.onPrimaryContainer)),
          ],
        ),
      ));
  }

  Widget _safetyBanner(BuildContext context, Map<String, dynamic> message) {
    final scheme = _schemeOf(context);
    final flags = (message['safety_flags'] as List? ?? [])
        .map((e) => '$e')
        .toSet();
    final lines = <String>[];
    if (flags.contains('credentials')) {
      lines.add(UiText.t(
          context, 'Hati-hati: jangan bagikan OTP, PIN, atau password kepada siapa pun.'));
    }
    if (flags.contains('offplatform')) {
      lines.add(UiText.t(
          context, 'Bayar hanya di dalam aplikasi. Jangan transfer ke rekening pribadi.'));
    }
    if (flags.contains('link')) {
      lines.add(UiText.t(
          context, 'Hati-hati dengan tautan mencurigakan dari pengirim yang belum Anda kenal.'));
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    final id = message['message_id'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      color: scheme.errorContainer.withValues(alpha: 0.65),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(FluentIcons.shield_alert, size: 16, color: scheme.error),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      line,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _iconBtn(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, constraints: const BoxConstraints(minWidth: 30, minHeight: 30), tooltip: UiText.t(context, 'Tutup'), onPressed: () {
              if (id is int) {
                setState(() => _dismissedSafety.add(id));
              }
            }, icon: Icon(FluentIcons.cancel, size: 16, color: scheme.onErrorContainer)),
        ],
      ),
    );
  }

  List<double> _recordWaveValues(List<double> wave, int count) {
    final source = wave.length > count
        ? wave.sublist(wave.length - count)
        : wave;
    return [
      ...source,
      ...List<double>.filled(count - source.length, 0),
    ];
  }

  Widget _recordingPanel(BuildContext context) {
    final scheme = _schemeOf(context);
    final danger = context.sekitar.danger;
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final iconBadge = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(FluentIcons.record2, color: danger, size: 14),
    );
    final timeChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        _formatVoiceDuration(_recordElapsed),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: danger,
        ),
      ),
    );
    final cancel = SizedBox(
      height: 32,
      child: Button(
        style: _buttonStyle(
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        onPressed: _cancelVoiceRecording,
        child: Text(
          UiText.t(context, 'Batal'),
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
    final send = SizedBox(
      height: 32,
      child: FilledButton(
        style: _buttonStyle(
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        onPressed: _finishVoiceRecording,
        child: Text(
          UiText.t(context, 'Kirim sekarang'),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        iconBadge,
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            UiText.t(context, 'Merekam…'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 6),
        timeChip,
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: danger.withValues(alpha: dark ? 0.42 : 0.30),
          width: 0.8,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          if (wide) {
            return Row(
              children: [
                Expanded(flex: 2, child: label),
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: ValueListenableBuilder<List<double>>(
                    valueListenable: _recordWave,
                    builder: (context, wave, _) => VoiceWaveformBar(
                      values: _recordWaveValues(wave, 48),
                      activeColor: danger,
                      inactiveColor: danger.withValues(
                        alpha: dark ? 0.28 : 0.22,
                      ),
                      progress: 1,
                      height: 32,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                cancel,
                const SizedBox(width: 4),
                send,
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: label),
                  const SizedBox(width: 6),
                  cancel,
                  const SizedBox(width: 4),
                  send,
                ],
              ),
              const SizedBox(height: 6),
              ValueListenableBuilder<List<double>>(
                valueListenable: _recordWave,
                builder: (context, wave, _) => VoiceWaveformBar(
                  values: _recordWaveValues(wave, 28),
                  activeColor: danger,
                  inactiveColor: danger.withValues(
                    alpha: dark ? 0.28 : 0.22,
                  ),
                  progress: 1,
                  height: 34,
                  width: double.infinity,
                ),
              ),
            ],
          );
        },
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
    Map<String, dynamic>? safetyMessage;
    for (var i = _messages.length - 1; i >= 0 && i >= _messages.length - 8; i--) {
      final item = _messages[i];
      if (item['sender_user_id'] == myId || item['deleted_at'] != null) continue;
      final flags = item['safety_flags'];
      if (flags is List && flags.isNotEmpty) {
        final id = item['message_id'];
        if (id is int && !_dismissedSafety.contains(id)) {
          safetyMessage = item;
          break;
        }
      }
    }
    return AppScaffold(appBar: AppBar(leading: widget.embedded
            ? _iconBtn(icon: const Icon(FluentIcons.back), tooltip: UiText.t(context, 'Kembali ke daftar chat'), onPressed: _closeRoom)
            : Tooltip(message: backButtonTooltip(context), child: IconButton(icon: const Icon(FluentIcons.back), onPressed: () => Navigator.of(context).maybePop())), title: GestureDetector(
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
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (!isGroup && peerMap?['verified'] == true) ...[
                          const SizedBox(width: 4),
                          Icon(
                            FluentIcons.completed,
                            size: 14,
                            color: context.sekitar.success,
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: FluentTheme.of(context).typography.caption?.copyWith(
                              color: typingLabel != null
                                  ? _schemeOf(context).primary
                                  : null,
                            ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ), actions: [
          // Groups only support video calls, so the voice button is hidden.
          if (!isGroup)
            SizedBox(
              width: 40,
              height: 40,
              child: _iconBtn(padding: EdgeInsets.zero, constraints: const BoxConstraints(), iconSize: 18, onPressed: () => _startDirectCall('voice'), icon: const Icon(FluentIcons.phone), tooltip: UiText.t(context, 'Panggilan suara')),
            ),
          SizedBox(
            width: 40,
            height: 40,
            child: _iconBtn(padding: EdgeInsets.zero, constraints: const BoxConstraints(), iconSize: 18, onPressed: () => isGroup
                  ? _startGroupCall('video')
                  : _startDirectCall('video'), icon: const Icon(FluentIcons.video), tooltip: UiText.t(context, 'Panggilan video')),
          ),
          SizedBox(
            width: 40,
            height: 40,
            child: _ChatRoomMenuButton(
            tooltip: UiText.t(context, 'Menu percakapan'),
            onSelected: _chatMenuAction,
            items: [
              _menuItem(
                'pin',
                _pinned ? FluentIcons.pin : FluentIcons.pinned,
                UiText.t(context, _pinned ? 'Lepas pin' : 'Pin percakapan'),
              ),
              if (isGroup)
                _menuItem(
                  'mute',
                  _muted
                      ? FluentIcons.ringer_active
                      : FluentIcons.mute_chat,
                  UiText.t(
                    context,
                    _muted ? 'Aktifkan notifikasi' : 'Bisukan notifikasi',
                  ),
                ),
              if (isGroup)
                _menuItem(
                  'map',
                  FluentIcons.map_layers,
                  UiText.t(context, 'Peta anggota'),
                ),
              if (isGroup)
                _menuItem(
                  'schedule_call',
                  FluentIcons.calendar,
                  UiText.t(context, 'Jadwalkan panggilan grup'),
                ),
              _menuItem(
                'disappear',
                FluentIcons.timer,
                UiText.t(context, 'Pesan sementara'),
              ),
              _menuItem(
                'e2ee',
                _e2ee ? FluentIcons.lock : FluentIcons.lock,
                UiText.t(context, 'Chat rahasia'),
              ),
              _menuItem(
                'schedule',
                FluentIcons.clock,
                UiText.t(context, 'Pesan terjadwal'),
              ),
              _menuItem(
                'search',
                FluentIcons.search,
                UiText.t(context, 'Cari pesan'),
              ),
              _menuItem(
                'media',
                FluentIcons.picture_library,
                UiText.t(context, 'Galeri media'),
              ),
              _menuItem(
                'clear',
                FluentIcons.broom,
                UiText.t(context, 'Bersihkan semua pesan'),
              ),
              if (!isGroup && _peerAccountId != null && !_peerIsContact)
                _menuItem(
                  'add_contact',
                  FluentIcons.add_friend,
                  UiText.t(context, 'Tambah ke kontak'),
                ),
              if (!isGroup && _peerAccountId != null)
                _menuItem(
                  'block',
                  FluentIcons.blocked,
                  UiText.t(context, 'Blokir pengguna'),
                ),
              if (!isGroup && _peerAccountId != null)
                _menuItem(
                  'report',
                  FluentIcons.flag,
                  UiText.t(context, 'Laporkan akun'),
                ),
              if (isGroup)
                _menuItem(
                  'leave',
                  FluentIcons.sign_out,
                  UiText.t(context, 'Keluar dari grup'),
                ),
                        ],
          ),
          ),
        ]), body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
        children: [
          if (isGroup) _GroupCallBanner(conversationId: _conversationId),
          if (isGroup) _callScheduleStrip(context),
          if (_liveMineExpiresAt != null || _liveOthers > 0)
            _buildLiveLocationBar(context),
          if (_e2ee)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: _schemeOf(context)
                  .primaryContainer
                  .withValues(alpha: 0.55),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    FluentIcons.lock,
                    size: 13,
                    color: _schemeOf(context).primary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      UiText.t(
                        context,
                        'Mode rahasia aktif · pesan teks dienkripsi end-to-end.',
                      ),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _schemeOf(context).primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (safetyMessage != null) _safetyBanner(context, safetyMessage),
          if (!_e2ee && _hasRemoteE2eeBackup)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: _schemeOf(context)
                  .primaryContainer
                  .withValues(alpha: 0.45),
              child: Row(
                children: [
                  Icon(FluentIcons.lock,
                      size: 14, color: _schemeOf(context).primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      UiText.t(context,
                          'Chat ini terenkripsi di perangkat lain.'),
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Button(
                    onPressed: _restoreFromRecovery,
                    style: _buttonStyle(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                    ),
                    child: Text(
                      UiText.t(context, 'Pulihkan kunci'),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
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
                ? const Center(child: ProgressRing())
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
                                                      ProgressRing(strokeWidth: 2),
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
                                          color: _schemeOf(context)
                                              .surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          _stickyDayLabel!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: _schemeOf(context)
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_showScrollDown)
                                Positioned(
                                  right: 14,
                                  bottom: 12,
                                  child: Tooltip(
                                    message: UiText.t(
                                      context,
                                      'Kembali ke bawah',
                                    ),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: FluentTheme.of(context).cardColor,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _schemeOf(context)
                                              .outlineVariant
                                              .withValues(alpha: 0.7),
                                          width: 0.8,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha:
                                                  FluentTheme.of(context)
                                                              .brightness ==
                                                          Brightness.dark
                                                      ? 0.4
                                                      : 0.14,
                                            ),
                                            blurRadius: 10,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: IconButton(
                                        style: ButtonStyle(
                                          padding: const WidgetStatePropertyAll(
                                            EdgeInsets.zero,
                                          ),
                                          backgroundColor:
                                              const WidgetStatePropertyAll(
                                            Colors.transparent,
                                          ),
                                          foregroundColor:
                                              WidgetStatePropertyAll(
                                            _schemeOf(context).onSurface,
                                          ),
                                          shape: const WidgetStatePropertyAll(
                                            CircleBorder(),
                                          ),
                                        ),
                                        icon: const Icon(
                                          FluentIcons.chevron_down,
                                          size: 18,
                                        ),
                                        onPressed: _jumpToBottom,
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
          DecoratedBox(
            decoration: BoxDecoration(
              color: _schemeOf(context).surface.withValues(alpha: 0.88),
              border: Border(
                top: BorderSide(
                  color: _schemeOf(context)
                      .outlineVariant
                      .withValues(alpha: 0.6),
                  width: 0.5,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyTo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(7, 2, 2, 2),
                        decoration: BoxDecoration(
                          color: _schemeOf(context)
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(
                            left: BorderSide(
                              color: _schemeOf(context).primary,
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
                                      color: _schemeOf(context)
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
                            _iconBtn(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, constraints: const BoxConstraints(
                                  minWidth: 30, minHeight: 30), onPressed: () =>
                                  setState(() => _replyTo = null), icon: const Icon(FluentIcons.cancel, size: 16)),
                          ],
                        ),
                      ),
                    ),
                  if (_recording) _recordingPanel(context),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (_peerBusiness &&
                          MediaQuery.viewInsetsOf(context).bottom == 0)
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: _iconBtn(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            iconSize: 18,
                            onPressed: _openBusinessMenu,
                            icon: const Icon(FluentIcons.shop),
                            tooltip: UiText.t(context, 'Bisnis'),
                          ),
                        ),
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: _iconBtn(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          iconSize: 18,
                          onPressed: _sending ? null : _pickAttachment,
                          icon: const Icon(FluentIcons.add),
                          tooltip: UiText.t(context, 'Kirim foto atau file'),
                        ),
                      ),
                      const SizedBox(width: 1),
                      Expanded(
                        child: Transform.translate(
                          offset: const Offset(0, -3),
                          child: TextBox(
                            controller: _message,
                            focusNode: _inputFocus,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(fontSize: 14),
                            onChanged: _onTypingChanged,
                            onSubmitted: (_) => _send(),
                            placeholder: UiText.t(context, 'Tulis pesan…'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 1),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _message,
                        builder: (context, value, _) {
                          final canSend =
                              value.text.trim().isNotEmpty && !_sending;
                          if (!canSend) {
                            return SizedBox(
                              width: 36,
                              height: 36,
                              child: _iconBtn(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                visualDensity: VisualDensity.compact,
                                iconSize: 18,
                                tooltip: UiText.t(context, 'Rekam suara'),
                                onPressed: _sending || _recording
                                    ? null
                                    : _startVoiceRecording,
                                icon: const Icon(FluentIcons.microphone),
                              ),
                            );
                          }
                          return SizedBox(
                            width: 36,
                            height: 36,
                            child: _iconBtnFilled(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              visualDensity: VisualDensity.compact,
                              iconSize: 17,
                              onPressed: _send,
                              icon: const Icon(FluentIcons.send),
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
          ),
        ],
          ),
        ),
      ));
  }
}

class _OrderActionBubble extends StatelessWidget {
  const _OrderActionBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.text,
    this.system = false,
    this.actionsPanel,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final String text;
  final bool system;
  final Widget? actionsPanel;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final time = chatMessageTime(message['created_at']);
    final bg = scheme.tertiaryContainer;
    final fg = scheme.onTertiaryContainer;
    final bubble = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: IntrinsicWidth(
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: system
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(14),
                        topRight: Radius.circular(14),
                        bottomLeft: Radius.circular(4),
                        bottomRight: Radius.circular(14),
                      )
                    : BorderRadius.only(
                        topLeft: const Radius.circular(14),
                        topRight: const Radius.circular(14),
                        bottomLeft: Radius.circular(mine ? 14 : 4),
                        bottomRight: Radius.circular(mine ? 4 : 14),
                      ),
                border: Border.all(
                  color: scheme.tertiary.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  if (time.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        time,
                        style: TextStyle(
                          fontSize: 10,
                          color: fg.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Align(
        alignment: system
            ? Alignment.centerLeft
            : (mine ? Alignment.centerRight : Alignment.centerLeft),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: system || !mine
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            bubble,
            if (actionsPanel != null) ...[
              const SizedBox(height: 3),
              actionsPanel!,
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderFallbackBubble extends StatelessWidget {
  const _OrderFallbackBubble({
    required this.message,
    required this.mine,
    required this.text,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final bg = scheme.tertiaryContainer;
    final fg = scheme.onTertiaryContainer;
    final time = chatMessageTime(message['created_at']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 8, 11, 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(14),
              topRight: Radius.circular(14),
              bottomLeft: Radius.circular(4),
              bottomRight: Radius.circular(14),
            ),
            border: Border.all(
              color: scheme.tertiary.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(FluentIcons.invoice, size: 16, color: fg),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
              if (time.isNotEmpty) ...[
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    time,
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onTertiaryContainer
                          .withValues(alpha: 0.65),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CallBubble extends StatelessWidget {
  const _CallBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.data,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final bubbleColor = mine
        ? (dark ? scheme.primaryContainer : scheme.primary)
        : scheme.surfaceContainerHigh;
    final fg = mine
        ? (dark ? scheme.onPrimaryContainer : Colors.white)
        : scheme.onSurface;
    final title = callLogTitle(
      (text) => UiText.t(context, text),
      data,
      outgoing: mine,
    );
    final status = callLogStatusText(
      (text) => UiText.t(context, text),
      data,
      outgoing: mine,
    );
    final missed = callLogIsMissed(data, outgoing: mine);
    final video = '${data['call_kind'] ?? ''}' == 'video';
    final time = chatMessageTime(message['created_at']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 7),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 5),
                bottomRight: Radius.circular(mine ? 5 : 16),
              ),
              boxShadow: dark && mine
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: dark ? 0.28 : 0.07),
                        blurRadius: mine ? 10 : 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (missed ? context.sekitar.danger : fg)
                        .withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    video ? FluentIcons.video : FluentIcons.phone,
                    size: 17,
                    color: missed ? context.sekitar.danger : fg,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: missed && !mine
                              ? context.sekitar.danger
                              : fg,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: missed
                              ? (mine
                                  ? fg.withValues(alpha: 0.8)
                                  : context.sekitar.danger)
                              : fg.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
                if (time.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Text(
                      time,
                      style: TextStyle(
                        fontSize: 10,
                        color: fg.withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                ],
              ],
            ),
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
    required this.conversationId,
    this.senderName,
    this.quoted,
    this.animate = false,
    this.onLongPress,
    this.onReact,
    this.onLocationTap,
    this.onLocationDirections,
    this.onPollVote,
    this.contactAccounts = const {},
    this.resolvedContacts = const {},
    this.addingContacts = const {},
    this.onLookupContact,
    this.onAddContact,
    this.searchQuery,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final String? token;
  final int conversationId;
  final String? senderName;
  final Map<String, dynamic>? quoted;
  final bool animate;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onReact;
  final void Function(Map location, bool mine)? onLocationTap;
  final ValueChanged<Map>? onLocationDirections;
  final void Function(Map<String, dynamic> message, int optionIndex)?
      onPollVote;
  final Map<String, Map<String, dynamic>> contactAccounts;
  final Map<String, Map<String, dynamic>> resolvedContacts;
  final Set<String> addingContacts;
  final ValueChanged<String>? onLookupContact;
  final Future<void> Function(String, Map<String, dynamic>)? onAddContact;
  final String? searchQuery;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final bubbleColor = mine
        ? (dark ? scheme.primaryContainer : scheme.primary)
        : (dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerHigh);
    final bubbleTextColor = mine
        ? (dark ? scheme.onPrimaryContainer : Colors.white)
        : scheme.onSurface;
    final bubbleMetaColor = mine
        ? (dark
            ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
            : const Color(0xB3FFFFFF))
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
        searchQuery: searchQuery,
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
        conversationId: conversationId,
        pending: pending,
        failed: failed,
        delivered: delivered,
        read: read,
        onLongPress: onLongPress,
      );
    }

    Widget content;
    var metaBelow = false;
    var tightMedia = false;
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
      metaBelow = true;
      final rawAudioBody = '${message['body'] ?? ''}';
      final encryptedAudio = E2eeService.isEncryptedMedia(rawAudioBody);
      content = mediaId is int
          ? _VoiceNoteBubble(
              mediaId: mediaId,
              token: token,
              color: bubbleTextColor,
              waveform: decodeVoiceWaveform(encryptedAudio
                  ? E2eeService.mediaName(rawAudioBody)
                  : rawAudioBody),
              e2eeConversationId: encryptedAudio ? conversationId : null,
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(FluentIcons.timer,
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
      final encryptedFile =
          E2eeService.isEncryptedMedia('${message['body'] ?? ''}');
      final fileName = E2eeService.mediaName('${message['body'] ?? ''}');
      content = GestureDetector(onTap: () => openChatMedia(
          context,
          mediaId,
          token,
          filename: fileName,
          e2eeConversationId: encryptedFile ? conversationId : null,
        ), child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
                encryptedFile
                    ? FluentIcons.lock
                    : FluentIcons.document,
                size: encryptedFile ? 20 : 26,
                color: bubbleTextColor),
            const SizedBox(width: 6),
            Flexible(
              child: HighlightText(
                '${fileName.isEmpty ? UiText.t(context, 'File') : fileName}',
                query: searchQuery ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: bubbleTextColor,
                  decoration: TextDecoration.underline,
                ),
                highlightStyle: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: bubbleTextColor,
                  backgroundColor:
                      bubbleTextColor.withValues(alpha: mine ? 0.22 : 0.14),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(FluentIcons.download, size: 14, color: bubbleMetaColor),
          ],
        ));
    } else if (type == 'location' && location is Map) {
      metaBelow = true;
      final l10n = AppLocalizations.of(context);
      final label = _localizedLocationLabel(context, location);
      final accent = mine ? bubbleTextColor : scheme.primary;
      content = Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: bubbleTextColor.withValues(alpha: mine ? 0.09 : 0.045),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: bubbleTextColor.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onLocationTap == null
                    ? null
                    : () => onLocationTap!(location, mine),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        FluentIcons.location,
                        size: 18,
                        color: accent,
                      ),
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
                              fontSize: 13.5,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.tapToViewMap,
                            style: TextStyle(
                              color: bubbleTextColor.withValues(alpha: 0.72),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!mine && onLocationDirections != null) ...[
              const SizedBox(width: 8),
              SizedBox(
                height: 34,
                child: FilledButton(
                  style: _buttonStyle(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () => onLocationDirections!(location),
                  child: _btnChild(
                    const Icon(FluentIcons.map_directions, size: 14),
                    Text(
                      l10n.directions,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    } else {
      final rawBody = '${message['body'] ?? ''}';
      String? effective;
      if (E2eeService.isEncrypted(rawBody)) {
        final cid = (message['conversation_id'] as num?)?.toInt() ?? 0;
        effective = E2eeService.decryptSync(cid, rawBody);
      } else {
        effective = rawBody;
      }
      if (effective == null) {
        content = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FluentIcons.lock, size: 15, color: bubbleTextColor),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                UiText.t(context, 'Pesan terenkripsi'),
                style: TextStyle(
                  color: bubbleTextColor,
                  fontSize: 13.5,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        );
      } else if (effective.startsWith('sticker:')) {
        metaBelow = true;
        content = Text(
          effective.substring(8),
          style: const TextStyle(fontSize: 52, height: 1.1),
        );
      } else if (effective.startsWith('gif:')) {
        metaBelow = true;
        tightMedia = true;
        content = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220, maxHeight: 170),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AppNetworkImage(
              url: effective.substring(4),
              height: 170,
              fit: BoxFit.contain,
              lowQuality: true,
              thumbnailWidth: 440,
              persist: true,
              errorWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(FluentIcons.gif, size: 16, color: bubbleTextColor),
                  const SizedBox(width: 5),
                  Text('GIF', style: TextStyle(color: bubbleTextColor)),
                ],
              ),
            ),
          ),
        );
      } else {
        final contactCard = parseContactCardBody(effective);
        if (contactCard != null) {
          metaBelow = true;
          final handleKey = contactCard['handle']!.toLowerCase();
          final savedAccount = contactAccounts[handleKey];
          final account = savedAccount ?? resolvedContacts[handleKey];
          if (account == null && onLookupContact != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              onLookupContact!(handleKey);
            });
          }
          content = _ContactCardContent(
            name: contactCard['name']!,
            handle: '@${contactCard['handle']!}',
            color: bubbleTextColor,
            dark: dark,
            searchQuery: searchQuery,
            highlightColor: mine ? bubbleTextColor : scheme.primary,
            token: token,
            account: account,
            isContact: savedAccount != null,
            showAdd: !mine && savedAccount == null && account != null,
            adding: addingContacts.contains(handleKey),
            onAddContact: onAddContact == null || account == null
                ? null
                : () => onAddContact!(handleKey, account),
          );
        } else {
          final segments = parseCodeSegments(effective);
          final hasCode = segments.any((segment) => segment.isCode);
          if (hasCode) {
            metaBelow = true;
            content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final segment in segments)
                  if (segment.isCode)
                    CodeBlockCard(
                      code: segment.text,
                      language: segment.language,
                      color: bubbleTextColor,
                      dark: dark,
                    )
                  else if (segment.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: HighlightText(
                        segment.text.trim(),
                        query: searchQuery ?? '',
                        style: TextStyle(
                          color: bubbleTextColor,
                          fontSize: 14.5,
                          height: 1.35,
                        ),
                        highlightStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: mine ? bubbleTextColor : scheme.primary,
                          backgroundColor:
                              (mine ? bubbleTextColor : scheme.primary)
                                  .withValues(alpha: mine ? 0.22 : 0.14),
                        ),
                      ),
                    ),
              ],
            );
          } else {
            final textContent = HighlightText(
              effective,
              query: searchQuery ?? '',
              style: TextStyle(
                color: bubbleTextColor,
                fontSize: 14.5,
                height: 1.35,
              ),
              highlightStyle: TextStyle(
                fontWeight: FontWeight.w800,
                color: mine ? bubbleTextColor : scheme.primary,
                backgroundColor: (mine ? bubbleTextColor : scheme.primary)
                    .withValues(alpha: mine ? 0.22 : 0.14),
              ),
            );
            final link = E2eeService.isEncrypted(rawBody)
                ? null
                : firstLinkInText(effective);
            if (link != null) {
              metaBelow = true;
              content = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  textContent,
                  LinkPreviewCard(
                    url: link,
                    color: bubbleTextColor,
                    dark: dark,
                  ),
                ],
              );
            } else {
              content = textContent;
            }
          }
        }
      }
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
        padding: tightMedia
            ? const EdgeInsets.fromLTRB(6, 6, 6, 8)
            : type == 'audio' && !deleted
                ? const EdgeInsets.fromLTRB(9, 6, 9, 7)
                : const EdgeInsets.fromLTRB(13, 9, 13, 9),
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
          boxShadow: dark && mine
              ? null
              : [
                  BoxShadow(
                    color: mine
                        ? scheme.primary.withValues(alpha: dark ? 0.28 : 0.18)
                        : Colors.black
                            .withValues(alpha: dark ? 0.18 : 0.05),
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
            Builder(
              builder: (context) {
                final meta = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message['edited_at'] != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Text(
                          UiText.t(context, 'diedit'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontStyle: FontStyle.italic,
                            color: bubbleMetaColor,
                          ),
                        ),
                      ),
                    Text(
                      chatMessageTime(message['created_at']),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: bubbleMetaColor,
                      ),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 3),
                      MessageTicks(
                        pending: pending,
                        failed: failed,
                        delivered: delivered,
                        read: read,
                        size: 12,
                        color: bubbleMetaColor,
                        errorColor: _schemeOf(context).error,
                      ),
                    ],
                  ],
                );
                if (metaBelow) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      content,
                      const SizedBox(height: 3),
                      meta,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: content),
                    const SizedBox(width: 6),
                    meta,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
    if (reactions.isNotEmpty) {
      final landscape =
          MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
      final reactionBar = MessageReactionBar(
        reactions: reactions,
        myReaction: '${message['my_reaction'] ?? ''}'.isEmpty
            ? null
            : '${message['my_reaction']}',
        onReact: onReact,
        maxWidth: landscape ? 300 : 230,
      );
      // Sit the reaction pill on the bubble's lower edge while keeping it in
      // the layout flow so it never overlaps the next message.
      body = Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          body,
          Transform.translate(
            offset: const Offset(0, -10),
            child: Padding(
              padding: EdgeInsets.only(
                left: mine ? 0 : 3,
                right: mine ? 3 : 0,
              ),
              child: reactionBar,
            ),
          ),
        ],
      );
    }
    final interactive = onLongPress == null
        ? body
        : GestureDetector(behavior: HitTestBehavior.opaque, onLongPress: onLongPress, child: body);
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

const Set<String> _genericLocationLabels = {
  'Lokasi saat ini',
  'Current location',
  'Lokasi semasa',
  'ตำแหน่งปัจจุบัน',
  'Ubicación actual',
  '当前位置',
  'الموقع الحالي',
  '現在地',
  '현재 위치',
  'वर्तमान स्थान',
  'Vị trí hiện tại',
  'Aktueller Standort',
  'Position actuelle',
  'Localização atual',
  'Huidige locatie',
  'Kasalukuyang lokasyon',
};

String _localizedLocationLabel(BuildContext context, Map location) {
  final raw = '${location['label'] ?? ''}'.trim();
  final l10n = AppLocalizations.of(context);
  if (raw.isEmpty) {
    final lat = location['lat'];
    final lng = location['lng'];
    return lat != null && lng != null ? '$lat, $lng' : l10n.currentLocation;
  }
  if (_genericLocationLabels.contains(raw)) return l10n.currentLocation;
  return raw;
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
            MessageTicks(
              pending: pending,
              failed: failed,
              delivered: delivered,
              read: read,
              size: 11,
              color: Colors.white,
              errorColor: context.sekitar.danger,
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
    required this.conversationId,
    required this.pending,
    required this.failed,
    required this.delivered,
    required this.read,
    this.onLongPress,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final Map<String, String>? headers;
  final int conversationId;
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
              E2eeService.isEncryptedMedia('${message['body'] ?? ''}')
                  ? _E2eeImage(
                      mediaId: mediaId,
                      headers: headers,
                      conversationId: conversationId,
                      width: 240,
                    )
                  : AppNetworkImage(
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
    final encrypted = E2eeService.isEncryptedMedia('${message['body'] ?? ''}');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (encrypted) {
          openChatMedia(
            context,
            mediaId,
            headers?['Authorization']?.replaceFirst('Bearer ', ''),
            filename: E2eeService.mediaName('${message['body'] ?? ''}'),
            e2eeConversationId: conversationId,
          );
        } else {
          showPhotoViewer(
            context,
            url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
            headers: headers,
          );
        }
      },
      onLongPress: onLongPress,
      child: body,
    );
  }
}

/// Collage of consecutive photos from the same sender (2×2 with +N).
class _ImageGridBubble extends StatelessWidget {
  const _ImageGridBubble({
    super.key,
    required this.messages,
    required this.mine,
    required this.headers,
    required this.conversationId,
    this.onLongPress,
  });

  final List<Map<String, dynamic>> messages;
  final bool mine;
  final Map<String, String>? headers;
  final int conversationId;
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
      final encrypted = E2eeService.isEncryptedMedia('${message['body'] ?? ''}');
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (encrypted) {
            openChatMedia(
              context,
              mediaId,
              headers?['Authorization']?.replaceFirst('Bearer ', ''),
              filename: E2eeService.mediaName('${message['body'] ?? ''}'),
              e2eeConversationId: conversationId,
            );
          } else {
            showPhotoViewer(
              context,
              url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
              headers: headers,
            );
          }
        },
        child: SizedBox(
          width: cell,
          height: cell,
          child: Stack(
            fit: StackFit.expand,
            children: [
              E2eeService.isEncryptedMedia('${message['body'] ?? ''}')
                  ? _E2eeImage(
                      mediaId: mediaId,
                      headers: headers,
                      conversationId: conversationId,
                      width: cell,
                      height: cell,
                    )
                  : AppNetworkImage(
                      url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
                      headers: headers,
                      fit: BoxFit.cover,
                      lowQuality: true,
                      thumbnailWidth: 320,
                      persist: true,
                      errorWidget: const ColoredBox(color: const Color(0x1F000000)),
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
        : GestureDetector(behavior: HitTestBehavior.opaque, onLongPress: onLongPress, child: body);
  }
}

/// Poll message card with live counts and tappable options.
Color scheduleColor(_Cs scheme, DateTime closesAt) {
  final palette = scheme.palette;
  final left = closesAt.difference(DateTime.now());
  if (left.isNegative) return scheme.outline;
  if (left.inHours < 1) return palette.danger;
  if (left.inHours < 24) return palette.warningStrong;
  return scheme.onSurfaceVariant;
}

class _ContactCardContent extends StatelessWidget {
  const _ContactCardContent({
    required this.name,
    required this.handle,
    required this.color,
    required this.dark,
    this.token,
    this.account,
    this.searchQuery,
    this.highlightColor,
    this.isContact = false,
    this.showAdd = false,
    this.adding = false,
    this.onAddContact,
  });

  final String name;
  final String handle;
  final Color color;
  final bool dark;
  final String? token;
  final Map<String, dynamic>? account;
  final String? searchQuery;
  final Color? highlightColor;
  final bool isContact;
  final bool showAdd;
  final bool adding;
  final VoidCallback? onAddContact;

  String _initials() {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    final buffer = StringBuffer();
    for (final part in parts) {
      final runes = part.runes;
      if (runes.isNotEmpty) {
        buffer.write(String.fromCharCode(runes.first).toUpperCase());
      }
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final initials = _initials();
    final fallbackAvatar = Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.20 : 0.16),
        shape: BoxShape.circle,
      ),
      child: initials.isEmpty
          ? Icon(FluentIcons.contact, size: 17, color: color)
          : Text(
              initials,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: color,
              ),
            ),
    );
    return Semantics(
      label: '${UiText.t(context, 'Kontak')}: $name $handle',
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: showAdd ? 236 : 205),
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 9, 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: dark ? 0.13 : 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: dark ? 0.22 : 0.18),
                width: 0.7,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (account != null)
                  AccountTypeAvatar(
                    account: account,
                    radius: 16,
                    token: token,
                    showBadge: false,
                    showStatusDot: true,
                  )
                else
                  fallbackAvatar,
                const SizedBox(width: 7),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HighlightText(
                        name,
                        query: searchQuery ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: color,
                        ),
                        highlightStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: highlightColor ?? color,
                          backgroundColor: (highlightColor ?? color)
                              .withValues(alpha: 0.18),
                        ),
                      ),
                      const SizedBox(height: 1),
                      HighlightText(
                        handle,
                        query: searchQuery ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.2,
                          color: color.withValues(alpha: 0.76),
                        ),
                        highlightStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: highlightColor ?? color,
                          backgroundColor: (highlightColor ?? color)
                              .withValues(alpha: 0.18),
                        ),
                      ),
                    ],
                  ),
                ),
                if (showAdd && onAddContact != null) ...[
                  const SizedBox(width: 6),
                  SizedBox(
                    height: 28,
                    child: FilledButton(
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      onPressed: adding ? null : onAddContact,
                      child: adding
                          ? SizedBox(
                              width: 12,
                              height: 12,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(FluentIcons.add, size: 12),
                                const SizedBox(width: 3),
                                Text(
                                  UiText.t(context, 'Tambah'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
    this.searchQuery,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final bool pending;
  final bool failed;
  final bool delivered;
  final bool read;
  final VoidCallback? onLongPress;
  final ValueChanged<int>? onVote;
  final String? searchQuery;

  Widget _chip(
    BuildContext context,
    _Cs scheme, {
    required IconData icon,
    required String label,
    Color? color,
    bool dark = false,
  }) {
    final fg = color ?? scheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: fg),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            height: 1.1,
            color: fg,
          ),
        ),
      ],
    );
  }

  Widget _option(
    BuildContext context,
    _Cs scheme, {
    required int index,
    required String label,
    required int count,
    required int total,
    required bool voted,
    required bool multiple,
    required bool closed,
    required bool dark,
    required ValueChanged<int>? onVote,
  }) {
    final canVote = onVote != null && !closed;
    final pct = total > 0 ? (count * 100 / total).round() : 0;
    return Semantics(
      button: canVote,
      selected: voted,
      label: '$label $count',
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: canVote ? () => onVote(index) : null,
          builder: (context, states) {
            final hovered = states.isHovered || states.isFocused;
            final pressed = states.isPressed;
            final background = voted
                ? scheme.primary.withValues(
                    alpha: dark ? (pressed ? 0.24 : 0.16) : (pressed ? 0.15 : 0.10),
                  )
                : (pressed || hovered
                    ? scheme.surfaceContainerHighest
                    : Colors.transparent);
            final border = voted
                ? scheme.primary.withValues(alpha: 0.42)
                : (hovered
                    ? scheme.primary.withValues(alpha: 0.30)
                    : scheme.outlineVariant);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: border,
                  width: voted ? 0.9 : 0.7,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        multiple
                            ? (voted
                                ? FluentIcons.checkbox_fill
                                : FluentIcons.checkbox)
                            : (voted
                                ? FluentIcons.radio_btn_on
                                : FluentIcons.radio_btn_off),
                        size: 16,
                        color: voted
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: HighlightText(
                          label,
                          query: searchQuery ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.15,
                            fontWeight:
                                voted ? FontWeight.w600 : FontWeight.w400,
                            color: scheme.onSurface,
                          ),
                          highlightStyle: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                            backgroundColor: scheme.primary.withValues(alpha: 0.16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: voted
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '· $count',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 3,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(
                                alpha: dark ? 0.18 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: pct / 100,
                            child: Container(
                              decoration: BoxDecoration(
                                color: voted
                                    ? scheme.primary
                                    : scheme.primary.withValues(
                                        alpha: dark ? 0.72 : 0.55,
                                      ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final maxWidth = landscape
        ? 500.0
        : (size.width * 0.76).clamp(230.0, 380.0).toDouble();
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
    final anonymous = poll['anonymous'] == true;
    final closesAt = DateTime.tryParse('${poll['closes_at'] ?? ''}')?.toLocal();
    final deadlinePassed = closesAt != null && !closesAt.isAfter(DateTime.now());
    final closed = poll['closed'] == true || deadlinePassed;
    final total = (poll['total_votes'] as num?)?.toInt() ??
        counts.fold<int>(0, (a, b) => a + b);
    final deadlineLabel = closesAt == null
        ? ''
        : '${closesAt.day}/${closesAt.month} '
            '${_wallClock(closesAt.toIso8601String())}';

    final header = Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
      color: scheme.primary.withValues(alpha: dark ? 0.09 : 0.055),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: dark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  FluentIcons.bar_chart_vertical,
                  size: 13,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  UiText.t(context, 'Poll'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: scheme.primary,
                  ),
                ),
              ),
              if (closed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    UiText.t(context, 'Poll ditutup'),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          HighlightText(
            question,
            query: searchQuery ?? '',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.22,
              color: scheme.onSurface,
            ),
            highlightStyle: TextStyle(
              fontWeight: FontWeight.w800,
              color: scheme.primary,
              backgroundColor: scheme.primary.withValues(alpha: 0.16),
            ),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 3,
            children: [
              if (anonymous)
                _chip(
                  context,
                  scheme,
                  icon: FluentIcons.hide,
                  label: UiText.t(context, 'Poll anonim'),
                  dark: dark,
                ),
              if (closesAt != null)
                _chip(
                  context,
                  scheme,
                  icon: FluentIcons.timer,
                  label: deadlineLabel,
                  color: scheduleColor(scheme, closesAt),
                  dark: dark,
                ),
            ],
          ),
        ],
      ),
    );

    final card = Container(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: mine
              ? scheme.primary.withValues(alpha: dark ? 0.38 : 0.28)
              : scheme.outlineVariant,
          width: 0.8,
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 1),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final twoColumns = constraints.maxWidth >= 380;
                Widget item(int i) => _option(
                      context,
                      scheme,
                      index: i,
                      label: options[i],
                      count: i < counts.length ? counts[i] : 0,
                      total: total,
                      voted: myVotes.contains(i),
                      multiple: multiple,
                      closed: closed,
                      dark: dark,
                      onVote: onVote,
                    );
                if (twoColumns) {
                  final itemWidth = (constraints.maxWidth - 4) / 2;
                  return Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < options.length; i++)
                        SizedBox(width: itemWidth, child: item(i)),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 4),
                      item(i),
                    ],
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 7, 4),
            child: Row(
              children: [
                Text(
                  '$total ${UiText.t(context, 'suara')}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  chatMessageTime(message['created_at']),
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (mine) ...[
                  const SizedBox(width: 3),
                  MessageTicks(
                    pending: pending,
                    failed: failed,
                    delivered: delivered,
                    read: read,
                    size: 11,
                    color: scheme.onSurfaceVariant,
                    errorColor: scheme.error,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final bubble = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: card,
      ),
    );
    return onLongPress == null
        ? bubble
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: onLongPress,
            child: bubble,
          );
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
    final scheme = _schemeOf(context);
    return ListenableBuilder(
      listenable: CallService.instance,
      builder: (context, _) {
        final active = CallService.instance.groupCall(conversationId);
        if (active == null) return const SizedBox.shrink();
        final participants = active['participant_count'] ?? 0;
        final joined = active['joined'] == true;
        final video = active['kind'] == 'video';
        return _Surface(color: scheme.primaryContainer, child: GestureDetector(onTap: () => _join(context, active), child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    video ? FluentIcons.video : FluentIcons.phone,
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
                          style: FluentTheme.of(context).typography.caption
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
            )));
      },
    );
  }
}


/// Marketplace order card (warung/jasa) rendered inside the direct chat
/// between the customer's personal account and the provider's business
/// account, mirroring the driver broadcast order card.
/// Chat order card for an automatic driver job; refreshes its status while the
/// conversation stays open so it does not show the status at creation time.
const List<double> _fallbackVoiceBars = [
  0.35, 0.55, 0.42, 0.68, 0.5, 0.3, 0.62, 0.48,
  0.7, 0.38, 0.56, 0.44, 0.64, 0.33, 0.58, 0.46,
  0.72, 0.4, 0.52, 0.36, 0.6, 0.45, 0.66, 0.34,
  0.5, 0.42, 0.58, 0.38,
];

final ValueNotifier<int?> _activeVoiceMediaId = ValueNotifier<int?>(null);

class _VoiceNoteBubble extends StatefulWidget {
  const _VoiceNoteBubble({
    required this.mediaId,
    required this.token,
    required this.color,
    this.waveform = const [],
    this.e2eeConversationId,
  });

  final int mediaId;
  final String? token;
  final Color color;
  final List<int> waveform;
  final int? e2eeConversationId;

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
        if (widget.e2eeConversationId != null) {
          final request = http.Request(
            'GET',
            Uri.parse(AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}')),
          );
          if (token != null && token.isNotEmpty) {
            request.headers['Authorization'] = 'Bearer $token';
          }
          final response = await request.send();
          if (response.statusCode != 200) {
            throw Exception('Media tidak dapat diputar.');
          }
          final encrypted = await response.stream.toBytes();
          final decrypted = E2eeService.decryptBytes(
              widget.e2eeConversationId!, encrypted);
          if (decrypted == null) {
            throw Exception('Kunci rahasia diperlukan untuk membuka media ini.');
          }
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/voice_${widget.mediaId}.m4a');
          await file.writeAsBytes(decrypted, flush: true);
          await _player.setFilePath(file.path);
        } else {
          await _player.setUrl(
            AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}'),
            headers: token == null || token.isEmpty
                ? null
                : {'Authorization': 'Bearer $token'},
          );
        }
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

  void _seekTo(double ratio) {
    final total = _duration.inMilliseconds;
    if (total <= 0) return;
    final clamped = ratio.clamp(0.0, 1.0);
    final target = Duration(milliseconds: (total * clamped).round());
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
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height;
    final waveWidth = wide ? 168.0 : 120.0;
    final total = _duration.inMilliseconds;
    final progress = total > 0
        ? (_position.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    final bars = widget.waveform.isEmpty
        ? _fallbackVoiceBars
        : widget.waveform.map((value) => value / 9.0).toList();
    final timeLabel = () {
      if (total > 0) return '${_fmt(_position)} / ${_fmt(_duration)}';
      if (_duration > Duration.zero) return _fmt(_duration);
      return UiText.t(context, 'Pesan suara');
    }();
    final playTooltip = _playing
        ? UiText.t(context, 'Jeda')
        : UiText.t(context, 'Putar');
    final interactive = color.withValues(alpha: dark ? 0.16 : 0.14);

    Widget playControl = _loading
        ? SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: ProgressRing(strokeWidth: 2, activeColor: color),
            ),
          )
        : Tooltip(
            message: playTooltip,
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _toggle,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.isPressed) {
                    return color.withValues(alpha: dark ? 0.26 : 0.22);
                  }
                  if (states.isHovered || states.isFocused) {
                    return interactive;
                  }
                  return Colors.transparent;
                }),
                foregroundColor: WidgetStatePropertyAll(color),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              icon: Icon(
                _playing ? FluentIcons.pause : FluentIcons.play_solid,
                size: 22,
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 34, height: 34, child: Center(child: playControl)),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeLabel,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 2),
              Semantics(
                slider: true,
                label: UiText.t(context, 'Pesan suara'),
                value: total > 0 ? timeLabel : null,
                child: SizedBox(
                  width: waveWidth,
                  child: VoiceWaveformBar(
                    values: bars,
                    activeColor: color,
                    inactiveColor: color.withValues(
                      alpha: dark ? 0.34 : 0.3,
                    ),
                    progress: progress,
                    height: 26,
                    showPlayhead: _playing || _position > Duration.zero,
                    onSeek: _seekTo,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Downloads and decrypts an E2EE image message in memory.
class _E2eeImage extends StatefulWidget {
  const _E2eeImage({
    required this.mediaId,
    required this.headers,
    required this.conversationId,
    this.width,
    this.height,
  });

  final int mediaId;
  final Map<String, String>? headers;
  final int conversationId;
  final double? width;
  final double? height;

  @override
  State<_E2eeImage> createState() => _E2eeImageState();
}

class _E2eeImageState extends State<_E2eeImage> {
  late Future<Uint8List?> _future = _load();

  Future<Uint8List?> _load() async {
    try {
      final response = await http.get(
        Uri.parse(AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}')),
        headers: widget.headers,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      return E2eeService.decryptBytes(widget.conversationId, response.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: FutureBuilder<Uint8List?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: ProgressRing(strokeWidth: 2),
              ),
            );
          }
          final bytes = snapshot.data;
          if (bytes == null) {
            return Container(
              color: const Color(0x1F000000),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(8),
              child: const Icon(FluentIcons.lock, size: 22),
            );
          }
          return Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          );
        },
      ),
    );
  }
}


class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet({required this.contacts});

  final List<Map<String, dynamic>> contacts;

  @override
  State<_ContactPickerSheet> createState() => _ContactPickerSheetState();
}

class _ContactPickerSheetState extends State<_ContactPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.contacts;
    return widget.contacts.where((account) {
      final name = '${account['display_name'] ?? ''}'.toLowerCase();
      final handle = '${account['handle'] ?? ''}'.toLowerCase();
      return name.contains(q) || handle.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final token = context.read<AuthStore>().api.accessToken;
    final filtered = _filtered;
    final maxHeight = media.height * (landscape ? 0.84 : 0.72);
    final showSearch = widget.contacts.length > 4;

    Widget contactTile(Map<String, dynamic> account, {required bool card}) {
      final name = '${account['display_name'] ?? ''}';
      final handle = '${account['handle'] ?? ''}';
      return Semantics(
        button: true,
        label: name.isEmpty ? '@$handle' : '$name, @$handle',
        child: ExcludeSemantics(
          child: HoverButton(
            onPressed: () => Navigator.of(context).pop(account),
            builder: (context, states) {
              final hovered = states.isHovered || states.isFocused;
              final pressed = states.isPressed;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: pressed
                      ? scheme.surfaceContainerHighest
                      : hovered
                          ? scheme.surfaceContainerHighest
                          : card
                              ? scheme.surfaceContainerLow
                              : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: card
                      ? Border.all(
                          color: hovered
                              ? scheme.primary.withValues(alpha: 0.35)
                              : scheme.outlineVariant,
                          width: 0.7,
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    AccountTypeAvatar(
                      account: account,
                      radius: 19,
                      token: token,
                      showStatusDot: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            '@$handle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.25,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      FluentIcons.send,
                      size: 15,
                      color: hovered
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.contact,
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Kirim Kontak'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${filtered.length}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: Tooltip(
                      message: UiText.t(context, 'Tutup'),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: Icon(
                          FluentIcons.chrome_close,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: SizedBox(
                  height: 36,
                  child: TextBox(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 12.5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    placeholder: UiText.t(context, 'Cari nama atau username…'),
                    placeholderStyle: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                    prefix: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 10),
                      child: Icon(FluentIcons.search, size: 15),
                    ),
                    suffix: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: Tooltip(
                              message: UiText.t(context, 'Hapus'),
                              child: Icon(
                                FluentIcons.clear,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
              ),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.10),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              FluentIcons.contact,
                              size: 24,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            UiText.t(
                              context,
                              'Tidak ada kontak yang cocok',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final twoColumns = constraints.maxWidth >= 420 &&
                              filtered.length >= 4;
                          if (twoColumns) {
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                mainAxisExtent: 54,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) => contactTile(
                                filtered[index],
                                card: true,
                              ),
                            );
                          }
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < filtered.length; i++) ...[
                                contactTile(filtered[i], card: false),
                                if (i < filtered.length - 1)
                                  Container(
                                    height: 0.5,
                                    margin: const EdgeInsetsDirectional.only(
                                      start: 50,
                                    ),
                                    color: scheme.outlineVariant,
                                  ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GifPickResult {
  const _GifPickResult.giphy(this.url) : local = null;
  const _GifPickResult.local(this.local) : url = null;

  final String? url;
  final LocalGif? local;
}

class _GifPickerSheet extends StatefulWidget {
  const _GifPickerSheet();

  @override
  State<_GifPickerSheet> createState() => _GifPickerSheetState();
}

class _GifPickerSheetState extends State<_GifPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  int _loadSeq = 0;
  bool _loading = true;
  bool _failed = false;
  String _query = '';
  String _tab = 'search';
  List<Map<String, String>> _gifs = [];
  List<LocalGif> _customGifs = [];
  bool _customLoading = true;
  bool _customFailed = false;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _load('');
    _loadCustom();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    final seq = ++_loadSeq;
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
        _gifs = [];
      });
    }
    var out = <Map<String, String>>[];
    var failed = false;
    try {
      final data = await context.read<AuthStore>().api.get(
            'gifs/search',
            query: {'q': query.trim()},
          );
      final rows = data['data'];
      if (rows is List) {
        for (final row in rows) {
          if (row is! Map) continue;
          final preview = '${row['preview'] ?? ''}';
          final url = '${row['url'] ?? ''}';
          if (url.isNotEmpty) {
            out.add({
              'preview': preview.isNotEmpty ? preview : url,
              'url': url,
            });
          }
        }
      }
    } catch (_) {
      failed = true;
    }
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      _gifs = out;
      _failed = failed;
      _loading = false;
    });
  }

  Future<void> _loadCustom() async {
    try {
      final items = await CustomGifStore.load();
      if (!mounted) return;
      setState(() {
        _customGifs = items;
        _customLoading = false;
        _customFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _customLoading = false;
        _customFailed = true;
      });
    }
  }

  Future<void> _addCustomGif() async {
    if (_adding) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['gif'],
      withData: kIsWeb,
    );
    final file = result?.files.single;
    if (file == null || !mounted) return;
    setState(() => _adding = true);
    try {
      Uint8List? bytes = file.bytes;
      if (kIsWeb && bytes == null && file.path != null) {
        bytes = await XFile(file.path!).readAsBytes();
      }
      await CustomGifStore.add(
        sourcePath: kIsWeb ? null : file.path,
        bytes: bytes,
        name: file.name,
      );
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'GIF ditambahkan.'));
      await _loadCustom();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Gagal menambahkan GIF.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _removeCustomGif(LocalGif gif) async {
    await CustomGifStore.remove(gif);
    if (mounted) await _loadCustom();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(value);
    });
  }

  Widget _stateMessage(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    Color? accent,
    Widget? action,
  }) {
    final scheme = _schemeOf(context);
    final fg = accent ?? scheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: fg.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: fg),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 10),
              action,
            ],
          ],
        ),
      ),
    );
  }

  int _columnsFor(double width) {
    if (width >= 860) return 6;
    if (width >= 680) return 5;
    if (width >= 500) return 4;
    return 3;
  }

  Widget _tabButton(
    BuildContext context,
    String value,
    IconData icon,
    String label,
  ) {
    final scheme = _schemeOf(context);
    final selected = _tab == value;
    return SizedBox(
      height: 32,
      child: ToggleButton(
        checked: selected,
        onChanged: (_) => setState(() => _tab = value),
        style: ToggleButtonThemeData(
          checkedButtonStyle: _buttonStyle(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: scheme.primary),
            ),
          ),
          uncheckedButtonStyle: _buttonStyle(
            backgroundColor: scheme.surfaceContainerLow,
            foregroundColor: scheme.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gridTile({
    required BuildContext context,
    required Widget child,
    required VoidCallback onTap,
    Widget? overlay,
  }) {
    final scheme = _schemeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: 'GIF',
          child: ExcludeSemantics(
            child: HoverButton(
              onPressed: onTap,
              builder: (context, states) {
                final hovered = states.isHovered || states.isFocused;
                return AnimatedScale(
                  scale: states.isPressed ? 0.97 : 1,
                  duration: const Duration(milliseconds: 100),
                  curve: Curves.easeOut,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: hovered
                            ? scheme.primary.withValues(alpha: 0.55)
                            : Colors.transparent,
                        width: 1.2,
                      ),
                    ),
                    padding: const EdgeInsets.all(1),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: child,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (overlay != null) overlay,
      ],
    );
  }

  Widget _skeletonGrid(_Cs scheme, int columns) {
    return Stack(
      children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemCount: columns * 3,
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const Center(child: ProgressRing()),
      ],
    );
  }

  Widget _errorPlaceholder(BuildContext context, VoidCallback onRetry) {
    return _stateMessage(
      context,
      icon: FluentIcons.error_badge,
      title: UiText.t(context, 'Gagal memuat GIF.'),
      accent: _schemeOf(context).error,
      action: SizedBox(
        height: 34,
        child: Button(
          style: _buttonStyle(
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: onRetry,
          child: Text(
            UiText.t(context, 'Coba lagi'),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }

  Widget _addButton(BuildContext context, {bool compact = false}) {
    final scheme = _schemeOf(context);
    final busy = _adding;
    return SizedBox(
      height: compact ? 34 : 32,
      child: FilledButton(
        style: _buttonStyle(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 10),
        ),
        onPressed: busy ? null : _addCustomGif,
        child: busy
            ? SizedBox(
                width: 14,
                height: 14,
                child: ProgressRing(strokeWidth: 2, activeColor: scheme.onPrimary),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    UiText.t(context, 'Tambah GIF'),
                    style: TextStyle(
                      fontSize: compact ? 12 : 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _searchGrid(
    BuildContext context,
    _Cs scheme,
    int columns,
  ) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: _gifs.length,
      itemBuilder: (context, index) {
        final gif = _gifs[index];
        return _gridTile(
          context: context,
          onTap: () => Navigator.of(context).pop(
            _GifPickResult.giphy(gif['url'] ?? ''),
          ),
          child: AppNetworkImage(
            url: gif['preview'] ?? '',
            fit: BoxFit.cover,
            lowQuality: true,
            thumbnailWidth: 300,
            errorWidget: ColoredBox(
              color: scheme.surfaceContainerHigh,
              child: Center(
                child: Icon(
                  FluentIcons.gif,
                  size: 26,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _customGrid(BuildContext context, _Cs scheme, int columns) {
    Widget errorPlaceholder() => ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Center(
            child: Icon(
              FluentIcons.gif,
              size: 26,
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: _customGifs.length,
      itemBuilder: (context, index) {
        final gif = _customGifs[index];
        Widget image;
        if (gif.bytesBase64 != null) {
          try {
            image = Image.memory(
              base64Decode(gif.bytesBase64!),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => errorPlaceholder(),
            );
          } catch (_) {
            image = errorPlaceholder();
          }
        } else {
          image = Image.file(
            File(gif.path!),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => errorPlaceholder(),
          );
        }
        return _gridTile(
          context: context,
          onTap: () => Navigator.of(context).pop(
            _GifPickResult.local(gif),
          ),
          child: image,
          overlay: PositionedDirectional(
            top: 4,
            end: 4,
            child: SizedBox(
              width: 24,
              height: 24,
              child: Tooltip(
                message: UiText.t(context, 'Hapus'),
                child: IconButton(
                  onPressed: () => _removeCustomGif(gif),
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                    backgroundColor: WidgetStatePropertyAll(
                      Colors.black.withValues(alpha: 0.5),
                    ),
                    foregroundColor: const WidgetStatePropertyAll(Colors.white),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  icon: const Icon(FluentIcons.delete, size: 13),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final sheetHeight = media.height * (landscape ? 0.84 : 0.72);
    return SafeArea(
      top: false,
      child: SizedBox(
        width: double.infinity,
        height: sheetHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _tabButton(
                                context,
                                'search',
                                FluentIcons.search,
                                UiText.t(context, 'GIF'),
                              ),
                              const SizedBox(width: 6),
                              _tabButton(
                                context,
                                'custom',
                                FluentIcons.gif,
                                UiText.t(context, 'GIF Saya'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_tab == 'custom') ...[
                        const SizedBox(width: 6),
                        _addButton(context),
                      ],
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: Tooltip(
                          message: UiText.t(context, 'Tutup'),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: const ButtonStyle(
                              padding: WidgetStatePropertyAll(EdgeInsets.zero),
                            ),
                            icon: Icon(
                              FluentIcons.chrome_close,
                              size: 17,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_tab == 'search') ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: TextBox(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 13),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        placeholder: UiText.t(context, 'Cari GIF'),
                        placeholderStyle: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                        prefix: const Padding(
                          padding: EdgeInsetsDirectional.only(start: 10),
                          child: Icon(FluentIcons.search, size: 16),
                        ),
                        suffix: _query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _controller.clear();
                                  _debounce?.cancel();
                                  setState(() => _query = '');
                                  _load('');
                                },
                                icon: Tooltip(
                                  message: UiText.t(context, 'Hapus'),
                                  child: Icon(
                                    FluentIcons.clear,
                                    size: 15,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                        onChanged: _onQueryChanged,
                        onSubmitted: (value) {
                          _debounce?.cancel();
                          _load(value);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = _columnsFor(constraints.maxWidth);
                  if (_tab == 'custom') {
                    if (_customLoading) return _skeletonGrid(scheme, columns);
                    if (_customFailed) {
                      return _errorPlaceholder(context, _loadCustom);
                    }
                    if (_customGifs.isEmpty) {
                      return _stateMessage(
                        context,
                        icon: FluentIcons.gif,
                        title: UiText.t(context, 'Belum ada GIF kustom.'),
                        action: _addButton(context, compact: true),
                      );
                    }
                    return _customGrid(context, scheme, columns);
                  }
                  if (_loading) return _skeletonGrid(scheme, columns);
                  if (_failed) {
                    return _errorPlaceholder(context, () => _load(_query));
                  }
                  if (_gifs.isEmpty) {
                    return _stateMessage(
                      context,
                      icon: FluentIcons.gif,
                      title: UiText.t(context, 'Belum ada GIF.'),
                      subtitle: UiText.t(context, 'Coba kata kunci lain.'),
                    );
                  }
                  return _searchGrid(context, scheme, columns);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _ChatRoomMenuButton extends StatefulWidget {
  const _ChatRoomMenuButton({
    required this.tooltip,
    required this.onSelected,
    required this.items,
  });
  final String tooltip;
  final ValueChanged<String> onSelected;
  final List<({String value, IconData icon, String label})> items;
  @override
  State<_ChatRoomMenuButton> createState() => _ChatRoomMenuButtonState();
}

class _ChatRoomMenuButtonState extends State<_ChatRoomMenuButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: Tooltip(
        message: widget.tooltip,
        child: IconButton(
          icon: const Icon(FluentIcons.more_vertical, size: 20),
          onPressed: () {
            _controller.showFlyout<void>(
              builder: (flyoutContext) => appMenuFlyout(
                items: [
                  for (final item in widget.items)
                    MenuFlyoutItem(
                      leading: Icon(item.icon, size: 16),
                      text: Text(item.label),
                      onPressed: () {
                        Flyout.of(flyoutContext).close();
                        widget.onSelected(item.value);
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TimeValue {
  const _TimeValue(this.hour, this.minute);
  factory _TimeValue.fromDateTime(DateTime value) =>
      _TimeValue(value.hour, value.minute);
  final int hour;
  final int minute;
  String format(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context)?.toString() ?? 'en';
    return DateFormat.Hm(locale).format(DateTime(2000, 1, 1, hour, minute));
  }
}

Future<DateTime?> _showFluentDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) async {
  final firstDayLimit = DateTime(firstDate.year, firstDate.month, firstDate.day);
  final lastDayLimit = DateTime(lastDate.year, lastDate.month, lastDate.day);
  var selected = DateTime(initialDate.year, initialDate.month, initialDate.day);
  if (selected.isBefore(firstDayLimit)) selected = firstDayLimit;
  if (selected.isAfter(lastDayLimit)) selected = lastDayLimit;
  var shown = DateTime(selected.year, selected.month, 1);

  final ok = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final scheme = _schemeOf(dialogContext);
        final locale = Localizations.localeOf(dialogContext).toLanguageTag();
        final monthLabel = DateFormat.yMMMM(locale).format(shown);
        final monday = DateTime(2024, 1, 1);
        final weekdays = [
          for (var i = 0; i < 7; i++)
            DateFormat.E(locale).format(monday.add(Duration(days: i))),
        ];
        final firstDay = DateTime(shown.year, shown.month, 1);
        final leading = (firstDay.weekday - 1) % 7;
        final daysInMonth = DateTime(shown.year, shown.month + 1, 0).day;
        final rows = ((leading + daysInMonth + 6) ~/ 7);
        final today = DateTime.now();
        final todayDate = DateTime(today.year, today.month, today.day);
        final canPrev = DateTime(shown.year, shown.month, 1)
            .isAfter(DateTime(firstDayLimit.year, firstDayLimit.month, 1));
        final canNext = DateTime(shown.year, shown.month, 1)
            .isBefore(DateTime(lastDayLimit.year, lastDayLimit.month, 1));
        final compact = MediaQuery.sizeOf(dialogContext).height < 520;
        final cellHeight = compact ? 24.0 : 32.0;
        final circleSize = compact ? 22.0 : 28.0;
        final dayFont = compact ? 11.5 : 12.5;

        Widget navButton(IconData icon, VoidCallback? onPressed) {
          return SizedBox(
            width: compact ? 26 : 30,
            height: compact ? 26 : 30,
            child: IconButton(
              onPressed: onPressed,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              icon: Icon(
                icon,
                size: 16,
                color: onPressed == null
                    ? scheme.onSurfaceVariant.withValues(alpha: 0.35)
                    : scheme.onSurfaceVariant,
              ),
            ),
          );
        }

        Widget dayCell(int index) {
          final day = index - leading + 1;
          if (day < 1 || day > daysInMonth) {
            return Expanded(child: SizedBox(height: cellHeight));
          }
          final date = DateTime(shown.year, shown.month, day);
          final enabled =
              !date.isBefore(firstDayLimit) && !date.isAfter(lastDayLimit);
          final selectedDay = date == selected;
          final isToday = date == todayDate;
          return Expanded(
            child: SizedBox(
              height: cellHeight,
              child: HoverButton(
                onPressed: enabled
                    ? () => setDialogState(() => selected = date)
                    : null,
                builder: (context, states) {
                  final hovered =
                      enabled && (states.isHovered || states.isFocused);
                  final pressed = enabled && states.isPressed;
                  return Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 110),
                      width: circleSize,
                      height: circleSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selectedDay
                            ? scheme.primary
                            : pressed
                                ? scheme.primary.withValues(alpha: 0.22)
                                : hovered
                                    ? scheme.surfaceContainerHighest
                                    : Colors.transparent,
                        border: isToday && !selectedDay
                            ? Border.all(color: scheme.primary, width: 1)
                            : null,
                      ),
                      child: Text(
                        '$day',
                        style: TextStyle(
                          fontSize: dayFont,
                          fontWeight:
                              selectedDay || isToday ? FontWeight.w600 : FontWeight.w400,
                          color: selectedDay
                              ? scheme.onPrimary
                              : enabled
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant
                                      .withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        }

        return AppAlertDialog(
          title: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.calendar,
                  size: 16,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Pilih tanggal'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    navButton(
                      FluentIcons.chevron_left,
                      canPrev
                          ? () => setDialogState(() {
                                shown = DateTime(shown.year, shown.month - 1, 1);
                              })
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        monthLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    navButton(
                      FluentIcons.chevron_right,
                      canNext
                          ? () => setDialogState(() {
                                shown = DateTime(shown.year, shown.month + 1, 1);
                              })
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    for (final weekday in weekdays)
                      Expanded(
                        child: Center(
                          child: Text(
                            weekday,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                for (var row = 0; row < rows; row++)
                  Row(
                    children: [
                      for (var col = 0; col < 7; col++)
                        dayCell(row * 7 + col),
                    ],
                  ),
              ],
            ),
            ),
          ),
          actions: [
            SizedBox(
              height: 34,
              child: Button(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(
                  UiText.t(dialogContext, 'Batal'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            SizedBox(
              height: 34,
              child: FilledButton(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  UiText.t(dialogContext, 'OK'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  return ok == true ? selected : null;
}

Future<_TimeValue?> _showFluentTimePicker({
  required BuildContext context,
  required _TimeValue initialTime,
}) async {
  var hour = initialTime.hour;
  var minute = initialTime.minute;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final scheme = _schemeOf(dialogContext);
        final preview =
            '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        return AppAlertDialog(
          title: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.clock,
                  size: 16,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Pilih jam'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 240,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  preview,
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ComboBox<int>(
                          value: hour,
                          items: [
                            for (var h = 0; h < 24; h++)
                              ComboBoxItem(
                                value: h,
                                child: Text(
                                  h.toString().padLeft(2, '0'),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => hour = value);
                            }
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        ':',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ComboBox<int>(
                          value: minute,
                          items: [
                            for (var m = 0; m < 60; m++)
                              ComboBoxItem(
                                value: m,
                                child: Text(
                                  m.toString().padLeft(2, '0'),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => minute = value);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            SizedBox(
              height: 34,
              child: Button(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(
                  UiText.t(dialogContext, 'Batal'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            SizedBox(
              height: 34,
              child: FilledButton(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  UiText.t(dialogContext, 'OK'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  return ok == true ? _TimeValue(hour, minute) : null;
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  SekitarColors get palette => _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _t.accentColor.normal;
  Color get tertiaryContainer => _t.accentColor.normal
      .withValues(alpha: _t.brightness == Brightness.dark ? 0.22 : 0.12);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


ButtonStyle _buttonStyle({
  Color? backgroundColor, Color? disabledBackgroundColor, Color? disabledForegroundColor, Color? foregroundColor, Size? minimumSize, EdgeInsetsGeometry? padding, VisualDensity? visualDensity, OutlinedBorder? shape,
}) {
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith((states) => states.isDisabled ? disabledForegroundColor : foregroundColor),
    backgroundColor: WidgetStateProperty.resolveWith((states) => states.isDisabled ? disabledBackgroundColor : backgroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    shape: shape != null ? WidgetStatePropertyAll(shape) : null,
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}

Widget _iconBtn({
  BoxConstraints? constraints, required Widget icon, double? iconSize, VoidCallback? onPressed, EdgeInsetsGeometry? padding, ButtonStyle? style, String? tooltip, VisualDensity? visualDensity,
}) {
  Widget themed = icon;
  if (icon is Icon) {
    themed = Icon(icon.icon,
        size: iconSize ?? icon.size,
        color: icon.color,
        semanticLabel: icon.semanticLabel);
  }
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
    style: style,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}

Widget _iconBtnFilled({
  BoxConstraints? constraints, required Widget icon, double? iconSize, VoidCallback? onPressed, EdgeInsetsGeometry? padding, ButtonStyle? style, VisualDensity? visualDensity,
}) {
  return Builder(builder: (context) {
    final theme = FluentTheme.of(context);
    final base = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(theme.accentColor.normal),
      foregroundColor: WidgetStatePropertyAll(theme.accentColor.basedOnLuminance()),
    );
    return _iconBtn(icon: icon, onPressed: onPressed, iconSize: iconSize, style: base.merge(style));
  });
}

class _Surface extends StatelessWidget {
  const _Surface({this.child, this.color});
  final Widget? child;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final bg = color ?? Colors.transparent;
    BoxDecoration dec;
    dec = BoxDecoration(color: bg);
    return Container(
      child: child,
      decoration: dec,
    );
  }
}
