import 'dart:math' as math;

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
import '../widgets/app_dialog.dart';
import '../theme.dart';

class CreateOrderScreen extends StatefulWidget {
  const CreateOrderScreen({
    super.key,
    required this.account,
    required this.services,
    this.initialItems = const {},
    this.showOnlySelected = false,
    this.liveId,
    this.flashSales = const {},
  });

  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> services;

  /// Quantities chosen in the catalog before checkout.
  final Map<int, int> initialItems;

  /// Checkout shows only the items already added to the cart.
  final bool showOnlySelected;

  /// Optional live shopping session that referred this order.
  final int? liveId;

  /// Active flash sale prices keyed by service id (from the live session).
  final Map<int, Map<String, dynamic>> flashSales;

  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  final _notes = TextEditingController();
  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  final _addressKey = GlobalKey();
  final _pickupInfo = TextEditingController();
  final Map<int, int> _quantity = {};
  final Map<int, Map<String, int>> _selectedOptions = {};
  final Set<int> _removed = {};
  final List<Map<String, dynamic>> _addressHistory = [];
  int? _selectedAddressId;
  String _payment = 'cash';
  String _fulfillment = 'pickup';
  bool _deliveryGps = true;
  bool _locating = false;
  LatLng? _pickup;
  LatLng? _dropoff;
  LatLng? _delivery;
  DateTime? _scheduledAt;
  Map<String, dynamic>? _deliveryQuote;
  bool _deliveryQuoteLoading = false;
  int _deliveryQuoteSeq = 0;
  bool _notesExpanded = false;
  bool _busy = false;
  List<Map<String, dynamic>> _vouchers = [];
  String? _voucherCode;
  final _promoController = TextEditingController();
  String? _promoAppliedCode;
  num _promoDiscount = 0;
  bool _promoBusy = false;
  bool _loyaltyEnabled = false;
  int _loyaltyBalance = 0;
  String _loyaltyTier = '';
  String _loyaltyNextTier = '';
  int _loyaltyPointsToNext = 0;
  bool _usePoints = false;

  String get _type =>
      orderTypeForAccount(widget.account['type_code'] as String?);

  bool get _pickupAllowed => widget.account['fulfill_pickup'] != false;
  bool get _deliveryAllowed => widget.account['fulfill_delivery'] != false;
  bool get _internalAllowed => widget.account['fulfill_internal'] == true;
  bool get _isDelivery => _fulfillment == 'delivery' || _fulfillment == 'internal';

  String _fulfillmentLabel(BuildContext context) {
    switch (_fulfillment) {
      case 'delivery':
        return UiText.t(context, 'Diantar');
      case 'internal':
        return UiText.t(context, 'Kirim internal');
      default:
        return UiText.t(context, 'Ambil di tempat');
    }
  }

  List<Map<String, dynamic>> get _available {
    final expected = _type == 'food' ? 'product' : _type;
    final rows = widget.services
        .where((service) =>
            service['kind'] == expected &&
            !_removed.contains(service['service_id']))
        .toList();
    if (widget.showOnlySelected && widget.initialItems.isNotEmpty) {
      return rows
          .where((service) =>
              widget.initialItems.containsKey(service['service_id']))
          .toList();
    }
    return rows;
  }

  LatLng? get _shopPoint {
    final location = widget.account['location'];
    if (location is Map && location['lat'] is num && location['lng'] is num) {
      return LatLng(
        (location['lat'] as num).toDouble(),
        (location['lng'] as num).toDouble(),
      );
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _quantity.addAll(widget.initialItems);
    _addressFocus.addListener(_onAddressFocus);
    if (_type == 'ride') {
      _loadPickup();
    } else if (_type == 'food') {
      if (!_pickupAllowed) {
        _fulfillment = _deliveryAllowed
            ? 'delivery'
            : (_internalAllowed ? 'internal' : 'pickup');
      }
      if (_isDelivery) _payment = 'transfer';
      _loadDelivery();
      _loadAddressHistory();
    }
    if (widget.liveId != null) _loadVouchers();
    _loadLoyalty();
  }

  Future<void> _loadLoyalty() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/loyalty',
        query: {'account_id': '${widget.account['account_id']}'},
      );
      if (!mounted) return;
      setState(() {
        _loyaltyEnabled = data is Map && data['enabled'] == true;
        _loyaltyBalance = data is Map ? (data['balance'] as num?)?.toInt() ?? 0 : 0;
        _loyaltyTier = data is Map ? '${data['tier'] ?? ''}' : '';
        _loyaltyNextTier = data is Map ? '${data['next_tier'] ?? ''}' : '';
        _loyaltyPointsToNext =
            data is Map ? (data['points_to_next'] as num?)?.toInt() ?? 0 : 0;
      });
    } catch (_) {
      // Loyalty is optional.
    }
  }


  Future<void> _loadVouchers() async {
    final liveId = widget.liveId;
    if (liveId == null) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'live/$liveId/vouchers',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((item) =>
                  item['claimed'] == true &&
                  item['active'] == true &&
                  item['used'] != true)
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _vouchers = rows;
        if (_voucherCode != null &&
            !_vouchers.any((item) => item['code'] == _voucherCode)) {
          _voucherCode = null;
        }
      });
    } catch (_) {
      // Checkout still works without vouchers.
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    _promoController.dispose();
    _addressFocus.removeListener(_onAddressFocus);
    _addressFocus.dispose();
    _address.dispose();
    _pickupInfo.dispose();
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
      setState(() {
        _delivery = position;
        _deliveryGps = true;
      });
      await _refreshDeliveryQuote();
    }
  }

  Future<void> _useGpsDelivery() async {
    if (_locating) return;
    setState(() => _locating = true);
    LatLng? point;
    try {
      final sample = await LocationService.sample();
      point = sample?.point ?? await LocationService.current();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (point != null) {
        _delivery = point;
        _deliveryGps = true;
      }
    });
    if (point == null) {
      if (mounted) {
        showErrorSnack(
          context,
          UiText.t(context, 'Lokasi GPS tidak tersedia.'),
        );
      }
      return;
    }
    await _refreshDeliveryQuote();
    await _reverseFillAddress(point);
  }

  Future<void> _reverseFillAddress(LatLng point) async {
    if (_address.text.trim().isNotEmpty) return;
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/reverse',
        query: {
          'lat': '${point.latitude}',
          'lng': '${point.longitude}',
        },
      );
      final first = data is Map && data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : null;
      final address = '${first?['address'] ?? ''}'.trim();
      if (!mounted || address.isEmpty) return;
      if (_address.text.trim().isEmpty) {
        setState(() => _address.text = address);
      }
    } catch (_) {}
  }

  Future<void> _saveAddressHistory(AuthStore auth) async {
    if (_type != 'food' || !_isDelivery) return;
    final point = _delivery;
    final address = _address.text.trim();
    if (point == null || address.isEmpty) return;
    try {
      final data = await auth.api.post('me/delivery-addresses', {
        'address': address,
        'lat': point.latitude,
        'lng': point.longitude,
      });
      final saved = data['address'];
      if (saved is Map && mounted) {
        final map = Map<String, dynamic>.from(saved);
        setState(() {
          _addressHistory
              .removeWhere((item) => item['address_id'] == map['address_id']);
          _addressHistory.insert(0, map);
        });
      }
    } catch (_) {
      // History is best-effort; ordering still succeeds.
    }
  }

  Future<void> _refreshDeliveryQuote() async {
    final point = _delivery;
    if (_type != 'food' || !_isDelivery || point == null) {
      if (mounted) {
        setState(() {
          _deliveryQuote = null;
          _deliveryQuoteLoading = false;
        });
      }
      return;
    }
    final seq = ++_deliveryQuoteSeq;
    setState(() {
      _deliveryQuoteLoading = true;
      _deliveryQuote = null;
    });
    try {
      final data = await context.read<AuthStore>().api.post(
        'orders/delivery-estimate',
        {
          'provider_account_id': widget.account['account_id'],
          'delivery_mode':
              _fulfillment == 'internal' ? 'internal' : 'external',
          'delivery': {
            'lat': point.latitude,
            'lng': point.longitude,
          },
        },
      );
      if (!mounted || seq != _deliveryQuoteSeq) return;
      final current = _delivery;
      if (current == null ||
          current.latitude != point.latitude ||
          current.longitude != point.longitude) {
        return;
      }
      final quote = data['quote'] is Map
          ? Map<String, dynamic>.from(data['quote'] as Map)
          : null;
      setState(() {
        _deliveryQuote = quote;
        _deliveryQuoteLoading = false;
      });
    } catch (_) {
      if (!mounted || seq != _deliveryQuoteSeq) return;
      setState(() {
        _deliveryQuote = null;
        _deliveryQuoteLoading = false;
      });
    }
  }

  Future<void> _loadAddressHistory() async {
    try {
      final data =
          await context.read<AuthStore>().api.get('me/delivery-addresses');
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _addressHistory
          ..clear()
          ..addAll(rows);
      });
    } catch (_) {
      // Saved addresses are an optional convenience.
    }
  }

  void _onAddressFocus() {
    if (!_addressFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 160), () {
        final ctx = _addressKey.currentContext;
        if (ctx != null && mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: 0.2,
          );
        }
      });
    });
  }

  void _applySavedAddress(Map<String, dynamic> item) {
    final lat = item['lat'];
    final lng = item['lng'];
    if (lat is! num || lng is! num) return;
    setState(() {
      _delivery = LatLng(lat.toDouble(), lng.toDouble());
      _deliveryGps = false;
      _selectedAddressId =
          item['address_id'] is int ? item['address_id'] as int : null;
      final address = '${item['address'] ?? ''}'.trim();
      final label = '${item['label'] ?? ''}'.trim();
      _address.text = address.isNotEmpty ? address : label;
    });
    _refreshDeliveryQuote();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1300),
          content: Text(UiText.t(context, 'Alamat tersimpan dipakai.')),
        ),
      );
    }
  }

  Future<void> _deleteSavedAddress(int id) async {
    try {
      await context.read<AuthStore>().api.delete('me/delivery-addresses/$id');
      if (!mounted) return;
      setState(() {
        _addressHistory.removeWhere((item) => item['address_id'] == id);
        if (_selectedAddressId == id) _selectedAddressId = null;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openAddressManager() async {
    if (_addressHistory.isEmpty) return;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final scheme = Theme.of(ctx).colorScheme;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          UiText.t(ctx, 'Alamat tersimpan'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: UiText.t(ctx, 'Tutup'),
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _addressHistory.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final item = _addressHistory[index];
                      final id = item['address_id'];
                      final selected = id != null && _selectedAddressId == id;
                      return ListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.only(left: 16, right: 6),
                        leading: Icon(
                          selected
                              ? Icons.check_circle
                              : Icons.bookmark_outline,
                          color: selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                        title: Text(
                          '${item['address'] ?? item['label'] ?? ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        onTap: () => Navigator.of(ctx).pop(item),
                        trailing: SizedBox(
                          width: 44,
                          height: 44,
                          child: IconButton(
                            tooltip: UiText.t(ctx, 'Hapus'),
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: id is int
                                ? () async {
                                    final confirmed = await showDialog<bool>(
                                      context: ctx,
                                      builder: (dctx) => AppAlertDialog(
                                        title: Text(UiText.t(
                                          dctx,
                                          'Hapus alamat tersimpan ini?',
                                        )),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(dctx).pop(false),
                                            child: Text(UiText.t(dctx, 'Batal')),
                                          ),
                                          AppDangerButton(
                                            onPressed: () =>
                                                Navigator.of(dctx).pop(true),
                                            child: Text(UiText.t(dctx, 'Hapus')),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed != true) return;
                                    await _deleteSavedAddress(id);
                                    if (mounted) setSheetState(() {});
                                  }
                                : null,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) _applySavedAddress(picked);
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

  num _basePrice(Map<String, dynamic> service) {
    final price = (service['price'] as num?)?.toDouble() ?? 0;
    var effective = price;
    final discount = (service['discount_price'] as num?)?.toDouble();
    if (discount != null && discount > 0 && discount < price) {
      effective = discount;
    }
    final serviceId = service['service_id'];
    if (serviceId is int) {
      final flash = widget.flashSales[serviceId];
      final flashPrice = (flash?['discount_price'] as num?)?.toDouble();
      if (flash != null &&
          flash['active'] == true &&
          flashPrice != null &&
          flashPrice > 0 &&
          flashPrice < effective) {
        effective = flashPrice;
      }
    }
    return effective;
  }

  num _unitPrice(Map<String, dynamic> service) {
    var total = _basePrice(service);
    for (final option in _optionsOf(service)) {
      if (_selectedOptionIds(service).contains(option['option_id'])) {
        total += (option['price_delta'] as num?)?.toDouble() ?? 0;
      }
    }
    return total;
  }

  num get _itemsTotal {
    var total = 0.0;
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      total += _unitPrice(service) * qty;
    }
    return total;
  }

  num get _discountTotal {
    var total = 0.0;
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      if (qty <= 0) continue;
      final price = (service['price'] as num?)?.toDouble() ?? 0;
      final base = _basePrice(service).toDouble();
      if (price > base) total += (price - base) * qty;
    }
    return total;
  }

  num get _subtotalBeforeDiscount => _itemsTotal + _discountTotal;

  Map<String, dynamic>? get _selectedVoucher {
    final code = _voucherCode;
    if (code == null) return null;
    for (final voucher in _vouchers) {
      if ('${voucher['code'] ?? ''}' == code) return voucher;
    }
    return null;
  }

  num get _voucherDiscount {
    final code = _voucherCode;
    if (code != null && code == _promoAppliedCode) {
      return (_promoDiscount.clamp(0, _itemsTotal) * 100).round() / 100;
    }
    final voucher = _selectedVoucher;
    if (voucher == null) return 0;
    final minSpend = (voucher['min_spend'] as num?)?.toDouble() ?? 0;
    if (_itemsTotal < minSpend) return 0;
    final value = (voucher['discount_value'] as num?)?.toDouble() ?? 0;
    num discount = 0;
    if ('${voucher['discount_type']}' == 'percent') {
      discount = _itemsTotal * value / 100;
      final cap = (voucher['max_discount'] as num?)?.toDouble();
      if (cap != null && cap > 0 && discount > cap) discount = cap;
    } else {
      discount = value;
    }
    final capped = discount.clamp(0, _itemsTotal);
    return (capped * 100).round() / 100;
  }

  int get _totalQty {
    var total = 0;
    for (final service in _available) {
      total += _quantity[service['service_id'] as int] ?? 0;
    }
    return total;
  }

  double? _roadDistanceMeters() {
    final shop = _shopPoint;
    final delivery = _delivery;
    if (shop == null || delivery == null) return null;
    final meters = _haversineMeters(shop, delivery);
    if (meters <= 0) return null;
    // Straight-line distance is shorter than the driven route used by the
    // server; 1.3 is a conservative road factor for the estimate.
    return meters * 1.3;
  }

  double _haversineMeters(LatLng a, LatLng b) {
    const earthRadius = 6371000.0;
    final lat1 = a.latitude * math.pi / 180;
    final lat2 = b.latitude * math.pi / 180;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * earthRadius * math.asin(math.sqrt(h));
  }

  num get _internalBaseFee =>
      (widget.account['internal_delivery_base'] as num?) ?? 0;
  num get _internalPerKm =>
      (widget.account['internal_delivery_per_km'] as num?) ?? 0;

  num get _deliveryFeeEstimate {
    if (_type != 'food' || !_isDelivery) return 0;
    final quote = _deliveryQuote;
    if (quote != null && quote['delivery_fee'] is num) {
      return quote['delivery_fee'] as num;
    }
    final meters = _roadDistanceMeters();
    if (_fulfillment == 'internal') {
      if (meters == null) return _internalBaseFee;
      final fee = _internalBaseFee + _internalPerKm * (meters / 1000);
      return ((fee * 100).round() / 100).clamp(0, 100000000);
    }
    if (meters == null) return 0;
    final km = meters / 1000;
    final fee = 5000 + (km * 2500 / 500).ceil() * 500;
    return fee.clamp(0, 50000);
  }

  int? get _deliveryDistanceMeters {
    final quote = _deliveryQuote;
    if (quote != null && quote['distance_m'] is num) {
      return (quote['distance_m'] as num).round();
    }
    return _roadDistanceMeters()?.round();
  }

  int? get _deliveryEtaMinutes {
    if (_type != 'food' || !_isDelivery) return null;
    final quote = _deliveryQuote;
    if (quote != null && quote['eta_min'] is num) {
      final eta = (quote['eta_min'] as num).round();
      if (eta > 0) return eta;
    }
    final meters = _roadDistanceMeters();
    if (meters == null) return null;
    final seconds = realisticRouteSeconds(meters, meters / 8.3);
    return (seconds / 60).ceil().clamp(1, 600);
  }

  String? get _deliveryZoneName {
    final quote = _deliveryQuote;
    if (quote == null || '${quote['source']}' != 'zone') return null;
    final name = '${quote['zone_name'] ?? ''}'.trim();
    return name.isNotEmpty ? name : null;
  }

  num get _pointsDiscount {
    if (!_usePoints || !_loyaltyEnabled || _loyaltyBalance <= 0) return 0;
    final available = _itemsTotal - _voucherDiscount;
    if (available <= 0) return 0;
    final value = _loyaltyBalance < available ? _loyaltyBalance : available;
    return (value * 100).round() / 100;
  }

  num get _grandTotal {
    final delivery = _type == 'food' && _isDelivery
        ? _deliveryFeeEstimate
        : 0;
    final total = _itemsTotal - _voucherDiscount - _pointsDiscount + delivery;
    return total < 0 ? 0 : total;
  }

  String? _validationError(BuildContext context) {
    if (_totalQty == 0) {
      return UiText.t(context, 'Pilih minimal satu layanan.');
    }
    for (final service in _available) {
      final id = service['service_id'] as int;
      final qty = _quantity[id] ?? 0;
      if (qty <= 0) continue;
      final minOrder = (service['min_order'] as num?)?.toInt() ?? 1;
      if (qty < minOrder) {
        return UiText.t(context, 'Minimal order {0} untuk {1}.', [
          '$minOrder',
          '${service['name'] ?? ''}',
        ]);
      }
      if (service['track_stock'] == true) {
        final stock = (service['stock_quantity'] as num?)?.toInt();
        if (stock != null && qty > stock) {
          return UiText.t(
            context,
            'Stok {0} tidak mencukupi.',
            ['${service['name'] ?? ''}'],
          );
        }
      }
    }
    if (_type == 'food' && _isDelivery) {
      if (_delivery == null) {
        return UiText.t(context, 'Pilih titik antar.');
      }
      if (_fulfillment == 'delivery' && _payment != 'transfer') {
        return UiText.t(
          context,
          'Order antar wajib transfer dulu; warung mengonfirmasi pembayaran sebelum memproses.',
        );
      }
    }
    if (_type == 'ride') {
      if (_totalQty != 1) {
        return UiText.t(context, 'Pilih satu layanan ride.');
      }
      if (_dropoff == null) {
        return UiText.t(context, 'Pilih titik tujuan.');
      }
    }
    if (_scheduledAt != null && _scheduledAt!.isBefore(DateTime.now())) {
      return UiText.t(context, 'Jadwal tidak boleh di masa lalu.');
    }
    final voucher = _selectedVoucher;
    final isPromo = _voucherCode != null && _voucherCode == _promoAppliedCode;
    if (_voucherCode != null && voucher == null && !isPromo) {
      return UiText.t(context, 'Kode voucher tidak valid.');
    }
    if (voucher != null && !isPromo) {
      final minSpend = (voucher['min_spend'] as num?)?.toDouble() ?? 0;
      if (_itemsTotal < minSpend) {
        return UiText.t(context, 'Minimal belanja voucher belum terpenuhi.');
      }
    }
    return null;
  }

  Future<void> _pickDelivery() async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _delivery ?? _pickup),
      ),
    );
    if (point != null && mounted) {
      setState(() {
        _delivery = point;
        _deliveryGps = false;
      });
      await _refreshDeliveryQuote();
      await _reverseFillAddress(point);
    }
  }

  Future<void> _pickDropoff() async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _pickup),
      ),
    );
    if (point != null && mounted) setState(() => _dropoff = point);
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final base = _scheduledAt ?? now.add(const Duration(minutes: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (time == null || !mounted) return;
    final chosen = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (chosen.isBefore(DateTime.now())) {
      showErrorSnack(
        context,
        UiText.t(context, 'Jadwal tidak boleh di masa lalu.'),
      );
      return;
    }
    setState(() => _scheduledAt = chosen);
  }

  String _scheduleLabel(BuildContext context) {
    final value = _scheduledAt;
    if (value == null) return UiText.t(context, 'Pilih jadwal');
    final l10n = MaterialLocalizations.of(context);
    final date = l10n.formatMediumDate(value);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return UiText.t(context, 'Dijadwalkan {0}', ['$date · $time']);
  }

  Future<bool> _confirmOrder(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        final currency = '${widget.account['currency_code'] ?? 'IDR'}';
        final fulfillment = _type == 'food'
            ? (_fulfillment == 'internal'
                ? UiText.t(dialogContext, 'Kirim internal')
                : _fulfillment == 'delivery'
                    ? UiText.t(dialogContext, 'Diantar')
                    : UiText.t(dialogContext, 'Ambil di tempat'))
            : null;
        final payment = _payment == 'cash'
            ? UiText.t(dialogContext, 'Bayar di tempat')
            : UiText.t(dialogContext, 'Transfer bank');
        return AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Konfirmasi pesanan')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow(
                dialogContext,
                Icons.shopping_bag_outlined,
                UiText.t(dialogContext, '{0} item', ['$_totalQty']),
              ),
              if (fulfillment != null)
                _detailRow(
                  dialogContext,
                  _fulfillment == 'internal'
                      ? Icons.local_shipping_outlined
                      : _fulfillment == 'delivery'
                          ? Icons.delivery_dining_outlined
                      : Icons.storefront_outlined,
                  fulfillment,
                ),
              if (_scheduledAt != null)
                _detailRow(
                  dialogContext,
                  Icons.event_outlined,
                  _scheduleLabel(dialogContext),
                ),
              _detailRow(
                dialogContext,
                Icons.payments_outlined,
                payment,
              ),
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(dialogContext, 'Total'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    formatMoney(currency, _grandTotal),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          actions: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(UiText.t(dialogContext, 'Batal')),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(UiText.t(dialogContext, 'Ya, buat order')),
                ),
              ],
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Widget _detailRow(BuildContext context, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final validation = _validationError(context);
    if (validation != null) {
      showErrorSnack(context, validation);
      return;
    }
    if (!await _confirmOrder(context)) return;
    if (!mounted) return;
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
      if (_type == 'food' && _isDelivery) {
        delivery = _delivery ?? await LocationService.current();
      }
      final noteParts = <String>[];
      if (_type == 'food' &&
          _fulfillment == 'pickup' &&
          _pickupInfo.text.trim().isNotEmpty) {
        noteParts.add(UiText.t(context, 'Ambil di tempat: {0}', [
          _pickupInfo.text.trim(),
        ]));
      }
      if (_notes.text.trim().isNotEmpty) noteParts.add(_notes.text.trim());
      final body = <String, dynamic>{
        'type': _type,
        'provider_account_id': widget.account['account_id'],
        'items': items,
        'payment_method': _payment,
      };
      if (widget.liveId != null) {
        body['live_id'] = widget.liveId;
      }
      if (_voucherCode != null) {
        body['voucher_code'] = _voucherCode;
      }
      if (_pointsDiscount > 0) {
        body['redeem_points'] = _pointsDiscount.floor();
      }
      if (_scheduledAt != null) {
        body['scheduled_at'] = _scheduledAt!.toUtc().toIso8601String();
      }
      if (noteParts.isNotEmpty) body['notes'] = noteParts.join('\n');
      if (_type == 'food') {
        if (_isDelivery) {
          if (delivery == null) {
            throw Exception(UiText.t(context, 'Pilih titik antar.'));
          }
          if (_address.text.trim().isNotEmpty) {
            body['delivery_address'] = _address.text.trim();
          }
          body['delivery_mode'] =
              _fulfillment == 'internal' ? 'internal' : 'external';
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
      await _saveAddressHistory(context.read<AuthStore>());
      BusinessCart.clear(widget.account['account_id'] as int);
      chatOrdersRefreshTick.value++;
      final order = data['order'];
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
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
      messenger.showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Order berhasil dibuat.'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickScheduleWithChoice() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flash_on_outlined),
              title: Text(UiText.t(sheetContext, 'Sekarang')),
              trailing: _scheduledAt == null
                  ? Icon(Icons.check,
                      color: Theme.of(sheetContext).colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop('now'),
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(UiText.t(sheetContext, 'Pilih jadwal')),
              trailing: _scheduledAt != null
                  ? Icon(Icons.check,
                      color: Theme.of(sheetContext).colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop('pick'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'now') {
      setState(() => _scheduledAt = null);
    } else if (choice == 'pick') {
      await _pickSchedule();
    }
  }

  void _applyNoteChip(String chip) {
    final current = _notes.text.trim();
    final parts = current.isEmpty
        ? <String>[]
        : current
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
    if (parts.contains(chip)) {
      parts.remove(chip);
    } else {
      parts.add(chip);
    }
    _notes.text = parts.join(', ');
    setState(() {});
  }

  Widget _sectionTitle(BuildContext context, String text, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _itemsSection(BuildContext context, ColorScheme scheme) {
    final currency = '${widget.account['currency_code'] ?? 'IDR'}';
    final typeLabel = orderTypeLabel(_type);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          UiText.t(context, 'Item pesanan'),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              typeLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              for (var i = 0; i < _available.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
                _ServiceRow(
                  service: _available[i],
                  currency: currency,
                  quantity: _quantity[_available[i]['service_id']] ?? 0,
                  maxQuantity: _available[i]['track_stock'] == true
                      ? (_available[i]['stock_quantity'] as num?)?.toInt()
                      : null,
                  unitPrice: _unitPrice(_available[i]),
                  optionGroups: _groupedOptions(_available[i]),
                  selectedOptions: {
                    for (final group in _groupedOptions(_available[i]).keys)
                      group: _selectedFor(_available[i], group),
                  },
                  onOptionChanged: (group, value) => setState(() {
                    final id = _available[i]['service_id'] as int;
                    (_selectedOptions[id] ??= {})[group] = value;
                  }),
                  onChanged: (value) => setState(
                    () => _quantity[_available[i]['service_id'] as int] = value,
                  ),
                  onRemove: widget.showOnlySelected
                      ? () => setState(() {
                            _removed.add(_available[i]['service_id'] as int);
                            _quantity
                                .remove(_available[i]['service_id'] as int);
                          })
                      : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _fulfillmentTile(
    BuildContext context,
    ColorScheme scheme,
    Map<String, dynamic> option,
  ) {
    final selected = _fulfillment == option['value'];
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        final value = option['value'] as String;
        setState(() {
          _fulfillment = value;
          _payment = value == 'delivery' ? 'transfer' : 'cash';
        });
        if (_isDelivery) {
          _refreshDeliveryQuote();
        } else {
          setState(() {
            _deliveryQuote = null;
            _deliveryQuoteLoading = false;
          });
        }
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer.withValues(alpha: 0.45)
              : scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              option['icon'] as IconData,
              size: 20,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 4),
            Text(
              option['title'] as String,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addressChip(
    BuildContext context,
    ColorScheme scheme,
    Map<String, dynamic> item,
  ) {
    final id = item['address_id'];
    final selected = id != null && _selectedAddressId == id;
    final text = '${item['address'] ?? item['label'] ?? ''}'.trim();
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => _applySavedAddress(item),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, maxWidth: 250),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? Icons.check_circle : Icons.bookmark_outline,
                  size: 16,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _deliveryLocationCard(BuildContext context, ColorScheme scheme) {
    final distance = _deliveryDistanceMeters;
    final eta = _deliveryEtaMinutes;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.location_on_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    UiText.t(context, 'Titik antar'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_delivery != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _deliveryGps ? 'GPS' : UiText.t(context, 'Manual'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _locating ? null : _useGpsDelivery,
                    icon: _locating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location, size: 17),
                    label: Text(
                      UiText.t(context, 'Lokasi GPS'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _pickDelivery,
                    icon: const Icon(Icons.place_outlined, size: 17),
                    label: Text(
                      UiText.t(context, 'Pilih di peta'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _delivery == null
                  ? UiText.t(
                      context, 'Ketuk Lokasi GPS atau Pilih di peta.')
                  : [
                      '${_delivery!.latitude.toStringAsFixed(5)}, ${_delivery!.longitude.toStringAsFixed(5)}',
                      if (distance != null) formatDistance(distance),
                      if (eta != null)
                        UiText.t(context, '±{0} mnt berkendara', ['$eta']),
                    ].join(' · '),
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (_addressHistory.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Alamat tersimpan'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 44,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      onPressed: _openAddressManager,
                      child: Text(
                        UiText.t(context, 'Kelola'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _addressHistory.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) =>
                      _addressChip(context, scheme, _addressHistory[index]),
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              key: _addressKey,
              controller: _address,
              focusNode: _addressFocus,
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 180),
              decoration: InputDecoration(
                labelText: UiText.t(context, 'Alamat lengkap pengantaran'),
                hintText: UiText.t(
                    context, 'Contoh: Jl. Mawar No. 12, dekat masjid'),
                prefixIcon: const Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _fulfillment == 'internal'
                  ? UiText.t(
                      context,
                      'Kirim internal dikirim sendiri oleh usaha. Bisa bayar di tempat atau transfer.',
                    )
                  : UiText.t(
                      context,
                      'Order antar wajib transfer dulu; diantar akan dikirim ke penawaran kurir makanan di sekitar.',
                    ),
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fulfillmentSection(BuildContext context, ColorScheme scheme) {
    if (_type != 'food' && _type != 'ride') return const SizedBox.shrink();
    final children = <Widget>[];
    if (_type == 'food') {
      children.add(const SizedBox(height: 14));
      children.add(_sectionTitle(
        context,
        UiText.t(context, 'Cara pengiriman'),
      ));
      final options = <Map<String, dynamic>>[
        if (_pickupAllowed)
          {
            'value': 'pickup',
            'icon': Icons.storefront_outlined,
            'title': UiText.t(context, 'Ambil di tempat'),
            'subtitle': UiText.t(
              context,
              'Ambil sendiri di lokasi usaha tanpa biaya antar.',
            ),
          },
        if (_deliveryAllowed)
          {
            'value': 'delivery',
            'icon': Icons.delivery_dining_outlined,
            'title': UiText.t(context, 'Diantar'),
            'subtitle': UiText.t(
              context,
              'Dikirim ke penawaran kurir makanan di sekitar. Wajib transfer.',
            ),
          },
        if (_internalAllowed)
          {
            'value': 'internal',
            'icon': Icons.local_shipping_outlined,
            'title': UiText.t(context, 'Kirim internal'),
            'subtitle': UiText.t(
              context,
              'Dikirim sendiri oleh usaha (tanpa kurir). Bisa bayar di tempat atau transfer.',
            ),
          },
      ];
      if (options.isNotEmpty) {
        final selectedOption = options.firstWhere(
          (option) => option['value'] == _fulfillment,
          orElse: () => options.first,
        );
        children.add(Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _fulfillmentTile(context, scheme, options[i]),
              ),
            ],
          ],
        ));
        children.add(const SizedBox(height: 6));
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            selectedOption['subtitle'] as String,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ));
      }
      if (_isDelivery) {
        children.add(const SizedBox(height: 10));
        children.add(_deliveryLocationCard(context, scheme));
      } else {
        children.add(const SizedBox(height: 8));
        children.add(TextField(
          controller: _pickupInfo,
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Nama pemesan / No. meja (opsional)'),
            prefixIcon: const Icon(Icons.person_outline),
          ),
        ));
      }
    }
    if (_type == 'ride') {
      children.addAll([
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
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
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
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
            prefixIcon: const Icon(Icons.place_outlined),
          ),
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _notesSection(BuildContext context, ColorScheme scheme) {
    final chips = const [
      'Tanpa es',
      'Pedas',
      'Tidak manis',
      'Bungkus terpisah',
      'Cepat',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        TextField(
          controller: _notes,
          maxLines: _notesExpanded ? 3 : 1,
          minLines: 1,
          onTap: () {
            if (!_notesExpanded) setState(() => _notesExpanded = true);
          },
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Catatan untuk penyedia'),
            prefixIcon: const Icon(Icons.sticky_note_2_outlined),
            suffixIcon: IconButton(
              tooltip: UiText.t(
                context,
                _notesExpanded ? 'Tutup' : 'Tambah catatan',
              ),
              onPressed: () => setState(() => _notesExpanded = !_notesExpanded),
              icon: Icon(
                _notesExpanded ? Icons.expand_less : Icons.expand_more,
                size: 20,
              ),
            ),
          ),
        ),
        if (_notesExpanded) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final chip in chips)
                ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text(
                    UiText.t(context, chip),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => _applyNoteChip(UiText.t(context, chip)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _priceRow(
    BuildContext context,
    String label,
    String value, {
    Color? color,
    bool bold = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: color ?? scheme.onSurfaceVariant,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentCard(
    BuildContext context, {
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _payment == value && enabled;
    final disabled = !enabled;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? () => setState(() => _payment = value) : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primaryContainer.withValues(alpha: 0.45)
                : (disabled
                    ? scheme.surfaceContainerLow
                    : scheme.surface),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: selected
                            ? scheme.primary
                            : (disabled
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 2,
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
              const SizedBox(width: 4),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 19,
                color: selected ? scheme.primary : scheme.outlineVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summarySection(
    BuildContext context,
    ColorScheme scheme, {
    required bool showButton,
  }) {
    final currency = '${widget.account['currency_code'] ?? 'IDR'}';
    final isDelivery = _type == 'food' && _isDelivery;
    final codBlocked = _type == 'food' && _fulfillment == 'delivery';
    final error = _validationError(context);
    final distance = _deliveryDistanceMeters;
    final eta = _deliveryEtaMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(context, 'Rincian pembayaran'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (_type == 'food')
                  _priceRow(
                    context,
                    UiText.t(context, 'Cara pengiriman'),
                    _fulfillmentLabel(context),
                  ),
                _priceRow(
                  context,
                  UiText.t(context, 'Subtotal'),
                  formatMoney(currency, _subtotalBeforeDiscount),
                ),
                if (_discountTotal > 0)
                  _priceRow(
                    context,
                    UiText.t(context, 'Diskon'),
                    '-${formatMoney(currency, _discountTotal)}',
                    color: context.sekitar.successText,
                  ),
                if (_voucherDiscount > 0)
                  _priceRow(
                    context,
                    UiText.t(context, 'Voucher'),
                    '-${formatMoney(currency, _voucherDiscount)}',
                    color: context.sekitar.successText,
                  ),
                if (_pointsDiscount > 0)
                  _priceRow(
                    context,
                    UiText.t(context, 'Poin loyalty'),
                    '-${formatMoney(currency, _pointsDiscount)}',
                    color: context.sekitar.successText,
                  ),
                if (isDelivery)
                  _priceRow(
                    context,
                    UiText.t(context, 'Ongkir'),
                    _deliveryQuoteLoading
                        ? UiText.t(context, 'Menghitung ongkir…')
                        : distance == null
                            ? '—'
                            : formatMoney(currency, _deliveryFeeEstimate),
                  ),
                if (isDelivery &&
                    !_deliveryQuoteLoading &&
                    distance != null &&
                    eta != null)
                  Row(
                    children: [
                      if (_deliveryQuote != null) ...[
                        Builder(builder: (context) {
                          final internalQuote =
                              '${_deliveryQuote?['source'] ?? ''}' ==
                                  'internal';
                          final zoneName = _deliveryZoneName;
                          return Icon(
                            internalQuote
                                ? Icons.home_work_outlined
                                : zoneName != null
                                    ? Icons.location_on_outlined
                                    : Icons.receipt_long_outlined,
                            size: 12,
                            color: scheme.primary,
                          );
                        }),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            '${_deliveryQuote?['source'] ?? ''}' == 'internal'
                                ? UiText.t(context, 'Tarif internal')
                                : _deliveryZoneName != null
                                    ? UiText.t(
                                        context,
                                        'Zona: {0}',
                                        [_deliveryZoneName!],
                                      )
                                    : UiText.t(context, 'Tarif umum'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          [
                            formatDistance(distance),
                            UiText.t(
                              context,
                              '±{0} mnt berkendara',
                              ['$eta'],
                            ),
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        UiText.t(context, 'Total'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(currency, _grandTotal),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (_discountTotal + _voucherDiscount + _pointsDiscount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      UiText.t(context, 'Anda hemat {0}', [
                        formatMoney(
                            currency,
                            _discountTotal + _voucherDiscount + _pointsDiscount),
                      ]),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.sekitar.successText,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _sectionTitle(
          context,
          UiText.t(context, 'Metode pembayaran'),
        ),
        _paymentCard(
          context,
          value: 'cash',
          icon: Icons.payments_outlined,
          title: UiText.t(context, 'Bayar di tempat'),
          subtitle: codBlocked
              ? UiText.t(context, 'Tidak tersedia untuk order antar.')
              : UiText.t(
                  context,
                  'Dibayar langsung ke penyedia saat pesanan diterima.',
                ),
          enabled: !codBlocked,
        ),
        _paymentCard(
          context,
          value: 'transfer',
          icon: Icons.account_balance_outlined,
          title: UiText.t(context, 'Transfer bank'),
          subtitle: UiText.t(
            context,
            'Transfer manual; penyedia mengonfirmasi pembayaran sebelum memproses.',
          ),
          enabled: true,
        ),
        const SizedBox(height: 6),
        _sectionTitle(
          context,
          UiText.t(context, 'Waktu pesan'),
          trailing: TextButton.icon(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: _pickScheduleWithChoice,
            icon: Icon(
              _scheduledAt == null
                  ? Icons.schedule_outlined
                  : Icons.event_available,
              size: 18,
            ),
            label: Text(
              _scheduledAt == null
                  ? UiText.t(context, 'Sekarang')
                  : UiText.t(context, 'Jadwalkan'),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ),
        if (_scheduledAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: _pickSchedule,
              icon: const Icon(Icons.edit_calendar_outlined, size: 18),
              label: Text(
                _scheduleLabel(context),
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (showButton) ...[
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                error,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.error,
                ),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _busy || error != null ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(UiText.t(context, 'Buat order')),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          UiText.t(context,
              'Pembayaran tunai/transfer dikonfirmasi manual oleh penyedia.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _applyPromo() async {
    final code = _promoController.text.trim().toUpperCase();
    if (code.isEmpty || _promoBusy) return;
    setState(() => _promoBusy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'orders/promo-preview',
        {
          'provider_account_id': widget.account['account_id'],
          'code': code,
          'subtotal': _itemsTotal,
        },
      );
      final discount = (data['discount'] as num?) ?? 0;
      if (!mounted) return;
      setState(() {
        _promoAppliedCode = code;
        _promoDiscount = discount;
        _voucherCode = code;
        _promoController.text = code;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Promo diterapkan.'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _promoBusy = false);
    }
  }

  Future<void> _openLoyaltyRewards() async {
    final api = context.read<AuthStore>().api;
    final accountId = widget.account['account_id'];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          var loading = true;
          var rewards = <Map<String, dynamic>>[];
          var balance = _loyaltyBalance;
          var loaded = false;
          Future<void> load() async {
            try {
              final data = await api.get(
                'me/loyalty/rewards',
                query: {'account_id': '$accountId'},
              );
              if (data is Map) {
                balance = (data['balance'] as num?)?.toInt() ?? 0;
                rewards = data['rewards'] is List
                    ? (data['rewards'] as List)
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList()
                    : [];
              }
            } catch (error) {
              if (mounted) showErrorSnack(context, error);
            }
            loading = false;
          }

          if (!loaded) {
            loaded = true;
            load().then((_) {
              if (sheetContext.mounted) setSheetState(() {});
            });
          }
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.55,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            UiText.t(sheetContext, 'Tukar poin'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${UiText.t(sheetContext, 'Saldo')}: $balance poin',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : rewards.isEmpty
                            ? Center(
                                child: Text(
                                  UiText.t(sheetContext, 'Belum ada hadiah.'),
                                ),
                              )
                            : ListView.separated(
                                itemCount: rewards.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final reward = rewards[index];
                                  final cost =
                                      (reward['points_cost'] as num?)?.toInt() ??
                                          0;
                                  final stock = reward['stock'];
                                  final soldOut = stock != null &&
                                      (stock as num).toInt() <= 0;
                                  final canRedeem =
                                      !soldOut && balance >= cost;
                                  return ListTile(
                                    dense: true,
                                    title: Text(
                                      '${reward['name'] ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      [
                                        '$cost poin',
                                        if (stock != null) 'stok $stock',
                                        if ('${reward['description'] ?? ''}'
                                            .trim()
                                            .isNotEmpty)
                                          '${reward['description']}',
                                      ].join(' · '),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    trailing: FilledButton.tonal(
                                      onPressed: canRedeem
                                          ? () async {
                                              try {
                                                final data = await api.post(
                                                  'me/loyalty/redeem',
                                                  {
                                                    'account_id': accountId,
                                                    'reward_id':
                                                        reward['reward_id'],
                                                  },
                                                );
                                                final redemption =
                                                    data['redemption'];
                                                final code = redemption is Map
                                                    ? '${redemption['code'] ?? ''}'
                                                    : '';
                                                balance =
                                                    (data['balance'] as num?)
                                                            ?.toInt() ??
                                                        balance;
                                                if (mounted) {
                                                  await _loadLoyalty();
                                                }
                                                if (sheetContext.mounted) {
                                                  setSheetState(() {});
                                                  await showDialog<void>(
                                                    context: context,
                                                    builder: (
                                                      dialogContext,
                                                    ) =>
                                                        AlertDialog(
                                                      title: Text(UiText.t(
                                                        dialogContext,
                                                        'Hadiah berhasil ditukar',
                                                      )),
                                                      content: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Text(
                                                            '${reward['name'] ?? ''}',
                                                            textAlign:
                                                                TextAlign.center,
                                                          ),
                                                          const SizedBox(
                                                            height: 8,
                                                          ),
                                                          SelectableText(
                                                            code,
                                                            style: const TextStyle(
                                                              fontSize: 22,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              letterSpacing: 2,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            height: 6,
                                                          ),
                                                          Text(
                                                            UiText.t(
                                                              dialogContext,
                                                              'Tunjukkan kode ini ke penjual saat mengambil hadiah.',
                                                            ),
                                                            textAlign:
                                                                TextAlign.center,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 11.5,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                      actions: [
                                                        FilledButton(
                                                          onPressed: () =>
                                                              Navigator.of(
                                                                dialogContext,
                                                              ).pop(),
                                                          child: Text(
                                                            UiText.t(
                                                              dialogContext,
                                                              'Tutup',
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                }
                                              } catch (error) {
                                                if (mounted) {
                                                  showErrorSnack(context, error);
                                                }
                                              }
                                            }
                                          : null,
                                      child: Text(
                                        soldOut
                                            ? UiText.t(context, 'Habis')
                                            : UiText.t(context, 'Tukar'),
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _loyaltySection(BuildContext context, ColorScheme scheme) {
    if (!_loyaltyEnabled || _loyaltyBalance <= 0) return const SizedBox.shrink();
    final currency = '${widget.account['currency_code'] ?? 'IDR'}';
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            dense: true,
            secondary: Icon(Icons.loyalty_outlined, color: scheme.primary),
            title: Text(
              UiText.t(context, 'Pakai poin loyalty'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              [
                UiText.t(context, 'Saldo {0} poin · potongan hingga {1}', [
                  '$_loyaltyBalance',
                  formatMoney(currency, _loyaltyBalance),
                ]),
                if (_loyaltyTier.isNotEmpty) '· $_loyaltyTier',
                if (_loyaltyNextTier.isNotEmpty && _loyaltyPointsToNext > 0)
                  '· ${UiText.t(context, '{0} poin lagi ke {1}', ['$_loyaltyPointsToNext', _loyaltyNextTier])}',
              ].join(' '),
              style: const TextStyle(fontSize: 11.5),
            ),
            value: _usePoints,
            onChanged: (value) => setState(() => _usePoints = value),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: TextButton.icon(
                onPressed: _openLoyaltyRewards,
                icon: const Icon(Icons.card_giftcard_outlined, size: 16),
                label: Text(UiText.t(context, 'Tukar poin')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _voucherSection(BuildContext context, ColorScheme scheme) {
    final currency = '${widget.account['currency_code'] ?? 'IDR'}';
    final showPromo = widget.liveId == null;
    if (_vouchers.isEmpty && !showPromo) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.confirmation_number_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 7),
                Text(
                  UiText.t(context, 'Voucher'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (_vouchers.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final voucher in _vouchers)
                    ChoiceChip(
                      selected: _voucherCode == voucher['code'],
                      showCheckmark: false,
                      onSelected: (_) {
                        final code = '${voucher['code'] ?? ''}';
                        setState(() {
                          _voucherCode = _voucherCode == code ? null : code;
                          if (_voucherCode != _promoAppliedCode) {
                            _promoAppliedCode = null;
                            _promoDiscount = 0;
                          }
                        });
                      },
                      label: Text(
                        _voucherLabel(context, voucher, currency),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (showPromo) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _promoController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(
                          Icons.local_offer_outlined,
                          size: 17,
                        ),
                        hintText: UiText.t(context, 'Kode promo'),
                      ),
                      onSubmitted: (_) => _applyPromo(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _promoBusy ? null : _applyPromo,
                    child: _promoBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(UiText.t(context, 'Pakai')),
                  ),
                ],
              ),
              if (_promoAppliedCode != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle,
                          size: 15, color: scheme.primary),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '$_promoAppliedCode · −${formatMoney(currency, _promoDiscount)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() {
                          _promoAppliedCode = null;
                          _promoDiscount = 0;
                          _promoController.clear();
                          if (_voucherCode != null &&
                              _selectedVoucher == null) {
                            _voucherCode = null;
                          }
                        }),
                        child: Text(
                          UiText.t(context, 'Hapus'),
                          style: TextStyle(fontSize: 11.5, color: scheme.error),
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

  String _voucherLabel(
    BuildContext context,
    Map<String, dynamic> voucher,
    String currency,
  ) {
    final type = '${voucher['discount_type']}';
    final value = voucher['discount_value'] as num? ?? 0;
    final discount =
        type == 'percent' ? '$value%' : formatMoney(currency, value);
    final minSpend = voucher['min_spend'] as num? ?? 0;
    final base = '${voucher['code'] ?? ''} · $discount';
    if (minSpend <= 0) return base;
    return '$base · ${UiText.t(context, 'Min. belanja')} ${formatMoney(currency, minSpend)}';
  }

  Widget _bottomBar(BuildContext context, ColorScheme scheme) {
    final currency = '${widget.account['currency_code'] ?? 'IDR'}';
    final error = _validationError(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      error,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _type == 'food'
                              ? '${UiText.t(context, 'Total')} · ${_fulfillmentLabel(context)}'
                              : UiText.t(context, 'Total'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          formatMoney(currency, _grandTotal),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(150, 46),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _busy || error != null ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(UiText.t(context, 'Buat order')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final scheme = Theme.of(context).colorScheme;
    final title =
        UiText.t(context, 'Pesan • {0}', ['${account['display_name']}']);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final leftSections = <Widget>[
      _itemsSection(context, scheme),
      _fulfillmentSection(context, scheme),
      _voucherSection(context, scheme),
      _loyaltySection(context, scheme),
      _notesSection(context, scheme),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _available.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.remove_shopping_cart_outlined,
                        size: 42, color: scheme.onSurfaceVariant),
                    const SizedBox(height: 10),
                    Text(
                      UiText.t(context, 'Belum ada layanan yang bisa dipesan.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(UiText.t(context, 'Kembali')),
                    ),
                  ],
                ),
              ),
            )
          : wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                            children: leftSections,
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
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                          children: [
                            _summarySection(
                              context,
                              scheme,
                              showButton: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    ...leftSections,
                    const SizedBox(height: 16),
                    _summarySection(context, scheme, showButton: false),
                  ],
                ),
      bottomNavigationBar:
          _available.isEmpty || wide ? null : _bottomBar(context, scheme),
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
    this.onRemove,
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
  final VoidCallback? onRemove;

  IconData _categoryIcon() {
    final kind = '${service['kind'] ?? ''}';
    if (kind == 'service') return Icons.handyman_outlined;
    final category = '${service['category'] ?? ''}'.toLowerCase();
    if (category.contains('minum') ||
        category.contains('kopi') ||
        category.contains('teh')) {
      return Icons.local_cafe_outlined;
    }
    if (category.contains('makan') ||
        category.contains('snack') ||
        category.contains('kue')) {
      return Icons.restaurant_outlined;
    }
    return Icons.inventory_2_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final price = (service['price'] as num?) ?? 0;
    final discount = service['discount_price'] as num?;
    final hasDiscount = discount != null && discount > 0 && discount < price;
    final stock = maxQuantity;
    final soldOut =
        service['is_active'] == false || (stock != null && stock <= 0);
    final canAdd = !soldOut && (stock == null || quantity < stock);
    final minOrder = (service['min_order'] as num?)?.toInt() ?? 1;
    final imageId = service['image_media_id'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 46,
              height: 46,
              child: imageId is int
                  ? AppNetworkImage(
                      url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
                      headers: {
                        'Authorization':
                            'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
                      },
                      fit: BoxFit.cover,
                      lowQuality: true,
                      thumbnailWidth: 120,
                    )
                  : Container(
                      color: scheme.primaryContainer.withValues(alpha: 0.45),
                      child: Icon(
                        _categoryIcon(),
                        size: 23,
                        color: scheme.primary,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${service['name'] ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    if (hasDiscount)
                      Text(
                        formatMoney(currency, price),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    Text(
                      formatMoney(currency, unitPrice),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            hasDiscount ? FontWeight.w800 : FontWeight.w600,
                        color: hasDiscount ? context.sekitar.accent : null,
                      ),
                    ),
                    if (stock != null)
                      Text(
                        '· ${UiText.t(context, 'stok')} $stock',
                        style: TextStyle(
                          fontSize: 11.5,
                          color:
                              soldOut ? scheme.error : scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                if (minOrder > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      UiText.t(context, 'Minimal {0}', ['$minOrder']),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: context.sekitar.warningStrong,
                      ),
                    ),
                  ),
                if (quantity > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '$quantity × ${formatMoney(currency, unitPrice)} = '
                      '${formatMoney(currency, unitPrice * quantity)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final entry in optionGroups.entries)
                  if (entry.value.isNotEmpty)
                    Row(
                      children: [
                        if (entry.key.isNotEmpty) ...[
                          Flexible(
                            child: Text(
                              '${entry.key}: ',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                        ],
                        Flexible(
                          child: DropdownButtonHideUnderline(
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
                                      overflow: TextOverflow.ellipsis,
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
                        ),
                      ],
                    ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (quantity <= 0)
            SizedBox(
              width: 30,
              height: 30,
              child: IconButton.filledTonal(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                tooltip: UiText.t(context, 'Tambah'),
                onPressed: canAdd ? () => onChanged(1) : null,
                icon: const Icon(Icons.add, size: 18),
              ),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _QtyButton(
                  icon: Icons.remove,
                  onTap: () => onChanged(quantity - 1),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '$quantity',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _QtyButton(
                  icon: Icons.add,
                  onTap: canAdd ? () => onChanged(quantity + 1) : null,
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: UiText.t(context, 'Hapus item'),
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    padding: EdgeInsets.zero,
                    onPressed: onRemove,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: scheme.error,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton.outlined(
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      iconSize: 16,
      icon: Icon(icon),
    );
  }
}
