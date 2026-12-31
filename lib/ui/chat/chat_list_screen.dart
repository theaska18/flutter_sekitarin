import 'dart:async';
import 'dart:convert';

import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ws_client.dart';
import '../../services/message_sound.dart';
import '../../services/call_service.dart';
import '../../state/auth_store.dart';
import '../calls/call_log_screen.dart';
import '../contacts/contacts_screen.dart';
import '../../state/chat_cache.dart';
import '../../state/chat_presence.dart';
import '../../state/order_navigation.dart';
import '../../state/web_nav_memory.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../../state/search_focus.dart';
import '../../state/social_events.dart';
import '../widgets/app_search_field.dart';
import '../widgets/block_account_action.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/group_avatar.dart';
import '../widgets/message_ticks.dart';
import '../widgets/highlight_text.dart';
import '../widgets/inline_message.dart';
import 'chat_room_screen.dart';
import 'new_chat_sheet.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

/// Bumped by the shell whenever the Chat tab is opened so the list reloads
/// unread counts after messages arrive in the background.
final ValueNotifier<int> chatListRefreshTick = ValueNotifier<int>(0);

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({
    super.key,
    this.active = true,
    this.onOpenConversation,
    this.selectedConversationId,
    this.onConversationRemoved,
  });

  final bool active;

  /// Incremented from the tablet empty pane to open the new-chat sheet.
  static final ValueNotifier<int> newChatRequests = ValueNotifier<int>(0);

  /// When set (tablet two-pane layout) the room is shown beside the list
  /// instead of being pushed as a new route.
  final void Function(Map<String, dynamic> conversation)? onOpenConversation;

  /// Conversation currently shown in the right-hand pane (highlighted row).
  final int? selectedConversationId;

  /// Called when the open conversation no longer exists (deleted, left, or
  /// hidden) so the tablet pane can close it.
  final void Function(int conversationId)? onConversationRemoved;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final GlobalKey _filterKey = GlobalKey();
  double _filterHeight = 92;
  List<Map<String, dynamic>> _items = [];
  Set<int> _activeOrderConversations = {};
  DateTime? _ordersQueriedAt;
  bool _loading = true;
  String? _error;
  final TextEditingController _filterController = TextEditingController();
  String _query = '';
  String _scope = 'all';
  final Set<int> _archived = {};
  bool _showArchived = false;
  final Map<int, Map<int, String>> _typingUsers = {};
  final Map<String, Timer> _typingTimers = {};
  final Set<int> _subscribed = {};
  final Set<int> _contactAccountIds = {};
  final Set<int> _blockedAccountIds = {};
  StreamSubscription? _wsSub;
  Timer? _reloadDebounce;
  Timer? _presencePoll;
  Timer? _deliveredTimer;
  final Map<int, Set<int>> _pendingDelivered = {};
  bool _paused = false;
  bool _hasLiveLocation = false;
  late final WsClient _ws;
  late final AnimationController _livePulse;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    chatListRefreshTick.addListener(_load);
    ChatListScreen.newChatRequests.addListener(_onNewChatRequest);
    blockedAccountsRevision.addListener(_onBlocksChanged);
    ChatDrafts.revision.addListener(_onDraftsChanged);
    _ws = context.read<AuthStore>().ws;
    _livePulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _wsSub = _ws.events.listen(_onWsEvent);
    _loadArchived();
    CallService.instance.addListener(_onCallStateChanged);
    if (widget.active) _startPresencePoll();
    _load();
  }

  Future<void> _loadArchived() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('sekitar_archived_chats');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List && mounted) {
        setState(() {
          _archived
            ..clear()
            ..addAll(decoded.whereType<num>().map((e) => e.toInt()));
        });
      }
    } catch (_) {}
  }

  Future<void> _saveArchived() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('sekitar_archived_chats', jsonEncode(_archived.toList()));
    } catch (_) {}
  }

  void _onCallStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant ChatListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    _syncLivePulse();
    if (widget.active) {
      _load();
      _startPresencePoll();
    } else {
      _presencePoll?.cancel();
      _presencePoll = null;
    }
  }

  void _startPresencePoll() {
    if (_paused) return;
    // Bukan polling data: hanya menyegarkan titik online/offline.
    _presencePoll ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => _load(includeContacts: false),
    );
  }

  void _syncLivePulse() {
    final shouldPulse = _hasLiveLocation && widget.active && !_paused;
    if (shouldPulse) {
      if (!_livePulse.isAnimating) {
        _livePulse.repeat(reverse: true);
      }
    } else {
      _livePulse.stop();
      _livePulse.value = 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _presencePoll?.cancel();
      _presencePoll = null;
      _syncLivePulse();
    } else if (state == AppLifecycleState.resumed) {
      _paused = false;
      _syncLivePulse();
      if (widget.active) {
        _load();
        _startPresencePoll();
      }
    }
  }

  @override
  void dispose() {
    searchFocusMode.value = false;
    _filterController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    chatListRefreshTick.removeListener(_load);
    ChatListScreen.newChatRequests.removeListener(_onNewChatRequest);
    blockedAccountsRevision.removeListener(_onBlocksChanged);
    ChatDrafts.revision.removeListener(_onDraftsChanged);
    CallService.instance.removeListener(_onCallStateChanged);
    _livePulse.dispose();
    _wsSub?.cancel();
    _reloadDebounce?.cancel();
    _presencePoll?.cancel();
    _deliveredTimer?.cancel();
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    for (final id in _subscribed) {
      _ws.unsubscribe(id);
    }
    super.dispose();
  }

  void _onDraftsChanged() {
    if (mounted) setState(() {});
  }

  void _syncSubscriptions() {
    final ids =
        _items.map((item) => item['conversation_id']).whereType<int>().toSet();
    for (final id in _subscribed.difference(ids).toList()) {
      _ws.unsubscribe(id);
      _subscribed.remove(id);
      _typingUsers.remove(id);
    }
    for (final id in ids.difference(_subscribed).toList()) {
      _ws.subscribe(id);
      _subscribed.add(id);
    }
  }

  void _clearTyping(int conversationId, [int? userId]) {
    if (userId == null) {
      _typingUsers.remove(conversationId);
      _typingTimers.removeWhere((key, timer) {
        if (!key.startsWith('$conversationId:')) return false;
        timer.cancel();
        return true;
      });
    } else {
      _typingUsers[conversationId]?.remove(userId);
      if (_typingUsers[conversationId]?.isEmpty == true) {
        _typingUsers.remove(conversationId);
      }
    }
    if (mounted) setState(() {});
  }

  String _orderPreviewText(BuildContext context, Map<String, dynamic> order) {
    final kind = '${order['kind'] ?? ''}';
    final status = '${order['status'] ?? ''}';
    final active = order['active'] == true;
    String statusLabel;
    if (kind == 'broadcast') {
      statusLabel = broadcastStatusLabel(context, {
        'status': status,
        'kind': order['job_kind'] ?? 'delivery',
      });
    } else if (kind == 'chat') {
      statusLabel = switch (status) {
        'mengirim' => UiText.t(context, 'Mengirim'),
        'terkirim' => UiText.t(context, 'Terkirim'),
        'ditawar' => UiText.t(context, 'Ditawar'),
        'disetujui' => UiText.t(context, 'Disetujui'),
        'selesai' => UiText.t(context, 'Selesai'),
        'dibatalkan' => UiText.t(context, 'Dibatalkan'),
        _ => status,
      };
    } else {
      statusLabel = orderStatusLabel(status);
    }
    final code = '${order['code'] ?? ''}'.trim();
    final amount = formatMoney(
      '${order['currency'] ?? 'IDR'}',
      (order['amount'] as num?) ?? 0,
    );
    return [
      if (code.isNotEmpty) code,
      if (active) UiText.t(context, 'Order aktif'),
      if (statusLabel.isNotEmpty) statusLabel,
      if (amount.isNotEmpty) amount,
    ].join(' · ');
  }

  void _sortItems() {
    int pinned(Map<String, dynamic> item) => item['pinned'] == true ? 1 : 0;
    DateTime at(Map<String, dynamic> item) {
      final messageAt = DateTime.tryParse('${item['last_message_at'] ?? ''}');
      final order = item['last_order'];
      final orderAt = order is Map
          ? DateTime.tryParse('${order['created_at'] ?? ''}')
          : null;
      if (messageAt != null && orderAt != null) {
        return messageAt.isAfter(orderAt) ? messageAt : orderAt;
      }
      return messageAt ??
          orderAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
    }
    _items.sort((a, b) {
      final byPinned = pinned(b).compareTo(pinned(a));
      if (byPinned != 0) return byPinned;
      return at(b).compareTo(at(a));
    });
  }

  /// Updates the conversation preview from a WebSocket event instead of
  /// reloading the whole list, which made the list flash/jump after sending
  /// a message.
  bool _applyPreviewEvent(
    String name,
    int conversationId,
    Map<String, dynamic> payload,
  ) {
    final index =
        _items.indexWhere((item) => item['conversation_id'] == conversationId);
    if (index < 0) return false;
    final item = _items[index];
    if (name == 'message.created') {
      final myId = context.read<AuthStore>().user?['user_id'];
      final mine = payload['sender_user_id'] == myId;
      item['last_message'] = payload;
      item['last_message_at'] = payload['created_at'];
      if (!mine && ChatPresence.activeConversationId != conversationId) {
        item['unread_count'] = ((item['unread_count'] as int?) ?? 0) + 1;
      }
      _items.removeAt(index);
      _items.add(item);
      _sortItems();
      setState(() {});
      return true;
    }
    final last = item['last_message'];
    if (last is! Map) return false;
    if (name == 'messages.delivered') {
      final ids = payload['message_ids'];
      if (ids is List && ids.contains(last['message_id'])) {
        last['delivered_count'] = 1;
        setState(() {});
        return true;
      }
      return false;
    }
    if (name == 'read.updated') {
      final readId = payload['message_id'];
      final lastId = last['message_id'];
      if (readId is int && lastId is int && lastId <= readId) {
        last['delivered_count'] = 1;
        last['read_count'] = 1;
        setState(() {});
        return true;
      }
    }
    if (name == 'message.deleted') {
      if (last['message_id'] == payload['message_id']) {
        last['deleted_at'] =
            payload['deleted_at'] ?? DateTime.now().toIso8601String();
        last['body'] = null;
        last['media_id'] = null;
        setState(() {});
        return true;
      }
    }
    return false;
  }

  void _queueDelivered(int conversationId, int messageId) {
    _pendingDelivered.putIfAbsent(conversationId, () => <int>{}).add(messageId);
    _deliveredTimer?.cancel();
    _deliveredTimer = Timer(const Duration(milliseconds: 300), () async {
      final pending = Map<int, Set<int>>.from(_pendingDelivered);
      _pendingDelivered.clear();
      final api = context.read<AuthStore>().api;
      for (final entry in pending.entries) {
        try {
          await api.post('conversations/${entry.key}/delivered', {
            'message_ids': entry.value.toList(),
          });
        } catch (_) {
          // Best effort; the next GET will mark it delivered.
        }
      }
    });
  }

  void _onWsEvent(Map<String, dynamic> event) {
    final name = '${event['event']}';
    if (name == 'conversation.revived') {
      // A deleted direct chat came back because the contact sent a message.
      if (!_paused) {
        _load();
      }
      return;
    }
    if (name == 'chat_order.updated' ||
        name == 'broadcast.updated' ||
        name == 'order.updated') {
      if (!_paused) _loadActiveOrderConversations(force: true);
      return;
    }
    final conversationId = event['conversation_id'];
    if (conversationId is! int) return;
    if (name == 'message.created') {
      _clearTyping(conversationId);
      if (_paused) return;
      if (ChatPresence.activeConversationId != conversationId) {
        MessageSound.play();
      }
      final payload = event['payload'];
      if (payload is Map) {
        final message = Map<String, dynamic>.from(payload);
        final myId = context.read<AuthStore>().user?['user_id'];
        if (message['sender_user_id'] != myId && message['message_id'] is int) {
          _queueDelivered(conversationId, message['message_id'] as int);
        }
        if (_applyPreviewEvent(name, conversationId, message)) return;
      }
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 350), _load);
      return;
    }
    if (name == 'messages.delivered' ||
        name == 'read.updated' ||
        name == 'message.deleted') {
      final payload = event['payload'];
      if (payload is Map) {
        _applyPreviewEvent(
          name,
          conversationId,
          Map<String, dynamic>.from(payload),
        );
      }
      return;
    }
    if (name == 'conversation.updated' ||
        name == 'live_location.updated' ||
        name == 'live_location.stopped') {
      if (!_paused) _load();
      return;
    }
    if (name != 'typing') return;
    final payload = event['payload'];
    if (payload is! Map) return;
    final userId = payload['user_id'];
    if (userId is! int) return;
    if (userId == context.read<AuthStore>().user?['user_id']) return;
    final typing = payload['is_typing'] == true;
    final displayName =
        '${payload['display_name'] ?? UiText.t(context, 'Seseorang')}';
    final key = '$conversationId:$userId';
    _typingTimers[key]?.cancel();
    if (!typing) {
      _typingTimers.remove(key);
      _clearTyping(conversationId, userId);
      return;
    }
    _typingUsers.putIfAbsent(conversationId, () => {})[userId] = displayName;
    _typingTimers[key] = Timer(const Duration(seconds: 4), () {
      _typingTimers.remove(key);
      _clearTyping(conversationId, userId);
    });
    if (mounted) setState(() {});
  }

  void _onBlocksChanged() {
    if (mounted) _load();
  }

  Future<void> _load({bool includeContacts = true}) async {
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get('conversations');
      final contacts = <int>{};
      final blocked = <int>{};
      try {
        final blockData = await api.get('blocks');
        if (blockData is Map && blockData['data'] is List) {
          for (final item in blockData['data'] as List) {
            if (item is Map && item['account_id'] is int) {
              blocked.add(item['account_id'] as int);
            }
          }
        }
      } catch (_) {
        // Blocked list is best-effort; the chat list still loads.
      }
      if (includeContacts) {
        try {
          final contactData = await api.get('contacts');
          if (contactData is Map && contactData['data'] is List) {
            for (final item in contactData['data'] as List) {
              if (item is Map && item['account_id'] is int) {
                contacts.add(item['account_id'] as int);
              }
            }
          }
        } catch (_) {
          // Contact status is best-effort.
        }
      }
      if (!mounted) return;
      setState(() {
        _error = null;
        if (includeContacts) {
          _contactAccountIds
            ..clear()
            ..addAll(contacts);
        }
        _blockedAccountIds
          ..clear()
          ..addAll(blocked);
        _items = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .where((item) {
                  if (item['type'] == 'group') return true;
                  final peer = item['peer'];
                  final peerId =
                      peer is Map ? peer['account_id'] : null;
                  return peerId is! int || !blocked.contains(peerId);
                })
                .toList()
            : [];
        _hasLiveLocation = _items.any(
          (item) => ((item['live_location_count'] as int?) ?? 0) > 0,
        );
      });
      _syncLivePulse();
      if (includeContacts) _loadActiveOrderConversations();
      final selectedId = widget.selectedConversationId;
      if (selectedId != null &&
          !_items.any((item) => item['conversation_id'] == selectedId)) {
        widget.onConversationRemoved?.call(selectedId);
      }
      _syncSubscriptions();
      CallService.instance.syncConversations(_items);
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Marks conversations that currently hold an active order (chat order or
  /// automatic driver job) so the message list can flag them.
  Future<void> _loadActiveOrderConversations({bool force = false}) async {
    final nowTime = DateTime.now();
    if (!force &&
        _ordersQueriedAt != null &&
        nowTime.difference(_ordersQueriedAt!) < const Duration(seconds: 15)) {
      return;
    }
    _ordersQueriedAt = nowTime;
    final api = context.read<AuthStore>().api;
    final active = <int>{};
    const chatStatuses = [
      'mengirim', 'terkirim', 'ditawar', 'disetujui', 'batal_diminta'
    ];
    for (final query in [
      {'role': 'requester', 'limit': '50'},
      {'limit': '50'},
    ]) {
      try {
        final data = await api.get('me/chat-orders', query: query);
        if (data is Map && data['data'] is List) {
          for (final row in (data['data'] as List).whereType<Map>()) {
            if (!chatStatuses.contains('${row['status']}')) continue;
            final cid = row['conversation_id'];
            if (cid is int) active.add(cid);
          }
        }
      } catch (_) {}
    }
    const jobStatuses = [
      'ditugaskan', 'menuju_pickup', 'diambil', 'mengantar'
    ];
    final pairs = <String>{};
    for (final path in ['broadcast/requester', 'broadcast/mine']) {
      try {
        final data = await api.get(path);
        if (data is Map && data['data'] is List) {
          for (final row in (data['data'] as List).whereType<Map>()) {
            if (!jobStatuses.contains('${row['status']}')) continue;
            final requester = row['requester'];
            final a = requester is Map ? requester['account_id'] : null;
            final b = row['driver_account_id'];
            if (a is int && b is int) {
              pairs.add('${a < b ? a : b}-${a < b ? b : a}');
            }
          }
        }
      } catch (_) {}
    }
    if (pairs.isNotEmpty) {
      for (final item in _items) {
        final my = item['my_account'];
        final peer = item['peer'];
        final a = my is Map ? my['account_id'] : null;
        final b = peer is Map ? peer['account_id'] : null;
        if (a is int && b is int &&
            pairs.contains('${a < b ? a : b}-${a < b ? b : a}')) {
          final cid = item['conversation_id'];
          if (cid is int) active.add(cid);
        }
      }
    }
    if (!mounted) return;
    if (active.length == _activeOrderConversations.length &&
        active.containsAll(_activeOrderConversations)) {
      return;
    }
    setState(() => _activeOrderConversations = active);
  }

  Future<void> _chatAction(Map<String, dynamic> item, String action) async {
    final conversationId = item['conversation_id'] as int?;
    if (conversationId == null) return;
    final isGroup = item['type'] == 'group';
    if (action == 'archive') {
      setState(() {
        if (_archived.contains(conversationId)) {
          _archived.remove(conversationId);
        } else {
          _archived.add(conversationId);
        }
      });
      await _saveArchived();
      return;
    }
    if (action == 'pin') {
      try {
        await context.read<AuthStore>().api.post(
          'conversations/$conversationId/pin',
          {'pinned': item['pinned'] != true},
        );
        await _load();
      } catch (error) {
        if (mounted) showErrorSnack(context, error);
      }
      return;
    }
    if (action == 'mute') {
      try {
        await context.read<AuthStore>().api.post(
          'conversations/$conversationId/mute',
          {'muted': item['muted'] != true},
        );
        await _load();
      } catch (error) {
        if (mounted) showErrorSnack(context, error);
      }
      return;
    }
    if (action == 'block') {
      final peer = item['peer'];
      final accountId = peer is Map ? peer['account_id'] : null;
      if (accountId is! int) return;
      final name = peer is Map
          ? '${peer['display_name'] ?? peer['handle'] ?? ''}'
          : '';
      final blocked = await blockAccountWithConfirmation(
        context,
        accountId,
        name: name,
      );
      if (blocked && mounted) {
        setState(() {
          _items.removeWhere((row) {
            final rowPeer = row['peer'];
            return rowPeer is Map && rowPeer['account_id'] == accountId;
          });
        });
      }
      return;
    }
    if (action == 'add_contact') {
      final accountId =
          item['peer'] is Map ? (item['peer'] as Map)['account_id'] : null;
      if (accountId is! int) return;
      try {
        await context.read<AuthStore>().api.post('contacts', {
          'account_id': accountId,
        });
        await _load();
      } catch (error) {
        if (mounted) showErrorSnack(context, error);
      }
      return;
    }
    final title = action == 'clear'
        ? 'Bersihkan pesan?'
        : isGroup
            ? 'Keluar dari grup?'
            : 'Hapus percakapan?';
    final message = action == 'clear'
        ? 'Pesan akan disembunyikan dari tampilan Anda saja. '
            'Anggota lain tidak terpengaruh.'
        : isGroup
            ? 'Anda akan keluar dari grup ini.'
            : 'Percakapan akan dihapus dari daftar Anda. Pesan baru dari kontak akan memunculkannya lagi.';
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, title)),
        content: Text(UiText.t(dialogContext, message)),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Lanjutkan')),
          ),
        ],
      ));
    if (confirmed != true || !mounted) return;
    final api = context.read<AuthStore>().api;
    try {
      if (action == 'clear') {
        await api.post('conversations/$conversationId/clear');
      } else {
        await api.delete('conversations/$conversationId');
      }
      ChatCache.clear(conversationId);
      _typingUsers.remove(conversationId);
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openConversation(Map<String, dynamic> conversation) async {
    final embedded = widget.onOpenConversation;
    final userId = context.read<AuthStore>().user?['user_id'];
    unawaited(WebNavMemory.saveChat(userId, conversation));
    if (embedded != null) {
      embedded(conversation);
      return;
    }
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => ChatRoomScreen(conversation: conversation),
      ),
    );
    unawaited(WebNavMemory.clearChat(userId));
    if (mounted) await _load();
  }

  ({String value, IconData icon, String label}) _menuItem(
    String value,
    IconData icon,
    String label,
  ) {
    return (value: value, icon: icon, label: label);
  }

  Future<void> _openCallLog() async {
    callLogMissed.value = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'calls_seen_at',
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {}
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (routeContext) => AppScaffold(appBar: AppBar(leading: Tooltip(
          message: backButtonTooltip(routeContext),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(routeContext).maybePop(),
          ),
        ), title: Text(UiText.t(routeContext, 'Log Telepon')), actions: [
              _iconBtn(tooltip: UiText.t(routeContext, 'Cari'), icon: const Icon(FluentIcons.search), onPressed: () => CallLogScreen.searchRequests.value++),
              _iconBtn(tooltip: UiText.t(routeContext, 'Hapus semua'), icon: const Icon(FluentIcons.delete), onPressed: () => CallLogScreen.clearRequests.value++),
            ]), body: const CallLogScreen(active: true)),
      ),
    );
  }

  Future<void> _openContacts() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => const ContactsScreen()),
    );
  }

  void _onNewChatRequest() {
    if (mounted) _newChat();
  }

  Future<void> _newChat() async {
    final created = await showAppSheet(context: context, isScrollControlled: true, builder: (_) => const NewChatSheet());
    if (created != null && mounted) {
      await _openConversation(created);
    }
  }

  bool _isBusinessItem(Map<String, dynamic> item) {
    if (item['type'] == 'group') return false;
    bool business(Object? account) {
      if (account is! Map) return false;
      final type = account['type_code'];
      return type != null && type != 'personal';
    }

    return business(item['my_account']) || business(item['peer']);
  }

  List<Map<String, dynamic>> get _visibleItems {
    final query = _query.trim().toLowerCase();
    return _items.where((item) {
      final id = item['conversation_id'];
      final isArchived = id is int && _archived.contains(id);
      if (_showArchived != isArchived) return false;
      switch (_scope) {
        case 'personal':
          if (item['type'] == 'group' || _isBusinessItem(item)) return false;
        case 'group':
          if (item['type'] != 'group') return false;
        case 'business':
          if (item['type'] == 'group' || !_isBusinessItem(item)) return false;
      }
      if (query.isEmpty) return true;
      final peer = item['peer'];
      final mine = item['my_account'];
      final last = item['last_message'];
      final haystack = <String>[
        peerName(item),
        if (peer is Map)
          '${peer['display_name'] ?? ''} ${peer['handle'] ?? ''}',
        if (mine is Map)
          '${mine['display_name'] ?? ''} ${mine['handle'] ?? ''}',
        if (last is Map) messagePreview(Map<String, dynamic>.from(last)),
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  Widget _chatMenu(
    Map<String, dynamic> item,
    bool isGroup,
    Map<String, dynamic>? peer,
  ) {
    return _ChatMenuButton(
      tooltip: UiText.t(context, 'Aksi chat'),
      onSelected: (action) => _chatAction(item, action),
      items: [
        _menuItem(
          'pin',
          item['pinned'] == true ? FluentIcons.pin : FluentIcons.pinned,
          UiText.t(
            context,
            item['pinned'] == true ? 'Lepas pin' : 'Pin percakapan',
          ),
        ),
        _menuItem(
          'archive',
          _archived.contains(item['conversation_id'])
              ? FluentIcons.archive_undo
              : FluentIcons.archive,
          UiText.t(
            context,
            _archived.contains(item['conversation_id'])
                ? 'Keluarkan dari arsip'
                : 'Arsipkan',
          ),
        ),
        if (isGroup)
          _menuItem(
            'mute',
            item['muted'] == true
                ? FluentIcons.ringer_active
                : FluentIcons.mute_chat,
            UiText.t(
              context,
              item['muted'] == true
                  ? 'Aktifkan notifikasi'
                  : 'Bisukan notifikasi',
            ),
          ),
        _menuItem(
          'clear',
          FluentIcons.broom,
          UiText.t(context, 'Bersihkan semua pesan'),
        ),
        // Do not offer deleting a conversation that still holds an active
        // order; the order card and chat must stay reachable.
        if (!isGroup &&
            !_activeOrderConversations.contains(item['conversation_id']))
          _menuItem(
            'delete',
            FluentIcons.delete,
            UiText.t(context, 'Hapus percakapan'),
          ),
        if (!isGroup &&
            peer?['account_id'] is int &&
            !_contactAccountIds.contains(peer?['account_id']))
          _menuItem(
            'add_contact',
            FluentIcons.add_friend,
            UiText.t(context, 'Tambah ke kontak'),
          ),
        if (!isGroup && peer?['account_id'] is int)
          _menuItem(
            'block',
            FluentIcons.blocked,
            UiText.t(context, 'Blokir pengguna'),
          ),
        if (isGroup)
          _menuItem(
            'leave',
            FluentIcons.sign_out,
            UiText.t(context, 'Keluar dari grup'),
          ),
      ],
    );
  }

  void _measureFilter() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _filterKey.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || box == null) return;
      final height = box.size.height;
      if ((height - _filterHeight).abs() > 0.5) {
        setState(() => _filterHeight = height);
      }
    });
  }

  Widget _filterActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Widget? badgeChild,
  }) {
    final scheme = _schemeOf(context);
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 36,
        height: 38,
        child: Button(
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
          ),
          child: Center(
            child: badgeChild ?? Icon(icon, size: 18),
          ),
        ),
      ),
    );
  }

  Widget _filterBar({bool showChips = true, bool showActions = true}) {
    _measureFilter();
    final scheme = _schemeOf(context);
    final scopes = [
      ('all', 'Semua', FluentIcons.chat),
      ('personal', 'Personal', FluentIcons.contact),
      ('group', 'Grup', FluentIcons.group),
      ('business', 'Bisnis', FluentIcons.shop),
    ];
    final actionButtons = <Widget>[
      ValueListenableBuilder<int>(
        valueListenable: callLogMissed,
        builder: (context, missed, _) => _filterActionButton(
          icon: FluentIcons.phone,
          tooltip: UiText.t(context, 'Log Telepon'),
          onPressed: _openCallLog,
          badgeChild: _AppBadge(
            visible: missed > 0,
            label: Text(missed > 9 ? '9+' : '$missed'),
            child: const Icon(FluentIcons.phone, size: 18),
          ),
        ),
      ),
      const SizedBox(width: 6),
      _filterActionButton(
        icon: FluentIcons.contact,
        tooltip: UiText.t(context, 'Kontak'),
        onPressed: _openContacts,
      ),
      const SizedBox(width: 6),
      _filterActionButton(
        icon: FluentIcons.add,
        tooltip: UiText.t(context, 'Chat baru'),
        onPressed: _newChat,
      ),
    ];

    Widget actionRow() => Row(
          mainAxisSize: MainAxisSize.min,
          children: actionButtons,
        );

    Widget searchField() => AppSearchField(
          controller: _filterController,
          hint: UiText.t(context, 'Cari nama atau isi pesan…'),
          onChanged: (value) => setState(() => _query = value),
          onFocusChange: (focused) => searchFocusMode.value = focused,
          showClear: _query.isNotEmpty,
          onClear: () {
            _filterController.clear();
            setState(() => _query = '');
          },
        );

    return Container(
      key: _filterKey,
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
      decoration: BoxDecoration(
        // Light scrim only: the global ChatWallpaper motif must stay visible
        // behind the search field, action buttons and filter chips.
        color: scheme.surface.withValues(alpha: 0.28),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                // Always keep the search field in the same slot so focusing it
                // (which hides the action buttons) never recreates the TextBox
                // and drops the cursor/keyboard focus.
                Expanded(child: searchField()),
                if (showActions) ...[
                  const SizedBox(width: 8),
                  actionRow(),
                ],
              ],
            ),
          ),
          if (showChips) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final scope in scopes)
                    ToggleButton(
                      checked: _scope == scope.$1,
                      onChanged: (_) => setState(() {
                        _scope = scope.$1;
                      }),
                      style: ToggleButtonThemeData(
                        checkedButtonStyle: _buttonStyle(
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                            side: BorderSide(color: scheme.primary),
                          ),
                        ),
                        uncheckedButtonStyle: _buttonStyle(
                          backgroundColor: scheme.surfaceContainerLow
                              .withValues(alpha: 0.55),
                          foregroundColor: scheme.onSurfaceVariant,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                            side: BorderSide(
                              color: scheme.outlineVariant
                                  .withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            scope.$3,
                            size: 14,
                            color: _scope == scope.$1
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            UiText.t(context, scope.$2),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _scope == scope.$1
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _scope == scope.$1
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_archived.isNotEmpty)
                    ToggleButton(
                      checked: _showArchived,
                      onChanged: (_) => setState(() {
                        _showArchived = !_showArchived;
                      }),
                      style: ToggleButtonThemeData(
                        checkedButtonStyle: _buttonStyle(
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                            side: BorderSide(color: scheme.primary),
                          ),
                        ),
                        uncheckedButtonStyle: _buttonStyle(
                          backgroundColor: scheme.surfaceContainerLow
                              .withValues(alpha: 0.55),
                          foregroundColor: scheme.onSurfaceVariant,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                            side: BorderSide(
                              color: scheme.outlineVariant
                                  .withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FluentIcons.package,
                            size: 14,
                            color: _showArchived
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${UiText.t(context, 'Arsip')} (${_archived.length})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _showArchived
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _showArchived
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: ProgressRing());
    }
    final visible = _visibleItems;
    return ValueListenableBuilder<bool>(
      valueListenable: searchFocusMode,
      builder: (context, searchFocused, _) {
    final listTop = _filterHeight + 14;
    // Opaque list surface: never show the global wallpaper through the list.
    final listBackground = sekitarSolidSurface(context);
    return AppScaffold(backgroundColor: listBackground, resizeToAvoidBottomInset: false, body: LayoutBuilder(
        builder: (context, constraints) {
          return ReadableWidth(
        maxWidth: 680,
        child: Stack(
          children: [
            Positioned.fill(
              child: _FluentRefresh(onRefresh: _load, // Keep the pull-to-refresh spinner below the floating filter
                // bar instead of drawing it behind the chips.
                edgeOffset: _filterHeight, child: _error != null
                    ? ListView(
                        padding: EdgeInsets.only(top: listTop + 12),
                        children: [
                          const SizedBox(height: 100),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: InlineMessage(_error!, isError: true),
                          ),
                        ],
                      )
                    : visible.isEmpty
                        ? ListView(
                            padding: EdgeInsets.only(top: listTop),
                            children: [
                              const SizedBox(height: 90),
                              const Icon(FluentIcons.chat, size: 48),
                              const SizedBox(height: 12),
                              Center(
                                child: Text(UiText.t(
                                  context,
                                  _items.isEmpty
                                      ? 'Belum ada percakapan'
                                      : 'Tidak ada percakapan yang cocok',
                                )),
                              ),
                              const SizedBox(height: 4),
                              Center(
                                child: Text(
                                  UiText.t(
                                    context,
                                    _items.isEmpty
                                        ? 'Mulai chat dari kontak atau peta.'
                                        : 'Ubah kata kunci atau filter.',
                                  ),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: EdgeInsets.only(
                                top: listTop, bottom: 24),
                            itemCount: visible.length,
                            separatorBuilder: (_, __) => const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
                            itemBuilder: (context, index) {
                              final item = visible[index];
                              final unread = item['unread_count'] ?? 0;
                              final hasUnread = unread is int && unread > 0;
                              final scheme = _schemeOf(context);
                              final peer = item['peer'] is Map
                                  ? Map<String, dynamic>.from(
                                      item['peer'] as Map)
                                  : null;
                              final myAccount = item['my_account'] is Map
                                  ? Map<String, dynamic>.from(
                                      item['my_account'] as Map)
                                  : null;
                              final isGroup = item['type'] == 'group';
                              final myType = myAccount?['type_code'] as String?;
                              final myBusiness =
                                  myType != null && myType != 'personal';
                              final token =
                                  context.read<AuthStore>().api.accessToken;
                              final conversationId =
                                  item['conversation_id'] as int?;
                              final typing = conversationId == null
                                  ? null
                                  : _typingUsers[conversationId];
                              final liveLocationCount =
                                  (item['live_location_count'] as int?) ?? 0;
                              final liveLocationMine =
                                  item['live_location_mine_expires_at'];
                              final typingLabel = typing == null ||
                                      typing.isEmpty
                                  ? null
                                  : isGroup
                                      ? UiText.t(
                                          context,
                                          '{0} sedang mengetik…',
                                          [typing.values.join(', ')],
                                        )
                                      : UiText.t(context, 'sedang mengetik…');
                              final lastMessage = item['last_message'] is Map
                                  ? Map<String, dynamic>.from(
                                      item['last_message'] as Map)
                                  : null;
                              final lastOrder = item['last_order'] is Map
                                  ? Map<String, dynamic>.from(
                                      item['last_order'] as Map)
                                  : null;
                              final lastMessageAt = DateTime.tryParse(
                                  '${item['last_message_at'] ?? ''}');
                              final lastOrderAt = DateTime.tryParse(
                                  '${lastOrder?['created_at'] ?? ''}');
                              final orderIsLatest = lastOrder != null &&
                                  (lastMessage == null ||
                                      (lastOrderAt != null &&
                                          (lastMessageAt == null ||
                                              lastOrderAt
                                                  .isAfter(lastMessageAt))));
                              final messageIsLatest =
                                  lastMessage != null && !orderIsLatest;
                              final noMessage =
                                  lastMessage == null && lastOrder == null;
                              final previewAt = orderIsLatest
                                  ? lastOrder['created_at']
                                  : item['last_message_at'];
                              final senderPrefix = isGroup &&
                                      lastMessage?['sender_name'] != null &&
                                      '${lastMessage?['sender_name']}'
                                          .isNotEmpty
                                  ? '${lastMessage?['sender_name']}: '
                                  : '';
                              final titleStyle = TextStyle(
                                fontWeight: hasUnread
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              );
                              final myUserId =
                                  context.read<AuthStore>().user?['user_id'];
                              final lastMine = messageIsLatest &&
                                  lastMessage['sender_user_id'] == myUserId;
                              final lastRead =
                                  (lastMessage?['read_count'] as int? ?? 0) > 0;
                              final lastDelivered =
                                  (lastMessage?['delivered_count'] as int? ??
                                          0) >
                                      0;
                              final draft = conversationId == null
                                  ? null
                                  : ChatDrafts.text(conversationId);
                              final showDraft =
                                  draft != null && typingLabel == null;
                              Widget titleWidget;
                              if (isGroup) {
                                titleWidget = HighlightText(
                                  peerName(item),
                                  query: _query,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                );
                              } else if (myBusiness) {
                                // Message arrived at our business account: show our
                                // business identity, then the sender.
                                titleWidget = Row(
                                  children: [
                                    Flexible(
                                      child: HighlightText(
                                        '${myAccount?['display_name'] ?? ''}',
                                        query: _query,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: titleStyle,
                                      ),
                                    ),
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 4),
                                      child: Text('<'),
                                    ),
                                    AccountTypeAvatar(
                                      account: peer,
                                      radius: 9,
                                      token: token,
                                      showBadge: false,
                                      showStatusDot: true,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: HighlightText(
                                        '${peer?['display_name'] ?? ''}',
                                        query: _query,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                );
                              } else {
                                // Sending to a business account (or a normal personal
                                // chat): show the target account.
                                titleWidget = HighlightText(
                                  peerName(item),
                                  query: _query,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                );
                              }
                              return _Surface(// Explicit transparent keeps the global
                                // ChatWallpaper visible behind rows; a null
                                // color would paint Material's opaque canvas.
                                color: hasUnread
                                    ? scheme.primaryContainer
                                        .withValues(alpha: 0.25)
                                    : (widget.selectedConversationId != null &&
                                            item['conversation_id'] ==
                                                widget.selectedConversationId
                                        ? scheme.primary.withValues(alpha: 0.08)
                                        : Colors.transparent), child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _openConversation(item), child: Padding(
                                    padding: EdgeInsets.fromLTRB(12, 8, 4, 8),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        if (isGroup)
                                          GroupAvatar(
                                            mediaId:
                                                item['avatar_media_id'] as int?,
                                            radius: 20,
                                            token: token,
                                          )
                                        else
                                          AccountTypeAvatar(
                                            account:
                                                myBusiness ? myAccount : peer,
                                            radius: 20,
                                            token: token,
                                            showStatusDot: true,
                                          ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  if (item['pinned'] == true)
                                                    Padding(
                                                      padding: EdgeInsets.only(
                                                          right: 4),
                                                      child: Icon(
                                                        FluentIcons.pinned,
                                                        size: 13,
                                                        color:
                                                            context.sekitar.info,
                                                      ),
                                                    ),
                                                  if (item['muted'] == true)
                                                    Padding(
                                                      padding: EdgeInsets.only(
                                                          right: 4),
                                                      child: Icon(
                                                        FluentIcons.mute_chat,
                                                        size: 13,
                                                        color:
                                                            context.sekitar.danger,
                                                      ),
                                                    ),
                                                  if (_activeOrderConversations
                                                      .contains(item[
                                                          'conversation_id']))
                                                    Tooltip(message: UiText.t(
                                                          context, 'Order aktif'), child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 4),
                                                        child: _ActiveOrderIcon(
                                                          animate: widget
                                                                  .active &&
                                                              !_paused,
                                                        ),
                                                      )),
                                                  if (isGroup &&
                                                      CallService.instance
                                                              .groupCall(
                                                            item['conversation_id']
                                                                    as int? ??
                                                                -1,
                                                          ) !=
                                                          null)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              right: 4),
                                                      child: Icon(
                                                        FluentIcons.phone,
                                                        size: 13,
                                                        color: scheme.primary,
                                                      ),
                                                    ),
                                                  if (liveLocationCount > 0)
                                                    Tooltip(message: liveLocationMine !=
                                                              null
                                                          ? AppLocalizations.of(
                                                                  context)
                                                              .liveYouSharing
                                                          : AppLocalizations.of(
                                                                  context)
                                                              .liveLocation, child: Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                                right: 4),
                                                        child: AnimatedBuilder(
                                                          animation: _livePulse,
                                                          builder:
                                                              (context, child) {
                                                            final t =
                                                                _livePulse.value;
                                                            return Transform.scale(
                                                              scale: 1 +
                                                                  (t * 0.22),
                                                              child: Opacity(
                                                                opacity: 0.7 +
                                                                    (t * 0.3),
                                                                child: child,
                                                              ),
                                                            );
                                                          },
                                                          child: Icon(
                                                            FluentIcons
                                                                .location,
                                                            size: 14,
                                                            color: context
                                                                .sekitar
                                                                .success,
                                                          ),
                                                        ),
                                                      )),
                                                  Expanded(child: titleWidget),
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Row(
                                                children: [
                                                  if (showDraft)
                                                    Expanded(
                                                      child: Text.rich(
                                                        TextSpan(
                                                          children: [
                                                            TextSpan(
                                                              text: UiText.t(
                                                                context,
                                                                'Draft: ',
                                                              ),
                                                              style: TextStyle(
                                                                color: context
                                                                    .sekitar
                                                                    .success,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                            TextSpan(
                                                                text: draft),
                                                          ],
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontWeight: hasUnread
                                                              ? FontWeight.w600
                                                              : FontWeight.w400,
                                                          color: hasUnread
                                                              ? scheme.onSurface
                                                              : null,
                                                        ),
                                                      ),
                                                    )
                                                  else ...[
                                                    if (lastMine &&
                                                        typingLabel == null)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 4),
                                                        child: MessageTicks(
                                                          delivered:
                                                              lastDelivered,
                                                          read: lastRead,
                                                          size: 13,
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    if (typingLabel == null &&
                                                        (orderIsLatest ||
                                                            (messageIsLatest &&
                                                                messagePreviewIcon(
                                                                        lastMessage) !=
                                                                    null)))
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 3),
                                                        child: Icon(
                                                          orderIsLatest
                                                              ? FluentIcons
                                                                  .invoice
                                                              : messagePreviewIcon(
                                                                  lastMessage),
                                                          size: 14,
                                                          color: hasUnread
                                                              ? scheme
                                                                  .onSurface
                                                              : scheme
                                                                  .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    Flexible(
                                                      child: HighlightText(
                                                        typingLabel ??
                                                            (isGroup &&
                                                                    CallService
                                                                            .instance
                                                                            .groupCall(
                                                                          item['conversation_id'] as int? ??
                                                                              -1,
                                                                        ) !=
                                                                        null
                                                                ? UiText.t(
                                                                    context,
                                                                    'Panggilan grup berlangsung',
                                                                  )
                                                                : orderIsLatest
                                                                    ? _orderPreviewText(
                                                                        context,
                                                                        lastOrder)
                                                                    : (messageIsLatest
                                                                        ? '$senderPrefix${messagePreview(lastMessage)}'
                                                                        : UiText.t(context, 'Belum ada pesan'))),
                                                        query: _query,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontWeight: typingLabel !=
                                                                      null ||
                                                                  hasUnread
                                                              ? FontWeight.w600
                                                              : FontWeight.w400,
                                                          fontStyle: (typingLabel !=
                                                                      null ||
                                                                  noMessage)
                                                              ? FontStyle
                                                                  .italic
                                                              : FontStyle
                                                                  .normal,
                                                          color: typingLabel !=
                                                                  null
                                                              ? scheme.primary
                                                              : (hasUnread
                                                                  ? scheme
                                                                      .onSurface
                                                                  : (noMessage
                                                                      ? scheme
                                                                          .onSurfaceVariant
                                                                          .withValues(
                                                                              alpha: 0.6)
                                                                      : null)),
                                                        ),
                                                      ),
                                                    ),
                                                    if (previewAt != null &&
                                                        '${previewAt}'.isNotEmpty)
                                                      Text(
                                                        ' · ${timeAgo(previewAt)}',
                                                        style: FluentTheme.of(context).typography.caption,
                                                      ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (hasUnread)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: scheme.primary,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '$unread',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 4),
                                        SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: _chatMenu(item, isGroup, peer),
                                        ),
                                      ],
                                    ),
                                  )));
                            },
                          )),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: _filterBar(
                showChips: !searchFocused,
                showActions: !searchFocused,
              ),
            ),
          ],
        ),
      );
        },
      ));
      },
    );
  }
}


/// Pulsing amber marker for conversations that hold an active order. The
/// animation only runs while the Chat tab is visible so hidden tabs stay cheap.
class _ActiveOrderIcon extends StatefulWidget {
  const _ActiveOrderIcon({required this.animate});

  final bool animate;

  @override
  State<_ActiveOrderIcon> createState() => _ActiveOrderIconState();
}

class _ActiveOrderIconState extends State<_ActiveOrderIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 0.5,
  );
  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _ActiveOrderIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate == oldWidget.animate) return;
    if (widget.animate) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0.5;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: context.sekitar.warningBright
                .withValues(alpha: 0.12 + 0.30 * t),
            shape: BoxShape.circle,
          ),
          child: Transform.scale(scale: 0.92 + 0.16 * t, child: child),
        );
      },
      child: Icon(
        FluentIcons.invoice,
        size: 13,
        color: context.sekitar.warning,
      ),
    );
  }
}


class _AppBadge extends StatelessWidget {
  const _AppBadge({
    required this.visible,
    required this.label,
    required this.child,
  });
  final bool visible;
  final Widget label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    final palette = context.sekitar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -6,
          end: -8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: palette.danger,
              borderRadius: BorderRadius.circular(9),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: palette.danger.basedOnLuminance(),
              ),
              child: label,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatMenuButton extends StatefulWidget {
  const _ChatMenuButton({
    required this.tooltip,
    required this.onSelected,
    required this.items,
  });
  final String tooltip;
  final ValueChanged<String> onSelected;
  final List<({String value, IconData icon, String label})> items;
  @override
  State<_ChatMenuButton> createState() => _ChatMenuButtonState();
}

class _ChatMenuButtonState extends State<_ChatMenuButton> {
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
          icon: const Icon(FluentIcons.more_vertical, size: 18),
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

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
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
  Color? backgroundColor, Color? foregroundColor, EdgeInsetsGeometry? padding, OutlinedBorder? shape,
}) {
  return ButtonStyle(
    foregroundColor: WidgetStatePropertyAll(foregroundColor),
    backgroundColor: WidgetStatePropertyAll(backgroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    shape: WidgetStatePropertyAll(shape),
  );
}

Widget _iconBtn({
  required Widget icon, VoidCallback? onPressed, String? tooltip,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}

class _Surface extends StatelessWidget {
  const _Surface({this.child, this.color});
  final Widget? child;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color ?? Colors.transparent,
      child: child,
    );
  }
}

class _FluentRefresh extends StatefulWidget {
  const _FluentRefresh({required this.onRefresh, required this.child, this.edgeOffset});
  final Future<void> Function() onRefresh;
  final Widget child;
  final double? edgeOffset;
  @override
  State<_FluentRefresh> createState() => _FluentRefreshState();
}

class _FluentRefreshState extends State<_FluentRefresh> {
  bool _busy = false;
  Future<void> _trigger() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (!_busy &&
            n is OverscrollNotification &&
            n.overscroll < -30 &&
            n.metrics.pixels <= n.metrics.minScrollExtent + 1) {
          _trigger();
        }
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            Positioned(
              top: (widget.edgeOffset ?? 0) + 8,
              left: 0,
              right: 0,
              child: const Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
