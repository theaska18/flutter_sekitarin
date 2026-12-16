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
  String? _deliveryAddressLabel;
  String? _reverseCoords;
  bool _reverseBusy = false;

  @override
  void initState() {
    super.initState();
    _order = widget.initial;
    _load();
    if (widget.initial != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _ensureDeliveryAddress());
    }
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
        _ensureDeliveryAddress();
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

  Future<void> _ensureDeliveryAddress() async {
    final delivery = _order?['delivery'];
    if (delivery is! Map) return;
    if ('${delivery['address'] ?? ''}'.trim().isNotEmpty) return;
    final lat = delivery['lat'];
    final lng = delivery['lng'];
    if (lat is! num || lng is! num) return;
    final key = '$lat,$lng';
    if (_reverseCoords == key || _reverseBusy) return;
    _reverseBusy = true;
    try {
      final data = await context.read<AuthStore>().api.get(
            'geocode/reverse',
            query: {'lat': '$lat', 'lng': '$lng'},
          );
      if (!mounted) return;
      final first = data is Map && data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : null;
      final address = '${first?['address'] ?? ''}'.trim();
      final street = '${first?['street'] ?? ''}'.trim();
      final name = '${first?['name'] ?? ''}'.trim();
      final label = address.isNotEmpty
          ? address
          : (street.isNotEmpty ? street : name);
      setState(() {
        _reverseCoords = key;
        if (label.isNotEmpty) _deliveryAddressLabel = label;
      });
    } catch (_) {
      // Coordinates remain the fallback when reverse geocoding fails.
    } finally {
      _reverseBusy = false;
    }
  }

  String _paymentStatusLabel(String status) {
    return switch (status) {
      'paid' => UiText.t(context, 'Lunas'),
      'unpaid' => UiText.t(context, 'Belum dibayar'),
      'failed' => UiText.t(context, 'Gagal'),
      'refunded' => UiText.t(context, 'Dikembalikan'),
      _ => status,
    };
  }

  bool _canMarkPaid() {
    final order = _order;
    if (order == null || !_isProvider) return false;
    if (_status == 'cancelled') return false;
    if ('${order['payment_status'] ?? 'unpaid'}' == 'paid') return false;
    if ('${order['payment_method'] ?? 'cash'}' == 'cash') {
      return ['accepted', 'in_progress', 'delivering', 'completed']
          .contains(_status);
    }
    return true;
  }

  Widget _timeline() {
    final order = _order;
    final isDelivery = order?['delivery'] is Map;
    final steps = <(String, String)>[
      ('pending', 'Menunggu'),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                flex: 3,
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
                        fontSize: 10.5,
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

  List<Widget> _primaryActions(BuildContext context) {
    final widgets = <Widget>[];
    if (!_isProvider) return widgets;
    final scheme = Theme.of(context).colorScheme;
    final deliveryMode = '${_order?['delivery_mode'] ?? 'external'}';
    final paymentMethod = '${_order?['payment_method'] ?? 'cash'}';
    final prepaidPending = _order?['delivery'] is Map &&
        (deliveryMode != 'internal' || paymentMethod == 'transfer') &&
        '${_order?['payment_status'] ?? 'unpaid'}' != 'paid';
    if (_status == 'pending') {
      widgets.add(FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: _busy || prepaidPending ? null : () => _action('accept'),
        child: Text(UiText.t(context, 'Terima order')),
      ));
      widgets.add(OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: scheme.error,
          side: BorderSide(color: scheme.error.withValues(alpha: 0.6)),
        ),
        onPressed: _busy ? null : _reject,
        child: Text(UiText.t(context, 'Tolak order')),
      ));
    } else if (_status == 'accepted') {
      widgets.add(FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: _busy ? null : () => _action('progress'),
        child: Text(UiText.t(context, 'Mulai proses')),
      ));
    } else if (_status == 'in_progress' && _order?['type'] == 'food') {
      final hasDelivery = _order?['delivery'] is Map;
      widgets.add(FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: _busy
            ? null
            : () => _action(hasDelivery ? 'deliver' : 'complete'),
        child: Text(
          UiText.t(context, hasDelivery ? 'Mulai antar' : 'Siap diambil'),
        ),
      ));
    }
    return widgets;
  }

  List<Widget> _secondaryActions(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final widgets = <Widget>[];
    if (_isProvider) {
      final courier = _order?['courier'];
      if (_order?['delivery'] is Map &&
          '${_order?['delivery_mode'] ?? 'external'}' != 'internal' &&
          ['accepted', 'in_progress'].contains(_status) &&
          (courier == null ||
              ['batal', 'selesai'].contains('${(courier as Map)['status']}'))) {
        widgets.add(OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          onPressed: _busy ? null : _requestCourier,
          icon: const Icon(Icons.campaign_outlined, size: 18),
          label: Text(UiText.t(context, 'Cari kurir')),
        ));
      }
      if (_canEditItems) {
        widgets.add(OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          onPressed: _busy ? null : _editItems,
          icon: const Icon(Icons.edit_note, size: 18),
          label: Text(UiText.t(context, 'Ubah item')),
        ));
      }
      final pickupInProgress = _status == 'in_progress' &&
          _order?['type'] == 'food' &&
          _order?['delivery'] is! Map;
      if (['accepted', 'in_progress', 'delivering']
              .contains(_status) &&
          !pickupInProgress) {
        widgets.add(OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          onPressed: _busy ? null : () => _action('complete'),
          child: Text(UiText.t(context, 'Selesaikan order')),
        ));
      }
    }
    if (['pending', 'accepted'].contains(_status) &&
        (_isCustomer || _isProvider)) {
      widgets.add(TextButton(
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
        onPressed: _busy ? null : _cancel,
        child: Text(
          UiText.t(context, 'Batalkan order'),
          style: TextStyle(color: scheme.error),
        ),
      ));
    }
    return widgets;
  }

  Widget _actionButtons(BuildContext context) {
    final primary = _primaryActions(context);
    if (primary.isEmpty) return const SizedBox.shrink();
    if (primary.length > 1) {
      return Row(
        children: [
          Expanded(child: primary[0]),
          const SizedBox(width: 8),
          Expanded(child: primary[1]),
        ],
      );
    }
    return SizedBox(width: double.infinity, height: 48, child: primary.first);
  }

  Widget _statusCard(
    BuildContext context,
    ColorScheme scheme,
    Map<String, dynamic> order,
  ) {
    final statusColor = orderStatusColor(_status);
    return Card(
      color: statusColor.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              _status == 'completed'
                  ? Icons.check_circle
                  : _status == 'cancelled'
                      ? Icons.cancel
                      : Icons.local_shipping_outlined,
              color: statusColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    orderStatusLabel(_status),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${orderTypeLabel(order['type'] as String?)} • '
                    '${UiText.t(context, 'Dibuat {0}', [formatWhen(order['created_at'])])}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMoney(_currency, (order['total'] as num?) ?? 0),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _itemsCard(
    BuildContext context,
    ColorScheme scheme,
    Map<String, dynamic> order,
    Map<String, dynamic> provider,
    List items,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                Text(
                  '@${provider['handle'] ?? ''}',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const Divider(height: 20),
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
                            Text('${item['quantity']}× ${item['name'] ?? ''}'),
                            if ('${item['options_text'] ?? ''}'.isNotEmpty)
                              Text(
                                '${item['options_text']}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(formatMoney(
                        _currency,
                        (item['subtotal'] as num?) ?? 0,
                      )),
                    ],
                  ),
                ),
            const Divider(height: 20),
            _summaryRow(
              context,
              UiText.t(context, 'Subtotal'),
              formatMoney(_currency, (order['subtotal'] as num?) ?? 0),
            ),
            if (((order['delivery_fee'] as num?) ?? 0) > 0)
              _summaryRow(
                context,
                UiText.t(context, 'Ongkir'),
                formatMoney(_currency, (order['delivery_fee'] as num?) ?? 0),
              ),
            if ('${order['notes'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                UiText.t(context, 'Catatan: {0}', ['${order['notes']}']),
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
            if (order['cancel_code'] != null) ...[
              const SizedBox(height: 8),
              Text(
                _cancelReason('${order['cancel_code']}'),
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _paymentDeliveryCard(
    BuildContext context,
    ColorScheme scheme,
    Map<String, dynamic> order,
  ) {
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paid = paymentStatus == 'paid';
    final payColor = paid
        ? (dark ? const Color(0xFF4ADE80) : const Color(0xFF166534))
        : (dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final methodLabel = order['payment_method'] == 'cash'
        ? UiText.t(context, 'Tunai')
        : UiText.t(context, 'Transfer');
    final delivery = order['delivery'] is Map
        ? Map<String, dynamic>.from(order['delivery'] as Map)
        : null;
    final isInternal = '${order['delivery_mode'] ?? 'external'}' == 'internal';
    final deliveryAddress = '${delivery?['address'] ?? ''}'.trim();
    final lat = delivery?['lat'];
    final lng = delivery?['lng'];
    final coords =
        lat is num && lng is num ? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}' : '';
    final addressText = deliveryAddress.isNotEmpty
        ? deliveryAddress
        : (_deliveryAddressLabel ?? coords);
    final dropoff = order['dropoff'] is Map
        ? Map<String, dynamic>.from(order['dropoff'] as Map)
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Pembayaran',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                Text(
                  methodLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: payColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _paymentStatusLabel(paymentStatus),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: payColor,
                    ),
                  ),
                ),
              ],
            ),
            if (_canMarkPaid()) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _action('payment', {'status': 'paid'}),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: Text(UiText.t(context, 'Tandai sudah dibayar')),
                ),
              ),
            ],
            if (delivery != null) ...[
              const Divider(height: 22),
              Row(
                children: [
                  Icon(
                    isInternal
                        ? Icons.home_work_outlined
                        : Icons.delivery_dining_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Cara pengiriman'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          isInternal
                              ? UiText.t(
                                  context,
                                  'Kirim internal · dikirim sendiri oleh usaha',
                                )
                              : UiText.t(
                                  context,
                                  'Diantar · penawaran kurir makanan',
                                ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.place_outlined, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Alamat pengantaran'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          addressText.isNotEmpty
                              ? addressText
                              : UiText.t(context, 'Lokasi belum tersedia'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (deliveryAddress.isNotEmpty && coords.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              coords,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_isProvider && _customerPoint() != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SizedBox(
                    height: 44,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _busy ? null : _navigateToCustomer,
                      icon: const Icon(Icons.directions_outlined, size: 18),
                      label: Text(UiText.t(context, 'Lihat rute')),
                    ),
                  ),
                ),
              if (order['courier'] is Map) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.delivery_dining_outlined, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _courierText(Map<String, dynamic>.from(
                          order['courier'] as Map,
                        )),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
            if (dropoff != null) ...[
              const Divider(height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.flag_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Tujuan'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${dropoff['address'] ?? '${dropoff['lat']}, ${dropoff['lng']}'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget? _historySection(BuildContext context, List events) {
    final grouped = <Map<String, dynamic>>[];
    for (final event in events) {
      if (event is! Map) continue;
      final status = '${event['status'] ?? ''}';
      final line =
          '${event['note'] ?? ''} • ${formatWhen(event['created_at'])}';
      if (grouped.isNotEmpty && grouped.last['status'] == status) {
        (grouped.last['lines'] as List<String>).add(line);
      } else {
        grouped.add({
          'status': status,
          'lines': <String>[line],
        });
      }
    }
    if (grouped.isEmpty) return null;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          UiText.t(context, 'Riwayat status'),
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (final group in grouped)
                ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  leading: Icon(
                    Icons.circle,
                    size: 10,
                    color: orderStatusColor(group['status'] as String?),
                  ),
                  title: Text(orderStatusLabel(group['status'] as String?)),
                  subtitle: Text(
                    (group['lines'] as List<String>).join('\n'),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomActionBar(BuildContext context, ColorScheme scheme) {
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: _actionButtons(context),
            ),
          ),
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
    final scheme = Theme.of(context).colorScheme;
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final items = order['items'] is List ? order['items'] as List : const [];
    final events = order['events'] is List ? order['events'] as List : const [];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final secondary = _secondaryActions(context);
    final history = _historySection(context, events);
    final statusCard = _statusCard(context, scheme, order);
    final timeline = _status != 'cancelled'
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _timeline(),
          )
        : const SizedBox.shrink();
    final itemsCard = _itemsCard(context, scheme, order, provider, items);
    final paymentCard = _paymentDeliveryCard(context, scheme, order);
    final hasPrimary = _primaryActions(context).isNotEmpty;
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
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        children: [
                          statusCard,
                          timeline,
                          const SizedBox(height: 14),
                          itemsCard,
                          if (history != null) ...[
                            const SizedBox(height: 14),
                            history,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: scheme.outlineVariant,
                ),
                Container(
                  width: 380,
                  color: scheme.surfaceContainerLow,
                  child: SafeArea(
                    top: false,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      children: [
                        paymentCard,
                        if (hasPrimary) ...[
                          const SizedBox(height: 14),
                          _actionButtons(context),
                        ],
                        if (secondary.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (var i = 0; i < secondary.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            secondary[i],
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                statusCard,
                timeline,
                const SizedBox(height: 14),
                itemsCard,
                const SizedBox(height: 14),
                paymentCard,
                if (history != null) ...[
                  const SizedBox(height: 14),
                  history,
                ],
                if (secondary.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  for (var i = 0; i < secondary.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    secondary[i],
                  ],
                ],
              ],
            ),
      bottomNavigationBar:
          !wide && hasPrimary ? _bottomActionBar(context, scheme) : null,
    );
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
