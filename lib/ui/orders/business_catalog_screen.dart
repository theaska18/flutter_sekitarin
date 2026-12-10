import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/business_cart.dart';
import '../../state/search_focus.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
import '../widgets/app_search_field.dart';
import '../../config.dart';
import 'create_order_screen.dart';

/// Item list + cart for warung/service businesses (non-driver).
class BusinessCatalogScreen extends StatefulWidget {
  const BusinessCatalogScreen({
    super.key,
    required this.accountId,
    this.initialName,
    this.preview = false,
  });

  final int accountId;
  final String? initialName;
  final bool preview;

  @override
  State<BusinessCatalogScreen> createState() => _BusinessCatalogScreenState();
}

class _BusinessCatalogScreenState extends State<BusinessCatalogScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final Map<int, int> _qty = {};
  bool _searching = false;
  Map<String, dynamic> _account = {};
  List<Map<String, dynamic>> _services = [];
  bool _loading = true;

  String get _currency => '${_account['currency_code'] ?? 'IDR'}';
  String _query = '';
  String _categoryFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchFocusMode.value = false;
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _persistCart() {
    BusinessCart.save(widget.accountId, _qty);
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get('accounts/${widget.accountId}');
      final account = data is Map && data['account'] is Map
          ? Map<String, dynamic>.from(data['account'] as Map)
          : <String, dynamic>{};
      final listing = await api.get(
        'accounts/${widget.accountId}/services',
        query: {'include_inactive': '1'},
      );
      final rows = listing is Map && listing['data'] is List
          ? (listing['data'] as List)
          : const [];
      final orderType = orderTypeForAccount(account['type_code'] as String?);
      final kind = orderType == 'food' ? 'product' : orderType;
      final services = rows
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) =>
              item['is_active'] != false && '${item['kind']}' == kind)
          .toList();
      if (!mounted) return;
      setState(() {
        _account = account;
        _services = services;
        _qty
          ..clear()
          ..addAll(BusinessCart.itemsFor(widget.accountId));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  num _unitPrice(Map<String, dynamic> service) {
    final price = (service['price'] as num?)?.toDouble() ?? 0;
    final discount = (service['discount_price'] as num?)?.toDouble();
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  static int? _minutesOf(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.length < 4) return null;
    final parts = text.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return hour * 60 + minute;
  }

  static bool _openNow(Map<String, dynamic> service) {
    final server = service['is_available_now'];
    if (server is bool) return server;
    final days = [
      for (final part in '${service['available_days'] ?? ''}'.split(','))
        if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
    ];
    final now = DateTime.now();
    if (days.isNotEmpty && !days.contains(now.weekday)) return false;
    final from = _minutesOf(service['available_from']);
    final to = _minutesOf(service['available_to']);
    if (from == null || to == null) return true;
    final minutes = now.hour * 60 + now.minute;
    if (from <= to) return minutes >= from && minutes <= to;
    return minutes >= from || minutes <= to;
  }

  List<String> get _categories {
    final values = <String>{};
    for (final service in _services) {
      final category = '${service['category'] ?? ''}'.trim();
      if (category.isNotEmpty) values.add(category);
    }
    final list = values.toList()..sort();
    return list;
  }

  List<Map<String, dynamic>> get _filtered {
    final needle = _query.trim().toLowerCase();
    return _services.where((item) {
      if (_categoryFilter != 'all' &&
          '${item['category'] ?? ''}' != _categoryFilter) {
        return false;
      }
      if (needle.isEmpty) return true;
      return '${item['name'] ?? ''}'.toLowerCase().contains(needle) ||
          '${item['description'] ?? ''}'.toLowerCase().contains(needle) ||
          '${item['sku'] ?? ''}'.toLowerCase().contains(needle) ||
          '${item['category'] ?? ''}'.toLowerCase().contains(needle);
    }).toList();
  }

  int get _cartCount => _qty.values.fold(0, (sum, value) => sum + value);

  num get _cartTotal {
    var total = 0.0;
    for (final service in _services) {
      final id = service['service_id'] as int;
      total += _unitPrice(service) * (_qty[id] ?? 0);
    }
    return total;
  }

  Future<void> _openCart() async {
    if (_cartCount == 0) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CreateOrderScreen(
          account: _account,
          services: _services,
          initialItems: Map<int, int>.from(_qty)..removeWhere((_, v) => v <= 0),
          showOnlySelected: true,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _qty
          ..clear()
          ..addAll(BusinessCart.itemsFor(widget.accountId));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final name = '${_account['display_name'] ?? widget.initialName ?? ''}';
    return Scaffold(
      appBar: _searching
          ? null
          : AppBar(
              title: Text(
                widget.preview
                    ? l10n.catalogPreview
                    : name.isEmpty
                        ? l10n.businessServices
                        : name,
              ),
              actions: [
                if (!widget.preview)
                  IconButton(
                    tooltip: l10n.cart,
                    onPressed: _cartCount == 0 ? null : _openCart,
                    icon: Badge(
                      isLabelVisible: _cartCount > 0,
                      label: Text('$_cartCount'),
                      child: const Icon(Icons.shopping_cart_outlined),
                    ),
                  ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    _searching ? MediaQuery.paddingOf(context).top + 8 : 8,
                    12,
                    8,
                  ),
                  child: AppSearchField(
                    controller: _search,
                    focusNode: _searchFocus,
                    hint: l10n.searchItems,
                    onFocusChange: (focused) {
                      setState(() => _searching = focused);
                      searchFocusMode.value = focused;
                    },
                    onChanged: (value) => setState(() => _query = value),
                    showClear: _query.isNotEmpty,
                    onClear: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
                ),
                if (_categories.isNotEmpty)
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      itemCount: _categories.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final value =
                            index == 0 ? 'all' : _categories[index - 1];
                        return FilterChip(
                          label: Text(index == 0 ? l10n.catalogAll : value),
                          selected: _categoryFilter == value,
                          onSelected: (_) =>
                              setState(() => _categoryFilter = value),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          labelStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          showCheckmark: false,
                        );
                      },
                    ),
                  ),
                Expanded(
                  child: _filtered.isEmpty
                      ? Center(child: Text(l10n.emptyServices))
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 120),
                          itemCount: _filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, index) =>
                              _row(_filtered[index], scheme),
                        ),
                ),
              ],
            ),
      bottomNavigationBar: _cartCount == 0 || widget.preview
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: FilledButton(
                  onPressed: _openCart,
                  child: Row(
                    children: [
                      const Icon(Icons.shopping_cart_checkout, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l10n.cart)),
                      Text(
                        '${_cartCount} · ${formatMoney(_currency, _cartTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _row(Map<String, dynamic> service, ColorScheme scheme) {
    final id = service['service_id'] as int;
    final qty = _qty[id] ?? 0;
    final price = _unitPrice(service);
    final original = (service['price'] as num?) ?? 0;
    final stock = (service['stock_quantity'] as num?)?.toInt();
    final closed = !_openNow(service);
    final canAdd = !closed &&
        (service['track_stock'] != true || stock == null || qty < stock);
    final imageId = service['image_media_id'];
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
      leading: imageId is int
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
                headers: {
                  'Authorization':
                      'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
                },
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 120,
              ),
            )
          : const Icon(Icons.inventory_2_outlined),
      title: Text(
        '${service['name'] ?? ''}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
        children: [
          if (price < original) ...[
            Text(
              formatMoney(_currency, original),
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            formatMoney(_currency, price),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: price < original ? scheme.primary : null,
            ),
          ),
          if (stock != null) ...[
            const SizedBox(width: 8),
            Text('· ${UiText.t(context, 'stok')} $stock'),
          ],
        ],
          ),
          if (closed)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                AppLocalizations.of(context).unavailableNow,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.error,
                ),
              ),
            ),
          if ('${service['category'] ?? ''}'.isNotEmpty ||
              '${service['sku'] ?? ''}'.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                [
                  if ('${service['category'] ?? ''}'.isNotEmpty)
                    '${service['category']}',
                  if ('${service['sku'] ?? ''}'.isNotEmpty)
                    '${service['sku']}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      trailing: widget.preview ? null : Stack(
        clipBehavior: Clip.none,
        children: [
          OutlinedButton.icon(
            onPressed: canAdd
                ? () {
                    setState(() => _qty[id] = qty + 1);
                    _persistCart();
                  }
                : null,
            icon: const Icon(Icons.add_shopping_cart, size: 16),
            label: Text(UiText.t(context, 'Tambah')),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          if (qty > 0)
            PositionedDirectional(
              top: -7,
              end: -7,
              child: Container(
                constraints:
                    const BoxConstraints(minWidth: 20, minHeight: 20),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: scheme.surface, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$qty',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimary,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
