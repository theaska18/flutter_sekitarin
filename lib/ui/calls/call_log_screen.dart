import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../chat/chat_room_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../../state/search_focus.dart';
import '../widgets/app_search_field.dart';
import 'call_recordings_screen.dart';
import 'call_status_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Phone call history for direct (1:1) calls.
class CallLogScreen extends StatefulWidget {
  const CallLogScreen({super.key, this.active = true});

  final bool active;

  /// Incremented from the app header to open the "clear all" confirmation.
  static final ValueNotifier<int> clearRequests = ValueNotifier<int>(0);

  /// Incremented from the app bar search action to expand the search field.
  static final ValueNotifier<int> searchRequests = ValueNotifier<int>(0);

  @override
  State<CallLogScreen> createState() => _CallLogScreenState();
}

class _CallLogScreenState extends State<CallLogScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  int? _busyCallAccount;
  String _filter = 'all';
  String _query = '';
  bool _searchOpen = false;
  final _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    CallLogScreen.clearRequests.addListener(_onClearRequest);
    CallLogScreen.searchRequests.addListener(_onSearchRequest);
    _load();
    _restartPolling();
    _wsSub = context.read<AuthStore>().ws.events.listen(_onRealtime);
  }

  /// Call events arrive over the socket, so the list updates immediately.
  void _onRealtime(Map<String, dynamic> event) {
    final name = '${event['event']}';
    if (name.startsWith('call.') || name == 'reconnected') {
      if (!_loading) _load(silent: true);
    }
  }

  void _onClearRequest() {
    if (mounted && _items.isNotEmpty) _clearHistory();
  }

  void _onSearchRequest() {
    if (!mounted) return;
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    if (!_searchOpen && _query.isEmpty) return;
    _search.clear();
    searchFocusMode.value = false;
    setState(() {
      _searchOpen = false;
      _query = '';
    });
  }

  @override
  void didUpdateWidget(covariant CallLogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _restartPolling();
  }

  @override
  void dispose() {
    searchFocusMode.value = false;
    CallLogScreen.clearRequests.removeListener(_onClearRequest);
    CallLogScreen.searchRequests.removeListener(_onSearchRequest);
    _search.dispose();
    _scroll.dispose();
    _poll?.cancel();
    _wsSub?.cancel();
    super.dispose();
  }

  void _restartPolling() {
    _poll?.cancel();
    if (!widget.active) return;
    // Safety net only: call.* events refresh the list in realtime.
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_loading) _load(silent: true);
    });
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get('calls');
      if (!mounted) return;
      final raw = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _error = null;
        _items = _groupMissed(raw);
      });
    } catch (error) {
      if (mounted && !silent) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Collapses consecutive missed/declined/cancelled calls with the same peer
  /// (same day, same direction and kind) into one row with a counter.
  List<Map<String, dynamic>> _groupMissed(List<Map<String, dynamic>> items) {
    final out = <Map<String, dynamic>>[];
    for (final item in items) {
      final status = '${item['status'] ?? ''}';
      final groupable =
          status == 'missed' || status == 'declined' || status == 'canceled';
      if (!groupable || out.isEmpty) {
        out.add(Map<String, dynamic>.from(item));
        continue;
      }
      final previous = out.last;
      final previousStatus = '${previous['status'] ?? ''}';
      final previousGroupable = previousStatus == 'missed' ||
          previousStatus == 'declined' ||
          previousStatus == 'canceled';
      final samePeer =
          '${_peerAccountId(previous)}' == '${_peerAccountId(item)}' &&
              _peerAccountId(item) != null;
      final sameKind = '${previous['kind']}' == '${item['kind']}';
      final sameDirection =
          '${previous['direction']}' == '${item['direction']}';
      final sameDay = _sameDay(previous['created_at'], item['created_at']);
      final sameStatus = previousStatus == status;
      if (previousGroupable &&
          samePeer &&
          sameKind &&
          sameDirection &&
          sameStatus &&
          sameDay) {
        previous['_group_count'] = (previous['_group_count'] as int? ?? 1) + 1;
        continue;
      }
      out.add(Map<String, dynamic>.from(item));
    }
    return out;
  }

  int? _peerAccountId(Map<String, dynamic> item) {
    final peer = item['peer'];
    if (peer is! Map) return null;
    final id = peer['account_id'];
    return id is int ? id : int.tryParse('$id');
  }

  bool _sameDay(dynamic a, dynamic b) {
    final left = DateTime.tryParse('$a')?.toLocal();
    final right = DateTime.tryParse('$b')?.toLocal();
    if (left == null || right == null) return false;
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  Future<void> _callBack(Map<String, dynamic> item, {String? kind}) async {
    final peer = item['peer'] is Map
        ? Map<String, dynamic>.from(item['peer'] as Map)
        : null;
    final accountId = peer?['account_id'];
    if (accountId is! int) return;
    setState(() => _busyCallAccount = accountId);
    try {
      final direction = '${item['direction'] ?? 'outgoing'}';
      final mySide = direction == 'incoming' ? item['callee'] : item['caller'];
      final myAccountId = mySide is Map && mySide['account_id'] is int
          ? mySide['account_id'] as int
          : null;
      final result = await CallService.instance.startDirectCall(
        accountId: accountId,
        kind: kind ?? '${item['kind'] ?? 'voice'}',
        conversationId: item['conversation_id'] as int?,
        callerAccountId: myAccountId,
      );
      if (!mounted) return;
      if (result == null) {
        showErrorSnack(
            context, UiText.t(context, 'Panggilan tidak dapat dimulai.'));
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
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyCallAccount = null);
    }
  }

  Future<void> _chatPeer(Map<String, dynamic> item) async {
    final peer = item['peer'] is Map
        ? Map<String, dynamic>.from(item['peer'] as Map)
        : null;
    final accountId = peer?['account_id'];
    if (accountId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
      });
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<Object> get _displayRows {
    final rows = <Object>[];
    DateTime? lastDay;
    for (final item in _filteredItems) {
      final parsed =
          DateTime.tryParse('${item['created_at'] ?? ''}')?.toLocal();
      final day = parsed == null
          ? null
          : DateTime(parsed.year, parsed.month, parsed.day);
      if (day != null &&
          (lastDay == null ||
              day.year != lastDay.year ||
              day.month != lastDay.month ||
              day.day != lastDay.day)) {
        rows.add(day);
        lastDay = day;
      }
      rows.add(item);
    }
    return rows;
  }

  Widget _dayHeader(BuildContext context, DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final label = day == today
        ? UiText.t(context, 'Hari ini')
        : day == yesterday
            ? UiText.t(context, 'Kemarin')
            : chatDateLabel(day.toIso8601String());
    final scheme = _Cs(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 2),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredItems {
    final query = _query.trim().toLowerCase();
    Iterable<Map<String, dynamic>> source = _items;
    if (query.isNotEmpty) {
      source = source.where((item) {
        final peer = item['peer'] is Map ? item['peer'] as Map : const {};
        return '${peer['display_name'] ?? ''}'.toLowerCase().contains(query);
      });
    }
    if (_filter == 'all') return source.toList();
    if (_filter == 'missed') {
      return source.where((item) {
        final status = '${item['status'] ?? ''}';
        return status == 'missed' || status == 'declined';
      }).toList();
    }
    return source
        .where((item) => '${item['direction'] ?? 'outgoing'}' == _filter)
        .toList();
  }

  Future<void> _deleteCall(Map<String, dynamic> item) async {
    final callId = item['call_id'];
    if (callId is! int) return;
    try {
      await context.read<AuthStore>().api.delete('calls/$callId');
      setState(() => _items.removeWhere((row) => row['call_id'] == callId));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _clearHistory() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus semua')),
        content: Text(
          UiText.t(dialogContext, 'Hapus seluruh riwayat panggilan?'),
        ),
        actions: [
          Button(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(UiText.t(dialogContext, 'Batal'))),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post('calls/clear');
      setState(() => _items.clear());
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<({String key, String label, IconData icon})> _filterItems(
    BuildContext context,
  ) =>
      [
        (key: 'all', label: UiText.t(context, 'Semua'), icon: FluentIcons.history),
        (
          key: 'missed',
          label: UiText.t(context, 'Tidak dijawab'),
          icon: FluentIcons.unknown_call,
        ),
        (
          key: 'incoming',
          label: UiText.t(context, 'Panggilan masuk'),
          icon: FluentIcons.incoming_call,
        ),
        (
          key: 'outgoing',
          label: UiText.t(context, 'Panggilan keluar'),
          icon: FluentIcons.phone,
        ),
      ];

  int _filterCount(String key) {
    if (key == 'all') return _items.length;
    if (key == 'missed') {
      return _items
          .where((item) =>
              item['status'] == 'missed' || item['status'] == 'declined')
          .length;
    }
    return _items.where((item) => '${item['direction']}' == key).length;
  }

  Widget _refreshButton(BuildContext context) {
    return Tooltip(
      message: UiText.t(context, 'Muat ulang'),
      child: SizedBox(
        width: 34,
        height: 34,
        child: IconButton(
          icon: const Icon(FluentIcons.refresh, size: 17),
          onPressed: _load,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _narrowFilterStrip(BuildContext context, _Cs scheme) {
    final theme = FluentTheme.of(context);
    final items = _filterItems(context);
    Widget itemRow(({String key, String label, IconData icon}) item,
        {required bool selected}) {
      final fg = selected ? scheme.primary : scheme.onSurface;
      return Row(
        children: [
          Icon(item.icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: fg,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_filterCount(item.key)}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.micaBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant,
            width: 0.5,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 8, 6),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 34,
                child: ComboBox<String>(
                  value: _filter,
                  isExpanded: true,
                  items: [
                    for (final item in items)
                      ComboBoxItem<String>(
                        value: item.key,
                        child: itemRow(item, selected: false),
                      ),
                  ],
                  selectedItemBuilder: (context) => [
                    for (final item in items)
                      itemRow(item, selected: item.key == _filter),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _filter = value);
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            _refreshButton(context),
          ],
        ),
      ),
    );
  }

  Widget _wideFilterPanel(BuildContext context, _Cs scheme) {
    final theme = FluentTheme.of(context);
    return Container(
      width: 224,
      color: theme.micaBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              children: [
                for (final item in _filterItems(context)) ...[
                  _wideFilterButton(item, scheme),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 6, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    UiText.t(context, 'Filter'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                _refreshButton(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wideFilterButton(
    ({String key, String label, IconData icon}) item,
    _Cs scheme,
  ) {
    final selected = _filter == item.key;
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    final count = _filterCount(item.key);
    return SizedBox(
      width: double.infinity,
      child: Button(
        onPressed: () => setState(() => _filter = item.key),
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            selected ? scheme.primary.withValues(alpha: 0.14) : Colors.transparent,
          ),
          foregroundColor: WidgetStatePropertyAll(fg),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: Row(
            children: [
              Icon(item.icon, size: 16, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
              if (count > 0)
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: AppSearchField(
        controller: _search,
        autofocus: true,
        hint: UiText.t(context, 'Cari nama…'),
        onChanged: (value) => setState(() => _query = value),
        onFocusChange: (focused) {
          searchFocusMode.value = focused;
          if (!focused) _closeSearch();
        },
        showClear: _query.isNotEmpty,
        onClear: () {
          _search.clear();
          setState(() => _query = '');
        },
      ),
    );
  }

  Widget _emptyOrList(BuildContext context, _Cs scheme) {
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.22),
          Icon(FluentIcons.phone, size: 44, color: scheme.outline),
          const SizedBox(height: 10),
          Center(
            child: Text(
              UiText.t(context, 'Belum ada log panggilan'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                UiText.t(context,
                    'Panggilan suara dan video akan muncul di sini.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: _refreshButton(context)),
        ],
      );
    }
    if (_filteredItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.clear_filter, size: 40, color: scheme.outline),
              const SizedBox(height: 8),
              Text(
                UiText.t(context, 'Tidak ada panggilan yang cocok'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Button(
                onPressed: _showAllCalls,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.list, size: 16),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Tampilkan semua')),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      itemCount: _displayRows.length,
      separatorBuilder: (_, index) => _displayRows[index] is DateTime
          ? const SizedBox.shrink()
          : const Padding(
              padding: EdgeInsetsDirectional.only(start: 62),
              child: Divider(),
            ),
      itemBuilder: (context, index) {
        final row = _displayRows[index];
        if (row is DateTime) return _dayHeader(context, row);
        return _callTile(context, row as Map<String, dynamic>, scheme);
      },
    );
  }

  void _showAllCalls() {
    _search.clear();
    searchFocusMode.value = false;
    setState(() {
      _filter = 'all';
      _query = '';
      _searchOpen = false;
    });
  }

  Widget _page(BuildContext context, Widget body) => AppScaffold(
        backgroundColor: sekitarSolidSurface(context),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = _Cs(context);
    if (_loading) {
      return _page(context, const Center(child: ProgressRing()));
    }
    if (_error != null && _items.isEmpty) {
      return _page(
        context,
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(FluentIcons.cloud, size: 44, color: scheme.outline),
                const SizedBox(height: 10),
                Text(
                  UiText.t(context, 'Gagal memuat log panggilan'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _load,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.refresh, size: 18),
                      const SizedBox(width: 6),
                      Text(UiText.t(context, 'Coba lagi')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _page(
      context,
      LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 700;
          final body = wide
              ? Row(
                  children: [
                    _wideFilterPanel(context, scheme),
                    Container(
                      width: 1,
                      color: scheme.outlineVariant,
                    ),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          height: double.infinity,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 920),
                            child: _emptyOrList(context, scheme),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    _narrowFilterStrip(context, scheme),
                    Expanded(child: _emptyOrList(context, scheme)),
                  ],
                );
          return Column(
            children: [
              if (_searchOpen) _searchRow(context),
              Expanded(child: body),
            ],
          );
        },
      ),
    );
  }

  Widget _callTile(
      BuildContext context, Map<String, dynamic> item, _Cs scheme) {
    final peer = item['peer'] is Map
        ? Map<String, dynamic>.from(item['peer'] as Map)
        : <String, dynamic>{};
    final direction = '${item['direction'] ?? 'outgoing'}';
    final status = '${item['status'] ?? ''}';
    final failed = status == 'missed' || status == 'declined';
    final canceled = status == 'canceled';
    final icon = direction == 'incoming'
        ? (failed ? FluentIcons.unknown_call : FluentIcons.incoming_call)
        : FluentIcons.phone;
    final color = failed
        ? scheme.error
        : canceled
            ? scheme.onSurfaceVariant
            : scheme.primary;
    final busy =
        _busyCallAccount != null && _busyCallAccount == peer['account_id'];
    return Dismissible(
      key: ValueKey('call-${item['call_id']}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(FluentIcons.delete, color: Colors.white),
      ),
      onDismissed: (_) => _deleteCall(item),
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 3, 6, 3),
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(),
        leading: AccountTypeAvatar(
          account: peer,
          radius: 17,
          showStatusDot: true,
        ),
        title: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                '${peer['display_name'] ?? UiText.t(context, 'Panggilan')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: failed ? FontWeight.w600 : FontWeight.w500,
                  color: failed ? scheme.error : null,
                ),
              ),
            ),
            if (peer['verified'] == true) ...[
              const SizedBox(width: 4),
              Icon(FluentIcons.completed, size: 14, color: context.sekitar.success),
            ],
          ],
        ),
        subtitle: Text(
          _describe(context, item),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: ProgressRing(strokeWidth: 2),
              )
            : _CallMenuButton(
                tooltip: UiText.t(context, 'Aksi panggilan'),
                onSelected: (value) {
                  if (value == 'voice') _callBack(item, kind: 'voice');
                  if (value == 'video') _callBack(item, kind: 'video');
                  if (value == 'chat') _chatPeer(item);
                  if (value == 'recordings') {
                    final id = item['call_id'];
                    if (id is int) {
                      Navigator.of(context).push(
                        FluentPageRoute<void>(
                          builder: (_) => CallRecordingsScreen(callId: id),
                        ),
                      );
                    }
                  }
                  if (value == 'delete') _deleteCall(item);
                },
              ),
        onPressed: () => _callBack(item),
      ),
    );
  }

  String _describe(BuildContext context, Map<String, dynamic> item) {
    final status = '${item['status'] ?? ''}';
    final count = item['_group_count'] as int? ?? 1;
    final kind = item['kind'] == 'video'
        ? UiText.t(context, 'Video')
        : UiText.t(context, 'Suara');
    String label;
    switch (status) {
      case 'missed':
        label = UiText.t(context, 'Tidak dijawab');
        break;
      case 'declined':
        label = UiText.t(context, 'Ditolak');
        break;
      case 'canceled':
        label = UiText.t(context, 'Dibatalkan');
        break;
      case 'ringing':
        label = UiText.t(context, 'Berdering');
        break;
      case 'answered':
        label = UiText.t(context, 'Berlangsung');
        break;
      default:
        final seconds = item['duration_seconds'] as int? ?? 0;
        label = seconds > 0
            ? _duration(context, seconds)
            : UiText.t(context, 'Selesai');
    }
    final when = timeAgoShort(item['created_at']);
    if (count > 1) {
      final noun = status == 'canceled'
          ? UiText.t(context, 'Dibatalkan')
          : status == 'declined'
              ? UiText.t(context, 'Ditolak')
              : UiText.t(context, 'Tidak terjawab');
      return '$kind · $noun $count× · $when';
    }
    return '$kind · $label · $when';
  }

  String _duration(BuildContext context, int seconds) {
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    if (minutes <= 0) {
      return UiText.t(context, '{0} dtk', ['$rest']);
    }
    return UiText.t(
      context,
      '{0} mnt {1} dtk',
      ['$minutes', rest.toString().padLeft(2, '0')],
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
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainerLow => _t.cardColor;
  Color get surfaceContainerHigh => _t.cardColor;
  Color get surfaceContainerHighest => _t.resources.controlFillColorDefault;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get tertiary => _p.accent;
}

class _CallMenuButton extends StatefulWidget {
  const _CallMenuButton({required this.tooltip, required this.onSelected});
  final String tooltip;
  final ValueChanged<String> onSelected;
  @override
  State<_CallMenuButton> createState() => _CallMenuButtonState();
}

class _CallMenuButtonState extends State<_CallMenuButton> {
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
            final entries = <(String, String, IconData, Color?)>[
              (
                'voice',
                UiText.t(context, 'Panggilan suara'),
                FluentIcons.phone,
                null,
              ),
              (
                'video',
                UiText.t(context, 'Panggilan video'),
                FluentIcons.video,
                null,
              ),
              ('chat', UiText.t(context, 'Chat'), FluentIcons.chat, null),
              (
                'recordings',
                UiText.t(context, 'Rekaman panggilan'),
                FluentIcons.record2,
                null,
              ),
              (
                'delete',
                UiText.t(context, 'Hapus'),
                FluentIcons.delete,
                context.sekitar.danger,
              ),
            ];
            _controller.showFlyout<void>(
              builder: (flyoutContext) => appMenuFlyout(
                items: [
                  for (final entry in entries) ...[
                    if (entry.$1 == 'delete') const MenuFlyoutSeparator(),
                    MenuFlyoutItem(
                      leading: Icon(entry.$3, size: 16, color: entry.$4),
                      text: Text(entry.$2),
                      onPressed: () {
                        Flyout.of(flyoutContext).close();
                        widget.onSelected(entry.$1);
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
