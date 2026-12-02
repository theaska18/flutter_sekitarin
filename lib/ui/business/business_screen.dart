import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../orders/orders_screen.dart';
import 'order_track_screen.dart';
import '../widgets/account_type_avatar.dart';

/// Business dashboard: incoming orders (chat + marketplace) and ratings.
class BusinessScreen extends StatefulWidget {
  const BusinessScreen({super.key, this.active = true});

  final bool active;

  @override
  State<BusinessScreen> createState() => _BusinessScreenState();
}

class _BusinessScreenState extends State<BusinessScreen> {
  int _tab = 0;
  int _subTab = 0;
  Map<String, int> _summary = {
    'active': 0,
    'today': 0,
    'revenue': 0,
    'rating': 0,
  };

  @override
  void initState() {
    super.initState();
    _loadSummary();
    chatOrdersRefreshTick.addListener(_loadSummary);
  }

  @override
  void dispose() {
    chatOrdersRefreshTick.removeListener(_loadSummary);
    super.dispose();
  }

  Future<void> _loadSummary() async {
    if (!mounted) return;
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'driver', 'limit': '50'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const Iterable<Map>.empty();
      final today = DateTime.now();
      var active = 0;
      var todayCount = 0;
      var revenue = 0;
      var ratingSum = 0;
      var ratingCount = 0;
      for (final row in rows) {
        final status = '${row['status']}';
        if (!['selesai', 'dibatalkan'].contains(status)) active++;
        final at = DateTime.tryParse('${row['created_at']}')?.toLocal();
        if (at != null &&
            at.year == today.year &&
            at.month == today.month &&
            at.day == today.day) {
          todayCount++;
        }
        if (status == 'selesai') {
          revenue +=
              (row['driver_price'] ?? row['requester_price'] ?? 0) as int;
          final rating = row['rating'] as int?;
          if (rating != null) {
            ratingSum += rating;
            ratingCount++;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _summary = {
          'active': active,
          'today': todayCount,
          'revenue': revenue,
          'rating': ratingCount == 0 ? 0 : (ratingSum / ratingCount).round(),
        };
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final active = auth.activeAccount;
    final activeType = '${active?['type_code'] ?? ''}';
    int? accountId = activeType.isNotEmpty && activeType != 'personal'
        ? (active?['account_id'] as int?)
        : null;
    if (accountId == null) {
      for (final candidate in auth.accounts) {
        if ('${candidate['type_code']}' != 'personal' &&
            candidate['account_id'] is int) {
          accountId = candidate['account_id'] as int;
          break;
        }
      }
    }
    final businessAccountIds = auth.accounts
        .where((a) => '${a['type_code']}' != 'personal')
        .map((a) => a['account_id'])
        .whereType<int>()
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(UiText.t(context, 'Pesanan')),
                ),
                ButtonSegment(
                  value: 1,
                  icon: const Icon(Icons.star_outline),
                  label: Text(UiText.t(context, 'Rating')),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (value) {
                setState(() => _tab = value.first);
                if (_tab == 1) chatOrdersRefreshTick.value++;
              },
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              Column(
                children: [
                  SizedBox(
                    height: 78,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                      children: [
                        _SummaryCard(
                          icon: Icons.local_taxi_outlined,
                          label: UiText.t(context, 'Order aktif'),
                          value: '${_summary['active']}',
                        ),
                        _SummaryCard(
                          icon: Icons.today_outlined,
                          label: UiText.t(context, 'Hari ini'),
                          value: '${_summary['today']}',
                        ),
                        _SummaryCard(
                          icon: Icons.payments_outlined,
                          label: UiText.t(context, 'Pendapatan'),
                          value: '${_summary['revenue']}',
                        ),
                        _SummaryCard(
                          icon: Icons.star_outline,
                          label: UiText.t(context, 'Rating'),
                          value: '${_summary['rating']}',
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text(UiText.t(context, 'Order chat')),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text(UiText.t(context, 'Marketplace')),
                        ),
                      ],
                      selected: {_subTab},
                      onSelectionChanged: (value) =>
                          setState(() => _subTab = value.first),
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _subTab,
                      children: const [
                        _BusinessChatOrders(),
                        OrdersScreen(
                          initialRole: 'provider',
                          embedded: true,
                          allAccounts: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (businessAccountIds.isNotEmpty)
                _BusinessReviews(accountIds: businessAccountIds)
              else
                const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 128,
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: scheme.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _BusinessChatOrders extends StatefulWidget {
  const _BusinessChatOrders();

  @override
  State<_BusinessChatOrders> createState() => _BusinessChatOrdersState();
}

class _BusinessChatOrdersState extends State<_BusinessChatOrders>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    chatOrdersRefreshTick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _blink.dispose();
    chatOrdersRefreshTick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'driver', 'limit': '50'},
      );
      if (!mounted) return;
      setState(() {
        _orders = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (_) {
      if (mounted) setState(() => _orders = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visible {
    if (_filter == 'all') return _orders;
    return _orders.where((order) {
      final status = '${order['status']}';
      if (_filter == 'new') return status == 'terkirim';
      if (_filter == 'nego') return status == 'ditawar';
      if (_filter == 'active') return status == 'disetujui';
      if (_filter == 'done') return status == 'selesai';
      if (_filter == 'cancel') return status == 'dibatalkan';
      return true;
    }).toList();
  }

  String _statusLabel(String status) {
    const labels = {
      'mengirim': 'Mengirim',
      'terkirim': 'Terkirim',
      'ditawar': 'Ditawar',
      'disetujui': 'Disetujui',
      'batal_diminta': 'Minta batal',
      'dibatalkan': 'Dibatalkan',
      'selesai': 'Selesai',
    };
    return UiText.t(context, labels[status] ?? 'Order');
  }

  List<Widget> _actionsFor(Map<String, dynamic> order) {
    final scheme = Theme.of(context).colorScheme;
    final status = '${order['status']}';
    final widgets = <Widget>[];
    void icon(String action, IconData data, String tooltip,
        {bool danger = false, bool primary = false}) {
      widgets.add(IconButton(
        tooltip: UiText.t(context, tooltip),
        visualDensity: VisualDensity.compact,
        onPressed: () => _run(order, action),
        style: primary
            ? IconButton.styleFrom(
                backgroundColor: scheme.primary.withValues(alpha: 0.12))
            : null,
        icon: Icon(data,
            size: 20,
            color: danger ? scheme.error : (primary ? scheme.primary : null)),
      ));
    }

    if (status == 'terkirim' || status == 'ditawar') {
      if (order['requester_price'] != null) {
        icon('accept', Icons.check_circle_outline, 'Setuju', primary: true);
      }
      icon('offer', Icons.price_change_outlined, 'Tawar');
      icon('cancel', Icons.close, 'Cancel', danger: true);
    } else if (status == 'disetujui') {
      icon('finish', Icons.flag_outlined, 'Selesai', primary: true);
      icon('cancel', Icons.close, 'Cancel', danger: true);
    }
    return widgets;
  }

  Future<void> _run(Map<String, dynamic> order, String action) async {
    final id = order['order_id'];
    if (id is! int) return;
    if (action == 'map') {
      final driverId = order['driver_account_id'];
      if (driverId is int) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OrderTrackScreen(
              order: order,
              driverAccountId: driverId,
              driverName: '${order['driver_name'] ?? ''}',
            ),
          ),
        );
      }
      return;
    }
    if (action == 'rating') {
      final rating = order['rating'] as int?;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Rating')),
          content: Text(
            rating == null
                ? UiText.t(dialogContext, 'Belum ada penilaian')
                : '${'★' * rating}${'☆' * (5 - rating)}\n'
                    '${order['rating_body'] ?? ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ],
        ),
      );
      return;
    }
    String path = '';
    Map<String, dynamic>? body;
    if (action == 'offer') {
      final controller = TextEditingController();
      final value = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Tawar harga')),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration:
                InputDecoration(labelText: UiText.t(dialogContext, 'Harga')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext)
                  .pop(int.tryParse(controller.text.replaceAll('.', ''))),
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      );
      controller.dispose();
      if (value == null || value <= 0) return;
      path = 'chat-orders/$id/offer';
      body = {'price': value, 'lock_price': false};
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Lanjutkan?')),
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
    }
    try {
      await context.read<AuthStore>().api.post(path, body);
      await _load();
      chatOrdersRefreshTick.value++;
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openChat(Map<String, dynamic> order) async {
    final id = order['conversation_id'];
    if (id is! int) return;
    try {
      final data = await context.read<AuthStore>().api.get('conversations/$id');
      final conversation = data is Map && data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
          : null;
      if (conversation != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatRoomScreen(conversation: conversation),
          ),
        );
        if (mounted) _load();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final scheme = Theme.of(context).colorScheme;
    final rows = _visible;
    return Column(
      children: [
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final entry in <String, String>{
                'all': 'Semua',
                'new': 'Baru',
                'nego': 'Nego',
                'active': 'Aktif',
                'done': 'Selesai',
                'cancel': 'Batal',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(UiText.t(context, entry.value),
                        style: const TextStyle(fontSize: 11)),
                    selected: _filter == entry.key,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() => _filter = entry.key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 120),
              children: [
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(UiText.t(context, 'Belum ada order chat')),
                    ),
                  ),
                for (final order in rows)
                  AnimatedBuilder(
                    animation: _blink,
                    builder: (context, child) {
                      final isActive = ![
                        'selesai',
                        'dibatalkan',
                      ].contains('${order['status']}');
                      final glow = isActive ? 0.10 + 0.10 * _blink.value : 0.0;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: isActive
                              ? scheme.primary.withValues(alpha: glow)
                              : null,
                          border: isActive
                              ? Border.all(
                                  color: scheme.primary.withValues(
                                      alpha: 0.4 + 0.4 * _blink.value),
                                )
                              : null,
                        ),
                        child: child,
                      );
                    },
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                AccountTypeAvatar(
                                  account: {
                                    'account_id': order['requester_account_id'],
                                    'display_name': order['requester_name'],
                                    'handle': order['requester_handle'],
                                    'type_code': order['requester_type'],
                                    'avatar_media_id':
                                        order['requester_avatar_media_id'],
                                    'verified':
                                        order['requester_verified'] == true,
                                    'is_active':
                                        order['requester_active'] == true,
                                    'is_online':
                                        order['requester_online'] == true,
                                  },
                                  radius: 18,
                                  showStatusDot: true,
                                  token:
                                      context.read<AuthStore>().api.accessToken,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '${order['requester_name'] ?? ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                          if (order['requester_verified'] ==
                                              true) ...[
                                            const SizedBox(width: 3),
                                            const Icon(
                                              Icons.verified,
                                              size: 14,
                                              color: Color(0xFF16A34A),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        '@${order['requester_handle'] ?? ''}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if ((order['driver_price'] ??
                                            order['requester_price']) !=
                                        null)
                                      Text(
                                        '${order['currency']} ${order['driver_price'] ?? order['requester_price']}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: scheme.primary,
                                        ),
                                      ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip:
                                              UiText.t(context, 'Lihat peta'),
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                              minWidth: 32, minHeight: 32),
                                          onPressed: () => _run(order, 'map'),
                                          icon: const Icon(Icons.route_outlined,
                                              size: 19),
                                        ),
                                        IconButton(
                                          tooltip: UiText.t(context, 'Chat'),
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                              minWidth: 32, minHeight: 32),
                                          onPressed: () => _openChat(order),
                                          icon: const Icon(
                                              Icons.chat_bubble_outline,
                                              size: 19),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Text(
                              '${UiText.t(context, 'Bisnis')}: ${order['driver_name'] ?? ''}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                            Text(
                              '${_statusLabel('${order['status']}')} · '
                              '${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if ('${order['status']}' == 'selesai')
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Builder(builder: (context) {
                                  final rating = order['rating'] as int?;
                                  if (rating == null || rating <= 0) {
                                    return Text(
                                      UiText.t(context, 'Belum dinilai'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    );
                                  }
                                  return Row(
                                    children: [
                                      for (var i = 1; i <= 5; i++)
                                        Icon(
                                          i <= rating
                                              ? Icons.star
                                              : Icons.star_border,
                                          size: 14,
                                          color: const Color(0xFFF59E0B),
                                        ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${order['rating_body'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ),
                                    ],
                                  );
                                }),
                              ),
                            Wrap(spacing: 2, children: _actionsFor(order)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BusinessReviews extends StatefulWidget {
  const _BusinessReviews({required this.accountIds});

  final List<int> accountIds;

  @override
  State<_BusinessReviews> createState() => _BusinessReviewsState();
}

class _BusinessReviewsState extends State<_BusinessReviews> {
  List<Map<String, dynamic>> _reviews = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    chatOrdersRefreshTick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    chatOrdersRefreshTick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<AuthStore>().api;
    final rows = <Map<String, dynamic>>[];
    var total = 0;
    var sum = 0.0;
    for (final accountId in widget.accountIds) {
      try {
        final data = await api.get('accounts/$accountId/reviews');
        if (data is Map && data['data'] is List) {
          for (final item in (data['data'] as List).whereType<Map>()) {
            rows.add({
              ...Map<String, dynamic>.from(item),
              'account_id': accountId,
            });
          }
          final summary = data['summary'] is Map
              ? Map<String, dynamic>.from(data['summary'] as Map)
              : {};
          final count = summary['count'] as int? ?? 0;
          final average = (summary['average'] as num? ?? 0).toDouble();
          total += count;
          sum += average * count;
        }
      } catch (_) {}
    }
    rows.sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    if (!mounted) return;
    setState(() {
      _reviews = rows;
      _summary = {'count': total, 'average': total == 0 ? 0 : sum / total};
      _loading = false;
    });
  }

  Future<void> _reply(Map<String, dynamic> review) async {
    final controller =
        TextEditingController(text: '${review['reply_body'] ?? ''}');
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Balas ulasan')),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: InputDecoration(
            hintText: UiText.t(dialogContext, 'Tulis balasan…'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(UiText.t(dialogContext, 'Kirim')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
            'reviews/${review['review_id']}/reply',
            {'body': text.trim()},
            review['account_id'] is int ? '${review['account_id']}' : null,
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final average = (_summary['average'] as num? ?? 0).toDouble();
    final count = _summary['count'] as int? ?? 0;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Row(
            children: [
              Text(average.toStringAsFixed(1),
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              const Icon(Icons.star, color: Color(0xFFF59E0B), size: 22),
              const SizedBox(width: 8),
              Text(UiText.t(context, '{0} ulasan', ['$count'])),
            ],
          ),
          const SizedBox(height: 12),
          if (_reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                child: Text(UiText.t(context, 'Belum ada ulasan')),
              ),
            ),
          for (final review in _reviews)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${review['display_name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        for (var i = 1; i <= 5; i++)
                          Icon(
                            i <= (review['rating'] as int? ?? 0)
                                ? Icons.star
                                : Icons.star_border,
                            size: 15,
                            color: const Color(0xFFF59E0B),
                          ),
                      ],
                    ),
                    if ('${review['body'] ?? ''}'.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${review['body']}'),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        timeAgo(review['created_at']),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const Divider(height: 18),
                    if ('${review['reply_body'] ?? ''}'.trim().isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.storefront, size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('${review['reply_body']}',
                                style: const TextStyle(fontSize: 13)),
                          ),
                        ],
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _reply(review),
                          icon: const Icon(Icons.reply, size: 16),
                          label: Text(UiText.t(context, 'Balas')),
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
}
