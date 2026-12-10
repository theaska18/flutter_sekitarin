import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../config.dart';
import '../../state/auth_store.dart';
import '../../state/business_cart.dart';
import '../../state/order_navigation.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
import 'location_picker_screen.dart';
import 'order_detail_screen.dart';

class CreateOrderScreen extends StatefulWidget {
  const CreateOrderScreen({
    super.key,
    required this.account,
    required this.services,
    this.initialItems = const {},
    this.showOnlySelected = false,
  });

  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> services;

  /// Quantities chosen in the catalog before checkout.
  final Map<int, int> initialItems;

  /// Checkout shows only the items already added to the cart.
  final bool showOnlySelected;

  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  final _notes = TextEditingController();
  final _address = TextEditingController();
  final Map<int, int> _quantity = {};
  final Map<int, Map<String, int>> _selectedOptions = {};
  String _payment = 'cash';
  String _fulfillment = 'pickup';
  LatLng? _pickup;
  LatLng? _dropoff;
  LatLng? _delivery;
  bool _busy = false;

  String get _type =>
      orderTypeForAccount(widget.account['type_code'] as String?);

  List<Map<String, dynamic>> get _available {
    final expected = _type == 'food' ? 'product' : _type;
    final rows = widget.services
        .where((service) => service['kind'] == expected)
        .toList();
    if (widget.showOnlySelected && widget.initialItems.isNotEmpty) {
      return rows
          .where((service) =>
              widget.initialItems.containsKey(service['service_id']))
          .toList();
    }
    return rows;
  }

  @override
  void initState() {
    super.initState();
    _quantity.addAll(widget.initialItems);
    if (_type == 'ride') {
      _loadPickup();
    } else if (_type == 'food') {
      _loadDelivery();
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _loadPickup() async {
    final position = await LocationService.current();
    if (position != null && mounted) {
      setState(() => _pickup = position);
    }
  }

  Future<void> _loadDelivery() async {
    final position = await LocationService.current();
    if (position != null && mounted) {
      setState(() => _delivery = position);
    }
  }

  List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> service) {
    final raw = service['options'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => item['is_active'] != false)
        .toList();
  }

  Map<String, List<Map<String, dynamic>>> _groupedOptions(
    Map<String, dynamic> service,
  ) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final option in _optionsOf(service)) {
      final group = '${option['group_name'] ?? ''}';
      grouped.putIfAbsent(group, () => []).add(option);
    }
    return grouped;
  }

  int _selectedFor(Map<String, dynamic> service, String group) {
    final id = service['service_id'] as int;
    final options = _groupedOptions(service)[group] ?? const [];
    if (options.isEmpty) return 0;
    final current = _selectedOptions[id]?[group];
    if (current != null && options.any((o) => o['option_id'] == current)) {
      return current;
    }
    return options.first['option_id'] as int;
  }

  List<int> _selectedOptionIds(Map<String, dynamic> service) {
    return [
      for (final group in _groupedOptions(service).keys)
        _selectedFor(service, group),
    ].where((id) => id > 0).toList();
  }

  num _unitPrice(Map<String, dynamic> service) {
    final price = (service['price'] as num?)?.toDouble() ?? 0;
    final discount = (service['discount_price'] as num?)?.toDouble();
    final base = discount != null && discount > 0 && discount < price
        ? discount
        : price;
    var total = base;
    for (final option in _optionsOf(service)) {
      if (_selectedOptionIds(service).contains(option['option_id'])) {
        total += (option['price_delta'] as num?)?.toDouble() ?? 0;
      }
    }
    return total;
  }

  num get _total {
    var total = 0.0;
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      total += _unitPrice(service) * qty;
    }
    return total;
  }

  Future<void> _pickDelivery() async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _delivery ?? _pickup),
      ),
    );
    if (point != null && mounted) setState(() => _delivery = point);
  }

  Future<void> _pickDropoff() async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _pickup),
      ),
    );
    if (point != null && mounted) setState(() => _dropoff = point);
  }

  Future<void> _submit() async {
    final items = <Map<String, dynamic>>[];
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      if (qty > 0) {
        final optionIds = _selectedOptionIds(service);
        items.add({
          'service_id': id,
          'quantity': qty,
          if (optionIds.isNotEmpty) 'option_ids': optionIds,
        });
      }
    }
    if (items.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Pilih minimal satu layanan.'));
      return;
    }
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      if (qty <= 0) continue;
      final minOrder = (service['min_order'] as num?)?.toInt() ?? 1;
      if (qty < minOrder) {
        showErrorSnack(
          context,
          UiText.t(context, 'Minimal order {0} untuk {1}.', [
            '$minOrder',
            '${service['name'] ?? ''}',
          ]),
        );
        return;
      }
      if (service['track_stock'] == true) {
        final stock = (service['stock_quantity'] as num?)?.toInt();
        if (stock != null && qty > stock) {
          showErrorSnack(
            context,
            UiText.t(context, 'Stok {0} tidak mencukupi.', ['${service['name'] ?? ''}']),
          );
          return;
        }
      }
    }
    if (_type == 'food' && _fulfillment == 'delivery' && _delivery == null) {
      showErrorSnack(context, UiText.t(context, 'Pilih titik antar.'));
      return;
    }
    if (_type == 'ride' &&
        (items.length != 1 || items.first['quantity'] != 1)) {
      showErrorSnack(context, UiText.t(context, 'Pilih satu layanan ride.'));
      return;
    }
    if (_type == 'ride' && _dropoff == null) {
      showErrorSnack(context, UiText.t(context, 'Pilih titik tujuan.'));
      return;
    }

    setState(() => _busy = true);
    final api = context.read<AuthStore>().api;
    final pickupError =
        UiText.t(context, 'Lokasi pickup tidak tersedia. Aktifkan GPS.');
    try {
      LatLng? pickup = _pickup;
      LatLng? delivery;
      if (_type == 'ride' && pickup == null) {
        pickup = await LocationService.current();
      }
      if (_type == 'food' && _fulfillment == 'delivery') {
        delivery = _delivery ?? await LocationService.current();
      }
      final body = <String, dynamic>{
        'type': _type,
        'provider_account_id': widget.account['account_id'],
        'items': items,
        'payment_method': _payment,
      };
      if (_notes.text.trim().isNotEmpty) body['notes'] = _notes.text.trim();
      if (_type == 'food') {
        if (_fulfillment == 'delivery') {
          if (delivery == null) {
            throw Exception(UiText.t(context, 'Pilih titik antar.'));
          }
          if (_address.text.trim().isNotEmpty) {
            body['delivery_address'] = _address.text.trim();
          }
          body['delivery'] = {
            'lat': delivery.latitude,
            'lng': delivery.longitude,
          };
        }
      }
      if (_type == 'ride') {
        if (pickup == null) {
          throw Exception(pickupError);
        }
        body['pickup'] = {'lat': pickup.latitude, 'lng': pickup.longitude};
        body['dropoff'] = {
          'lat': _dropoff!.latitude,
          'lng': _dropoff!.longitude,
        };
        if (_address.text.trim().isNotEmpty) {
          body['dropoff_address'] = _address.text.trim();
        }
      }
      final data = await api.post('orders', body);
      BusinessCart.clear(widget.account['account_id'] as int);
      chatOrdersRefreshTick.value++;
      final order = data['order'];
      if (!mounted) return;
      if (order is Map) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(
              orderId: order['order_id'] as int,
              initial: Map<String, dynamic>.from(order),
            ),
          ),
        );
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final currency = '${account['currency_code'] ?? 'IDR'}';
    final title =
        UiText.t(context, 'Pesan • {0}', ['${account['display_name']}']);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _available.isEmpty
          ? Center(
              child: Text(
                  UiText.t(context, 'Belum ada layanan yang bisa dipesan.')),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(orderTypeLabel(_type),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Card(
                  child: Column(
                    children: [
                      for (final service in _available)
                        _ServiceRow(
                          service: service,
                          currency: currency,
                          quantity: _quantity[service['service_id']] ?? 0,
                          maxQuantity: service['track_stock'] == true
                              ? (service['stock_quantity'] as num?)?.toInt()
                              : null,
                          unitPrice: _unitPrice(service),
                          optionGroups: _groupedOptions(service),
                          selectedOptions: {
                            for (final group
                                in _groupedOptions(service).keys)
                              group: _selectedFor(service, group),
                          },
                          onOptionChanged: (group, value) => setState(() {
                            final id = service['service_id'] as int;
                            (_selectedOptions[id] ??= {})[group] = value;
                          }),
                          onChanged: (value) => setState(
                            () =>
                                _quantity[service['service_id'] as int] = value,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_type == 'food') ...[
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'pickup',
                        icon: const Icon(Icons.storefront_outlined),
                        label: Text(UiText.t(context, 'Ambil di tempat')),
                      ),
                      ButtonSegment(
                        value: 'delivery',
                        icon: const Icon(Icons.delivery_dining_outlined),
                        label: Text(UiText.t(context, 'Diantar')),
                      ),
                    ],
                    selected: {_fulfillment},
                    onSelectionChanged: (selection) => setState(() {
                      _fulfillment = selection.first;
                      if (_fulfillment == 'delivery') {
                        _payment = 'transfer';
                      }
                    }),
                  ),
                  const SizedBox(height: 10),
                  if (_fulfillment == 'delivery') ...[
                    Card(
                      child: ListTile(
                        onTap: _pickDelivery,
                        leading: const Icon(Icons.place_outlined),
                        title: Text(UiText.t(context, 'Titik antar')),
                        subtitle: Text(_delivery == null
                            ? UiText.t(context, 'Ketuk untuk memilih di peta')
                            : '${_delivery!.latitude.toStringAsFixed(5)}, ${_delivery!.longitude.toStringAsFixed(5)}'),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _address,
                      decoration: InputDecoration(
                        labelText: UiText.t(context, 'Alamat pengantaran'),
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                if (_type == 'ride') ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.my_location),
                      title: Text(UiText.t(context, 'Titik jemput')),
                      subtitle: Text(_pickup == null
                          ? UiText.t(context, 'Menggunakan GPS saat ini')
                          : '${_pickup!.latitude.toStringAsFixed(5)}, ${_pickup!.longitude.toStringAsFixed(5)}'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: ListTile(
                      onTap: _pickDropoff,
                      leading: const Icon(Icons.place),
                      title: Text(UiText.t(context, 'Titik tujuan')),
                      subtitle: Text(_dropoff == null
                          ? UiText.t(context, 'Ketuk untuk memilih di peta')
                          : '${_dropoff!.latitude.toStringAsFixed(5)}, ${_dropoff!.longitude.toStringAsFixed(5)}'),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _address,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Alamat tujuan (opsional)'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _notes,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Catatan untuk penyedia'),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _payment,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Pembayaran'),
                    prefixIcon: const Icon(Icons.payments_outlined),
                  ),
                  items: [
                    if (_type != 'food' || _fulfillment != 'delivery')
                      DropdownMenuItem(
                          value: 'cash',
                          child: Text(UiText.t(context, 'Tunai'))),
                    DropdownMenuItem(
                        value: 'transfer',
                        child: Text(UiText.t(context, 'Transfer'))),
                  ],
                  onChanged: (value) => setState(() => _payment = value!),
                ),
                if (_type == 'food' && _fulfillment == 'delivery')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      UiText.t(context,
                          'Order antar wajib transfer dulu; warung mengonfirmasi pembayaran sebelum memproses.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(UiText.t(context, 'Total'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(formatMoney(currency, _total),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(UiText.t(context, 'Buat order')),
                ),
                const SizedBox(height: 8),
                Text(
                  UiText.t(context,
                      'Pembayaran tunai/transfer dikonfirmasi manual oleh penyedia.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.service,
    required this.currency,
    required this.quantity,
    required this.unitPrice,
    required this.onChanged,
    this.optionGroups = const {},
    this.selectedOptions = const {},
    this.onOptionChanged,
    this.maxQuantity,
  });

  final Map<String, dynamic> service;
  final String currency;
  final int quantity;
  final num unitPrice;
  final ValueChanged<int> onChanged;
  final Map<String, List<Map<String, dynamic>>> optionGroups;
  final Map<String, int> selectedOptions;
  final void Function(String group, int value)? onOptionChanged;
  final int? maxQuantity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final price = (service['price'] as num?) ?? 0;
    final discount = service['discount_price'] as num?;
    final hasDiscount = discount != null && discount > 0 && discount < price;
    final stock = maxQuantity;
    final soldOut = service['is_active'] == false || (stock != null && stock <= 0);
    final canAdd = !soldOut && (stock == null || quantity < stock);
    final minOrder = (service['min_order'] as num?)?.toInt() ?? 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          if (service['image_media_id'] is int) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AppNetworkImage(
                url: AppConfig.absoluteUrl(
                  '/api/v1/media/${service['image_media_id']}',
                ),
                headers: {
                  'Authorization':
                      'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
                },
                width: 42,
                height: 42,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 120,
              ),
            ),
            const SizedBox(width: 10),
          ] else ...[
            Icon(
              '${service['kind']}' == 'product'
                  ? Icons.inventory_2_outlined
                  : Icons.handyman_outlined,
              size: 22,
              color: scheme.primary,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${service['name'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Row(
                  children: [
                    if (hasDiscount) ...[
                      Text(
                        formatMoney(currency, price),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      formatMoney(currency, unitPrice),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            hasDiscount ? FontWeight.w800 : FontWeight.w500,
                        color: hasDiscount ? scheme.primary : null,
                      ),
                    ),
                    if (stock != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '· ${UiText.t(context, 'stok')} $stock',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: soldOut ? scheme.error : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                if (minOrder > 1)
                  Text(
                    UiText.t(context, 'Minimal {0}', ['$minOrder']),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                for (final entry in optionGroups.entries)
                  if (entry.value.isNotEmpty)
                    Row(
                      children: [
                        if (entry.key.isNotEmpty) ...[
                          Text(
                            '${entry.key}: ',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 2),
                        ],
                        DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: selectedOptions[entry.key] ??
                                entry.value.first['option_id'] as int,
                            isDense: true,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                            items: [
                              for (final option in entry.value)
                                DropdownMenuItem<int>(
                                  value: option['option_id'] as int,
                                  child: Text(
                                    ((option['price_delta'] as num?) ?? 0) > 0
                                        ? '${option['name']} +${formatMoney(currency, (option['price_delta'] as num?) ?? 0)}'
                                        : '${option['name']}',
                                  ),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                onOptionChanged?.call(entry.key, value);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
              ],
            ),
          ),
          IconButton(
            onPressed: quantity <= 0 ? null : () => onChanged(quantity - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$quantity'),
          IconButton(
            onPressed: canAdd ? () => onChanged(quantity + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
