import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../chat/chat_room_screen.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../common.dart';

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({
    super.key,
    required this.orderId,
    this.initial,
  });

  final int orderId;
  final Map<String, dynamic>? initial;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  String get _currency => '${_order?['currency'] ?? 'IDR'}';
  Map<String, dynamic>? _order;
  bool _loading = true;
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _order = widget.initial;
    _load();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      if (['completed', 'cancelled'].contains(_status)) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'orders/${widget.orderId}',
          );
      if (!mounted) return;
      if (data is Map && data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  bool get _isCustomer {
    final order = _order;
    final userId = context.read<AuthStore>().user?['user_id'];
    final customer = order?['customer'];
    return customer is Map && customer['user_id'] == userId;
  }

  bool get _isProvider {
    final order = _order;
    final provider = order?['provider'];
    if (provider is! Map) return false;
    final auth = context.read<AuthStore>();
    return auth.accounts.any(
      (account) => account['account_id'] == provider['account_id'],
    );
  }

  String get _status => '${_order?['status'] ?? ''}';

  String _cancelReason(String code) {
    return switch (code) {
      'out_of_stock' => UiText.t(context, 'Stok habis'),
      'closed' => UiText.t(context, 'Warung tutup'),
      'busy' => UiText.t(context, 'Sedang ramai'),
      'too_far' => UiText.t(context, 'Terlalu jauh'),
      'timeout' => UiText.t(context, 'Tidak dikonfirmasi dalam 3 menit'),
      _ => UiText.t(context, 'Dibatalkan'),
    };
  }

  String _courierText(Map<String, dynamic> courier) {
    final status = '${courier['status'] ?? ''}';
    final driver = '${courier['driver_name'] ?? ''}'.trim();
    final label = switch (status) {
      'mencari' => UiText.t(context, 'Mencari kurir'),
      'ditahan' => UiText.t(context, 'Ditahan'),
      'ditugaskan' => UiText.t(context, 'Ditugaskan'),
      'menuju_pickup' => UiText.t(context, 'Menuju lokasi'),
      'diambil' => UiText.t(context, 'Sudah diambil'),
      'mengantar' => UiText.t(context, 'Mengantar'),
      'selesai' => UiText.t(context, 'Selesai'),
      _ => UiText.t(context, 'Dibatalkan'),
    };
    return driver.isEmpty ? label : '$label · $driver';
  }

  Future<void> _action(String action, [Map<String, dynamic>? body]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'orders/${widget.orderId}/$action',
            body,
          );
      if (!mounted) return;
      if (data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _canEditItems {
    final order = _order;
    if (order == null) return false;
    if ('${order['type']}' == 'ride') return false;
    final items = order['items'];
    if (items is List &&
        items.any((item) =>
            item is Map && '${item['options_text'] ?? ''}'.isNotEmpty)) {
      return false;
    }
    return ['pending', 'accepted', 'in_progress'].contains(_status) &&
        (_isProvider || _isCustomer);
  }

  Future<void> _editItems() async {
    final order = _order;
    if (order == null || !_canEditItems) return;
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final providerId = provider['account_id'];
    if (providerId is! int) return;
    final api = context.read<AuthStore>().api;
    List<Map<String, dynamic>> services = [];
    try {
      final data = await api.get(
        'accounts/$providerId/services',
        query: {'include_inactive': '1'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
          : const [];
      services = rows
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) =>
              item['is_active'] != false &&
              '${item['kind']}' ==
                  ('${order['type']}' == 'food' ? 'product' : 'service'))
          .toList();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    final initial = <int, int>{};
    for (final item in (order['items'] as List? ?? const [])) {
      if (item is Map && item['service_id'] is int) {
        initial[item['service_id'] as int] = (item['quantity'] as num?)?.toInt() ?? 1;
      }
    }
    final result = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _EditItemsSheet(
        services: services,
        initial: initial,
        currency: _currency,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final data = await api.post('orders/${widget.orderId}/items', {
        'items': result,
      });
      if (!mounted) return;
      if (data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final controller = TextEditingController();
    var code = 'out_of_stock';
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Tolak order')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in [
                ('out_of_stock', 'Stok habis'),
                ('closed', 'Warung tutup'),
                ('busy', 'Sedang ramai'),
                ('too_far', 'Terlalu jauh'),
                ('other', 'Lainnya'),
              ])
                RadioListTile<String>(
                  value: entry.$1,
                  groupValue: code,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(UiText.t(dialogContext, entry.$2)),
                  onChanged: (value) =>
                      setDialogState(() => code = value ?? code),
                ),
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Alasan (opsional)'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({
                'reason_code': code,
                'reason': controller.text.trim(),
              }),
              child: Text(UiText.t(dialogContext, 'Tolak')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) await _action('reject', result);
  }

  Map<String, dynamic>? _customerPoint() {
    final order = _order;
    if (order == null) return null;
    final delivery = order['delivery'];
    if (delivery is Map && delivery['lat'] is num && delivery['lng'] is num) {
      return Map<String, dynamic>.from(delivery);
    }
    final location = order['customer_location'];
    if (location is Map && location['lat'] is num && location['lng'] is num) {
      return Map<String, dynamic>.from(location);
    }
    return null;
  }

  Future<void> _navigateToCustomer() async {
    final order = _order;
    final point = _customerPoint();
    if (order == null || point == null) {
      showErrorSnack(context, UiText.t(context, 'Lokasi pemesan belum tersedia.'));
      return;
    }
    final customerName =
        '${(order['customer'] as Map?)?['display_name'] ?? UiText.t(context, 'Pemesan')}';
    final target = DirectionTarget(
      name: customerName,
      lat: (point['lat'] as num).toDouble(),
      lng: (point['lng'] as num).toDouble(),
    );
    final previous = DirectionService.instance.active;
    if (previous != null && previous.accountId != target.accountId) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(UiText.t(dialogContext, 'Ganti rute aktif dengan rute ke pemesan?')),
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
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  Future<void> _requestCourier() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'orders/${widget.orderId}/courier',
          );
      if (!mounted) return;
      if (data['job'] is Map) {
        await _load();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Mencari kurir'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(UiText.t(context, 'Batalkan order?')),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
              labelText: UiText.t(context, 'Alasan (opsional)')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Tidak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(UiText.t(context, 'Batalkan')),
          ),
        ],
      ),
    );
    if (reason != null) {
      await _action('cancel', {'reason': reason});
    }
  }

  Future<void> _chat() async {
    final order = _order;
    if (order == null) return;
    try {
      final body = _isCustomer
          ? {
              'type': 'direct',
              'account_id': (order['provider'] as Map)['account_id'],
            }
          : {
              'type': 'direct',
              'user_id': (order['customer'] as Map)['user_id'],
            };
      final providerId = (order['provider'] as Map)['account_id'];
      final data = await context.read<AuthStore>().api.post(
            'conversations',
            body,
            _isProvider && providerId is int ? '$providerId' : null,
          );
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _timeline() {
    final order = _order;
    final isDelivery = order?['delivery'] is Map;
    final steps = <(String, String)>[
      ('pending', 'Menunggu konfirmasi'),
      ('accepted', 'Diterima'),
      ('in_progress', 'Diproses'),
      if (isDelivery) ('delivering', 'Diantar'),
      ('completed', 'Selesai'),
    ];
    final orderIndex = switch (_status) {
      'pending' => 0,
      'accepted' => 1,
      'in_progress' => 2,
      'delivering' => isDelivery ? 3 : 2,
      'completed' => steps.length - 1,
      _ => 0,
    };
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0)
                Expanded(
                  flex: 1,
                  child: Container(
                    height: 2,
                    color: i <= orderIndex
                        ? scheme.primary
                        : scheme.outlineVariant,
                  ),
                ),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      i <= orderIndex
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: i <= orderIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      UiText.t(context, steps[i].$2),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        height: 1.15,
                        fontWeight: i == orderIndex
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: i <= orderIndex
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    if (_loading && order == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: Text(UiText.t(context, 'Order'))),
        body: Center(child: Text(UiText.t(context, 'Order tidak ditemukan'))),
      );
    }
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final items = order['items'] is List ? order['items'] as List : const [];
    final events = order['events'] is List ? order['events'] as List : const [];
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    return Scaffold(
      appBar: AppBar(
        title: Text('${order['code'] ?? UiText.t(context, 'Order')}'),
        actions: [
          if (_isProvider && _customerPoint() != null)
            IconButton(
              onPressed: _navigateToCustomer,
              icon: const Icon(Icons.directions_outlined),
              tooltip: UiText.t(context, 'Rute ke pemesan'),
            ),
          IconButton(
            onPressed: _chat,
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: UiText.t(context, 'Chat'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: orderStatusColor(_status).withValues(alpha: 0.10),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    _status == 'completed'
                        ? Icons.check_circle
                        : _status == 'cancelled'
                            ? Icons.cancel
                            : Icons.local_shipping_outlined,
                    color: orderStatusColor(_status),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(orderStatusLabel(_status),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: orderStatusColor(_status),
                            )),
                        Text(
                            '${orderTypeLabel(order['type'] as String?)} • ${formatWhen(order['created_at'])}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Text(formatMoney('${order['currency'] ?? 'IDR'}', (order['total'] as num?) ?? 0),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_status != 'cancelled') _timeline(),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(typeIcon(provider['type_code'] as String?)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${provider['display_name'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('@${provider['handle'] ?? ''}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                  const Divider(height: 22),
                  for (final item in items)
                    if (item is Map)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${item['quantity']}× ${item['name'] ?? ''}'),
                                  if ('${item['options_text'] ?? ''}'
                                      .isNotEmpty)
                                    Text(
                                      '${item['options_text']}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(formatMoney('${order['currency'] ?? 'IDR'}', (item['subtotal'] as num?) ?? 0)),
                          ],
                        ),
                      ),
                  const Divider(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        UiText.t(context, 'Subtotal'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        formatMoney(
                          '${order['currency'] ?? 'IDR'}',
                          (order['subtotal'] as num?) ?? 0,
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if (((order['delivery_fee'] as num?) ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          UiText.t(context, 'Ongkir'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          formatMoney(
                            '${order['currency'] ?? 'IDR'}',
                            (order['delivery_fee'] as num?) ?? 0,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(UiText.t(context, 'Pembayaran'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${order['payment_method'] == 'cash' ? UiText.t(context, 'Tunai') : UiText.t(context, 'Transfer')} • $paymentStatus',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if ('${order['notes'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(UiText.t(
                      context,
                      'Catatan: {0}',
                      ['${order['notes']}'],
                    )),
                  ],
                  if (order['cancel_code'] != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _cancelReason('${order['cancel_code']}'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (order['delivery'] is Map) ...[
                    const SizedBox(height: 8),
                    Text(
                      UiText.t(context, 'Antar: {0}', [
                        '${(order['delivery'] as Map)['address'] ?? '${(order['delivery'] as Map)['lat']}, ${(order['delivery'] as Map)['lng']}'}'
                      ]),
                    ),
                    if (order['courier'] is Map) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.delivery_dining_outlined, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _courierText(
                                Map<String, dynamic>.from(
                                  order['courier'] as Map,
                                ),
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (order['dropoff'] is Map) ...[
                    const SizedBox(height: 8),
                    Text(
                      UiText.t(context, 'Tujuan: {0}', [
                        '${(order['dropoff'] as Map)['address'] ?? '${(order['dropoff'] as Map)['lat']}, ${(order['dropoff'] as Map)['lng']}'}'
                      ]),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(UiText.t(context, 'Riwayat status'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (final event in events)
                    if (event is Map)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.circle,
                            size: 10,
                            color:
                                orderStatusColor(event['status'] as String?)),
                        title:
                            Text(orderStatusLabel(event['status'] as String?)),
                        subtitle: Text(
                            '${event['note'] ?? ''} • ${formatWhen(event['created_at'])}'),
                      ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          ..._actions(),
        ],
      ),
    );
  }

  List<Widget> _actions() {
    final widgets = <Widget>[];
    if (_isProvider) {
      final deliveryMode = '${_order?['delivery_mode'] ?? 'external'}';
      final paymentMethod = '${_order?['payment_method'] ?? 'cash'}';
      final prepaidPending = _order?['delivery'] is Map &&
          (deliveryMode != 'internal' || paymentMethod == 'transfer') &&
          '${_order?['payment_status'] ?? 'unpaid'}' != 'paid';
      if (_status == 'pending') {
        widgets.add(FilledButton(
          onPressed: _busy || prepaidPending ? null : () => _action('accept'),
          child: Text(UiText.t(context, 'Terima order')),
        ));
        widgets.add(const SizedBox(height: 8));
        widgets.add(OutlinedButton(
          onPressed: _busy ? null : _reject,
          child: Text(UiText.t(context, 'Tolak order')),
        ));
      } else if (_status == 'accepted') {
        widgets.add(FilledButton(
          onPressed: _busy ? null : () => _action('progress'),
          child: Text(UiText.t(context, 'Mulai proses')),
        ));
      } else if (_status == 'in_progress' && _order?['type'] == 'food') {
        final hasDelivery = _order?['delivery'] is Map;
        widgets.add(FilledButton(
          onPressed: _busy
              ? null
              : () => _action(hasDelivery ? 'deliver' : 'complete'),
          child: Text(
            UiText.t(context, hasDelivery ? 'Mulai antar' : 'Siap diambil'),
          ),
        ));
      }
      final courier = _order?['courier'];
      if (_order?['delivery'] is Map &&
          '${_order?['delivery_mode'] ?? 'external'}' != 'internal' &&
          ['accepted', 'in_progress'].contains(_status) &&
          (courier == null ||
              ['batal', 'selesai'].contains('${(courier as Map)['status']}'))) {
        widgets.add(const SizedBox(height: 8));
        widgets.add(OutlinedButton.icon(
          onPressed: _busy ? null : _requestCourier,
          icon: const Icon(Icons.campaign_outlined),
          label: Text(UiText.t(context, 'Cari kurir')),
        ));
      }
      if (_canEditItems) {
        widgets.add(const SizedBox(height: 8));
        widgets.add(OutlinedButton.icon(
          onPressed: _busy ? null : _editItems,
          icon: const Icon(Icons.edit_note),
          label: Text(UiText.t(context, 'Ubah item')),
        ));
      }
      final pickupInProgress = _status == 'in_progress' &&
          _order?['type'] == 'food' &&
          _order?['delivery'] is! Map;
      if (['accepted', 'in_progress', 'delivering'].contains(_status) &&
          !pickupInProgress) {
        widgets.add(const SizedBox(height: 8));
        widgets.add(OutlinedButton(
          onPressed: _busy ? null : () => _action('complete'),
          child: Text(UiText.t(context, 'Selesaikan order')),
        ));
      }
      if (_status != 'cancelled' &&
          '${_order?['payment_status'] ?? 'unpaid'}' != 'paid') {
        widgets.add(const SizedBox(height: 8));
        widgets.add(OutlinedButton(
          onPressed:
              _busy ? null : () => _action('payment', {'status': 'paid'}),
          child: Text(UiText.t(context, 'Tandai sudah dibayar')),
        ));
      }
    }
    if (['pending', 'accepted'].contains(_status) &&
        (_isCustomer || _isProvider)) {
      widgets.add(const SizedBox(height: 8));
      widgets.add(TextButton(
        onPressed: _busy ? null : _cancel,
        child: Text(UiText.t(context, 'Batalkan order'),
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ));
    }
    return widgets;
  }
}


class _EditItemsSheet extends StatefulWidget {
  const _EditItemsSheet({
    required this.services,
    required this.initial,
    required this.currency,
  });

  final List<Map<String, dynamic>> services;
  final Map<int, int> initial;
  final String currency;

  @override
  State<_EditItemsSheet> createState() => _EditItemsSheetState();
}

class _EditItemsSheetState extends State<_EditItemsSheet> {
  late final Map<int, int> _qty = Map<int, int>.from(widget.initial);

  num _unitPrice(Map<String, dynamic> service) {
    final price = (service['price'] as num?)?.toDouble() ?? 0;
    final discount = (service['discount_price'] as num?)?.toDouble();
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  num get _total {
    var total = 0.0;
    for (final service in widget.services) {
      final id = service['service_id'] as int;
      total += _unitPrice(service) * (_qty[id] ?? 0);
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Ubah item'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    formatMoney(widget.currency, _total),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final service in widget.services)
                    _row(service, scheme),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(UiText.t(context, 'Batal')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        final items = <Map<String, dynamic>>[
                          for (final service in widget.services)
                            if ((_qty[service['service_id'] as int] ?? 0) > 0)
                              {
                                'service_id': service['service_id'],
                                'quantity': _qty[service['service_id'] as int],
                              },
                        ];
                        if (items.isEmpty) return;
                        Navigator.of(context).pop(items);
                      },
                      child: Text(UiText.t(context, 'Simpan perubahan')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> service, ColorScheme scheme) {
    final id = service['service_id'] as int;
    final qty = _qty[id] ?? 0;
    final stock = (service['stock_quantity'] as num?)?.toInt();
    final max = service['track_stock'] == true && stock != null
        ? stock + (widget.initial[id] ?? 0)
        : null;
    final canAdd = max == null || qty < max;
    final price = _unitPrice(service);
    final original = (service['price'] as num?) ?? 0;
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 8),
      title: Text('${service['name'] ?? ''}'),
      subtitle: Row(
        children: [
          if (price < original) ...[
            Text(
              formatMoney(widget.currency, original),
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            formatMoney(widget.currency, price),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: price < original ? scheme.primary : null,
            ),
          ),
          if (max != null) ...[
            const SizedBox(width: 8),
            Text('· ${UiText.t(context, 'stok')} $stock'),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: qty <= 0 ? null : () => setState(() => _qty[id] = qty - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$qty'),
          IconButton(
            onPressed: canAdd ? () => setState(() => _qty[id] = qty + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
