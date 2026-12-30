import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../services/direction_service.dart';
import '../../state/order_navigation.dart';
import '../chat/chat_room_screen.dart';
import '../map/directions_screen.dart';
import '../orders/order_payment_screen.dart';
import '../orders/broadcast_status_screen.dart';
import '../orders/order_detail_screen.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import 'order_track_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

/// Personal-account chat order history (orders this user placed).
class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _marketOrders = [];
  List<Map<String, dynamic>> _broadcastJobs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'requester', 'limit': '50'},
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
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders',
        query: {'role': 'customer', 'limit': '50'},
      );
      if (mounted) {
        setState(() {
          _marketOrders = data is Map && data['data'] is List
              ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
              : [];
        });
      }
    } catch (_) {
      if (mounted) setState(() => _marketOrders = []);
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'broadcast/requester',
      );
      if (mounted) {
        setState(() {
          _broadcastJobs = data is Map && data['data'] is List
              ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
              : [];
        });
      }
    } catch (_) {
      if (mounted) setState(() => _broadcastJobs = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Chat orders and automatic driver jobs in one combined, time-sorted list.
  List<Map<String, dynamic>> get _entries {
    final list = <Map<String, dynamic>>[
      for (final order in _orders) {...order, '_kind': 'chat'},
      for (final job in _broadcastJobs) {...job, '_kind': 'broadcast'},
    ];
    list.sort((a, b) =>
        '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'));
    return list;
  }

  Widget _broadcastCard(Map<String, dynamic> job) {
    final scheme = Theme.of(context).colorScheme;
    final status = '${job['status'] ?? ''}';
    final statusLabel = broadcastStatusLabel(context, job);
    final statusColor = switch (status) {
      'selesai' => context.sekitar.success,
      'batal' || 'kedaluwarsa' => scheme.error,
      'mencari' || 'ditahan' => context.sekitar.warningBright,
      _ => scheme.primary,
    };
    final driverMap = job['driver'] is Map
        ? Map<String, dynamic>.from(job['driver'] as Map)
        : null;
    final driverName =
        '${driverMap?['display_name'] ?? job['driver_name'] ?? ''}'.trim();
    final driverHandle = '${driverMap?['handle'] ?? ''}'.trim();
    final rating = job['rating'] as int?;
    final paid = '${job['payment_status'] ?? 'unpaid'}' == 'paid';
    final pendingPay = '${job['payment_record_status'] ?? ''}' == 'pending';
    final cashPayable = !paid &&
        !pendingPay &&
        ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar', 'selesai']
            .contains(status);
    final driver = driverMap ??
        <String, dynamic>{
          'account_id': job['driver_account_id'],
          'display_name':
              driverName.isNotEmpty ? driverName : UiText.t(context, 'Driver'),
          'handle': '',
          'type_code': '${job['vehicle'] ?? 'motor'}' == 'mobil'
              ? 'driver_mobil'
              : 'driver_motor',
          'is_active': true,
          'is_online': true,
        };
    final price = (job['price'] as num?)?.toInt() ?? 0;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow.withValues(alpha: 0.62),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  BroadcastStatusScreen(jobId: job['job_id'] as int),
            ),
          );
          if (mounted) _load();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AccountTypeAvatar(
                    account: driver,
                    radius: 22,
                    token: context.read<AuthStore>().api.accessToken,
                    showStatusDot: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driverName.isNotEmpty
                              ? driverName
                              : UiText.t(context, 'Driver'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          driverHandle.isNotEmpty
                              ? '@$driverHandle · ${timeAgo(job['created_at'])}'
                              : timeAgo(job['created_at']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.route,
                                size: 14, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 4),
                            Text(
                              '${((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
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
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => _openBroadcastChat(job),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 17),
                    label: Text(UiText.t(context, 'Chat')),
                  ),
                  TextButton.icon(
                    onPressed: () => _openBroadcastMap(job),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.map_outlined, size: 17),
                    label: Text(UiText.t(context, 'Jalur')),
                  ),
                  if (cashPayable)
                    TextButton.icon(
                      onPressed: () => _openBroadcastPay(job),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: Text(UiText.t(context, 'Bayar')),
                    ),
                  const Spacer(),
                  if (status == 'selesai')
                    rating == null
                        ? TextButton.icon(
                            onPressed: () => _rateBroadcast(job),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 32),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              tapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.star_outline, size: 17),
                            label: Text(UiText.t(context, 'Beri penilaian')),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 1; i <= 5; i++)
                                Icon(
                                  i <= rating
                                      ? Icons.star
                                      : Icons.star_border,
                                  size: 15,
                                  color: context.sekitar.warningBright,
                                ),
                            ],
                          ),
                  const SizedBox(width: 6),
                  Text(
                    formatMoney('${job['currency'] ?? 'IDR'}', price),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBroadcastChat(Map<String, dynamic> job) async {
    final driverId = job['driver_account_id'];
    if (driverId is! int || driverId <= 0) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BroadcastStatusScreen(jobId: job['job_id'] as int),
        ),
      );
      if (mounted) _load();
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': driverId,
      });
      final raw = data['conversation'];
      final conversation = raw is Map
          ? Map<String, dynamic>.from(raw)
          : null;
      if (conversation != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatRoomScreen(conversation: conversation),
          ),
        );
        if (mounted) _load();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openPay(Map<String, dynamic> order) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: order),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openBroadcastMap(Map<String, dynamic> job) async {
    final pickupLat = (job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (job['pickup_lng'] as num?)?.toDouble();
    final dropLat = (job['drop_lat'] as num?)?.toDouble();
    final dropLng = (job['drop_lng'] as num?)?.toDouble();
    final status = '${job['status'] ?? ''}';
    final active = ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
        .contains(status);
    final driverId = job['driver_account_id'];
    if (active && pickupLat != null && pickupLng != null) {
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
      final delivering = ['diambil', 'mengantar'].contains(status);
      final target = delivering && dropOff != null ? dropOff : pickup;
      final next = delivering ? null : dropOff;
      DirectionService.instance.start(target);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DirectionsScreen(target: target, nextTarget: next),
        ),
      );
      if (mounted) _load();
      return;
    }
    if (driverId is int && pickupLat != null && pickupLng != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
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
            driverName:
                '${(job['driver'] is Map ? (job['driver'] as Map)['display_name'] : null) ?? job['driver_name'] ?? ''}',
          ),
        ),
      );
      if (mounted) _load();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BroadcastStatusScreen(jobId: job['job_id'] as int),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openBroadcastPay(Map<String, dynamic> job) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: job, kind: 'broadcast'),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _rateBroadcast(Map<String, dynamic> job) async {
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
                        color: context.sekitar.warningBright,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: controller,
                maxLines: 3,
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
        'broadcast/${job['job_id']}/rate',
        {'rating': stars, 'body': text.trim()},
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _status(String status, {String? phase, String? cancelledBy}) {
    if (status == 'dibatalkan') {
      if (cancelledBy == 'driver') return UiText.t(context, 'Ditolak driver');
      if (cancelledBy == 'system') return UiText.t(context, 'Kedaluwarsa');
      if (cancelledBy == 'requester') {
        return UiText.t(context, 'Dibatalkan pemesan');
      }
    }
    if (status == 'disetujui') {
      return UiText.t(
        context,
        phase == 'delivering' ? 'Sedang diantar' : 'Sedang dijemput',
      );
    }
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

  Color _statusColor(ColorScheme scheme, String status) {
    return switch (status) {
      'selesai' => context.sekitar.success,
      'dibatalkan' => scheme.error,
      'disetujui' => scheme.primary,
      'ditawar' => context.sekitar.warningBright,
      _ => scheme.onSurfaceVariant,
    };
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
      }
    } catch (_) {}
  }

  void _openMap(Map<String, dynamic> order) {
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
  }

  Future<void> _rate(Map<String, dynamic> order) async {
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
                        color: context.sekitar.warningBright,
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
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _showRating(Map<String, dynamic> order) {
    final rating = order['rating'] as int? ?? 0;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Rating')),
        content: Text(
          '${'★' * rating}${'☆' * (5 - rating)}\n'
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
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Riwayat order'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.only(top: 4, bottom: 24),
                itemCount: (entries.isEmpty && _marketOrders.isEmpty)
                    ? 1
                    : entries.length +
                        (_marketOrders.isEmpty ? 0 : _marketOrders.length + 1),
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  if (entries.isEmpty && _marketOrders.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 80),
                      child: Center(
                        child: Text(
                          UiText.t(context, 'Belum ada riwayat order'),
                        ),
                      ),
                    );
                  }
                  if (index >= entries.length) {
                    final marketIndex = index - entries.length;
                    if (marketIndex == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                        child: Text(
                          UiText.t(context, 'Order marketplace'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }
                    final market = _marketOrders[marketIndex - 1];
                    final provider = market['provider'] is Map
                        ? Map<String, dynamic>.from(market['provider'] as Map)
                        : <String, dynamic>{};
                    return ListTile(
                      leading: const Icon(Icons.storefront_outlined),
                      title: Text(
                        '${provider['display_name'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${orderStatusLabel('${market['status']}')} · '
                        '${timeAgo(market['created_at'])}',
                      ),
                      trailing: Text(
                        formatMoney('${market['currency'] ?? 'IDR'}', (market['total'] as num?) ?? 0),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OrderDetailScreen(
                              orderId: market['order_id'] as int,
                              initial: market,
                            ),
                          ),
                        );
                        if (mounted) _load();
                      },
                    );
                  }
                  final entry = entries[index];
                  if ('${entry['_kind']}' == 'broadcast') {
                    return _broadcastCard(entry);
                  }
                  final order = entry;
                  final status = '${order['status']}';
                  final price =
                      currentOrderPrice(order);
                  final rating = order['rating'] as int?;
                  final driver = <String, dynamic>{
                    'account_id': order['driver_account_id'],
                    'display_name': order['driver_name'],
                    'handle': order['driver_handle'],
                    'type_code': order['driver_type'],
                    'avatar_media_id': order['driver_avatar_media_id'],
                    'verified': order['driver_verified'] == true,
                    'is_active': order['driver_active'] == true,
                    'is_online': order['driver_online'] == true,
                  };
                  final color = _statusColor(scheme, status);
                  return Card(
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: scheme.surfaceContainerLow.withValues(alpha: 0.62),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AccountTypeAvatar(
                                account: driver,
                                radius: 22,
                                token:
                                    context.read<AuthStore>().api.accessToken,
                                showStatusDot: true,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${order['driver_name'] ?? ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (order['driver_verified'] ==
                                            true) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.verified,
                                            size: 16,
                                            color: context.sekitar.success,
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      '@${order['driver_handle'] ?? ''} · '
                                      '${timeAgo(order['created_at'])}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Icon(Icons.route,
                                            size: 14,
                                            color: scheme.onSurfaceVariant),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _status(status,
                                      phase: '${order['trip_phase'] ?? ''}',
                                      cancelledBy:
                                          '${order['cancelled_by'] ?? ''}'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => _openChat(order),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: const Size(0, 32),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.chat_bubble_outline,
                                    size: 17),
                                label: Text(UiText.t(context, 'Chat')),
                              ),
                              TextButton.icon(
                                onPressed: () => _openMap(order),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: const Size(0, 32),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.map_outlined, size: 17),
                                label: Text(UiText.t(context, 'Jalur')),
                              ),
                              if ('${order['payment_status'] ?? 'unpaid'}' !=
                                      'paid' &&
                                  '${order['payment_record_status'] ?? ''}' !=
                                      'pending' &&
                                  ['disetujui', 'selesai'].contains(status))
                                TextButton.icon(
                                  onPressed: () => _openPay(order),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(Icons.payments_outlined,
                                      size: 17),
                                  label: Text(UiText.t(context, 'Bayar')),
                                ),
                              const Spacer(),
                              if (status == 'selesai')
                                rating == null
                                    ? TextButton.icon(
                                        onPressed: () => _rate(order),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          minimumSize: const Size(0, 32),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(Icons.star_outline,
                                            size: 17),
                                        label: Text(
                                          UiText.t(context, 'Beri penilaian'),
                                        ),
                                      )
                                    : TextButton(
                                        onPressed: () => _showRating(order),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          minimumSize: const Size(0, 32),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (var i = 1; i <= 5; i++)
                                              Icon(
                                                i <= rating
                                                    ? Icons.star
                                                    : Icons.star_border,
                                                size: 15,
                                                color: context.sekitar.warningBright,
                                              ),
                                          ],
                                        ),
                                      ),
                              if (price != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  formatMoney('${order['currency']}', price),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
