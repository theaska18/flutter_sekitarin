import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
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
import '../business/booking_form_screen.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/inline_message.dart';

/// Item list + cart for warung/service businesses (non-driver).
class BusinessCatalogScreen extends StatefulWidget {
  const BusinessCatalogScreen({
    super.key,
    required this.accountId,
    this.initialName,
    this.preview = false,
    this.liveId,
    this.flashSales = const {},
  });

  final int accountId;
  final String? initialName;
  final bool preview;
  final int? liveId;
  final Map<int, Map<String, dynamic>> flashSales;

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
  String? _error;

  String get _currency => '${_account['currency_code'] ?? 'IDR'}';
  String _query = '';
  String _categoryFilter = 'all';
  String _kindFilter = 'all';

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
          .where(
            (item) => item['is_active'] != false && '${item['kind']}' == kind,
          )
          .toList();
      if (!mounted) return;
      setState(() {
        _account = account;
        _services = services;
        _qty
          ..clear()
          ..addAll(BusinessCart.itemsFor(widget.accountId));
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(context, error);
      });
    }
  }

  num _unitPrice(Map<String, dynamic> service) {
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

  List<String> get _kinds {
    final values = <String>{};
    for (final service in _services) {
      final kind = '${service['kind'] ?? ''}'.trim();
      if (kind.isNotEmpty) values.add(kind);
    }
    return values.toList();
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
      if (_kindFilter != 'all' && '${item['kind'] ?? ''}' != _kindFilter) {
        return false;
      }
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
      FluentPageRoute<void>(
        builder: (_) => CreateOrderScreen(
          account: _account,
          services: _services,
          initialItems: Map<int, int>.from(_qty)..removeWhere((_, v) => v <= 0),
          showOnlySelected: true,
          liveId: widget.liveId,
          flashSales: widget.flashSales,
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

  Widget _emptyState(
    AppLocalizations l10n,
    _LocalScheme scheme, {
    required bool filtered,
  }) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          24 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  filtered ? FluentIcons.search : FluentIcons.package,
                  size: 23,
                  color: accent,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                filtered ? l10n.catalogNoMatch : l10n.emptyServices,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!filtered && !widget.preview) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.catalogEmptyHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: muted,
                  ),
                ),
              ],
              if (filtered) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: OutlinedButton(
                    onPressed: () {
                      _search.clear();
                      setState(() {
                        _query = '';
                        _kindFilter = 'all';
                        _categoryFilter = 'all';
                      });
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.clear, size: 15),
                        const SizedBox(width: 5),
                        Text(
                          UiText.t(context, 'Hapus filter'),
                          style: const TextStyle(
                            fontSize: 11.5,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _schemeOf(context);
    final name = '${_account['display_name'] ?? widget.initialName ?? ''}';
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final hasFilter = _query.trim().isNotEmpty ||
        _kindFilter != 'all' ||
        _categoryFilter != 'all';
    return AppScaffold(
      appBar: _searching
          ? null
          : AppBar(
              leading: IconButton(
                iconButtonMode: IconButtonMode.small,
                icon: const Icon(FluentIcons.back),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              title: Text(
                widget.preview
                    ? l10n.catalogPreview
                    : name.isEmpty
                        ? l10n.businessServices
                        : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (!widget.preview && _account['booking_enabled'] == true)
                  Tooltip(
                    message: UiText.t(context, 'Buat janji'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: () => Navigator.of(context).push(
                        FluentPageRoute<void>(
                          builder: (_) => BookingFormScreen(
                            accountId: widget.accountId,
                            accountName:
                                '${_account['display_name'] ?? widget.initialName ?? ''}',
                            services: _services,
                          ),
                        ),
                      ),
                      icon: const Icon(FluentIcons.event_accepted, size: 18),
                    ),
                  ),
                if (!widget.preview)
                  Tooltip(
                    message: l10n.cart,
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: _cartCount == 0 ? null : _openCart,
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(FluentIcons.shopping_cart, size: 18),
                          if (_cartCount > 0)
                            Positioned(
                              top: -5,
                              right: -6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$_cartCount',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InlineMessage(_error!, isError: true),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 38,
                            child: OutlinedButton(
                              onPressed: () {
                                setState(() {
                                  _loading = true;
                                  _error = null;
                                });
                                _load();
                              },
                              child: Text(UiText.t(context, 'Coba lagi')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                12,
                                _searching
                                    ? MediaQuery.paddingOf(context).top + 8
                                    : 6,
                                12,
                                6,
                              ),
                              child: AppSearchField(
                                controller: _search,
                                focusNode: _searchFocus,
                                hint: l10n.searchItems,
                                onFocusChange: (focused) {
                                  setState(() => _searching = focused);
                                  searchFocusMode.value = focused;
                                },
                                onChanged: (value) =>
                                    setState(() => _query = value),
                                showClear: _query.isNotEmpty,
                                onClear: () {
                                  _search.clear();
                                  setState(() => _query = '');
                                },
                              ),
                            ),
                            if (_kinds.length > 1)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  4,
                                ),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    ToggleButton(
                                      checked: _kindFilter == 'all',
                                      onChanged: (_) => setState(
                                        () => _kindFilter = 'all',
                                      ),
                                      child: Text(
                                        l10n.catalogAll,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    for (final kind in _kinds)
                                      ToggleButton(
                                        checked: _kindFilter == kind,
                                        onChanged: (_) => setState(
                                          () => _kindFilter = kind,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              kind == 'service'
                                                  ? FluentIcons.repair
                                                  : FluentIcons.package,
                                              size: 15,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              kind == 'service'
                                                  ? UiText.t(context, 'Jasa')
                                                  : UiText.t(context, 'Barang'),
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (_categories.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  4,
                                ),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    ToggleButton(
                                      checked: _categoryFilter == 'all',
                                      onChanged: (_) => setState(
                                        () => _categoryFilter = 'all',
                                      ),
                                      child: Text(
                                        l10n.catalogAllCategories,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    for (final value in _categories)
                                      ToggleButton(
                                        checked: _categoryFilter == value,
                                        onChanged: (_) => setState(
                                          () => _categoryFilter = value,
                                        ),
                                        child: Text(
                                          value,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: _filtered.isEmpty
                          ? _emptyState(
                              l10n,
                              scheme,
                              filtered: hasFilter || _services.isNotEmpty,
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final columns =
                                    (constraints.maxWidth / 190)
                                        .floor()
                                        .clamp(2, 4);
                                final grid = MasonryGridView.count(
                                  padding: EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    12,
                                    (widget.preview ? 18 : 120) + bottomInset,
                                  ),
                                  crossAxisCount: columns,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  itemCount: _filtered.length,
                                  itemBuilder: (_, index) =>
                                      _productCard(_filtered[index], scheme),
                                );
                                if (constraints.maxWidth <= 1100) return grid;
                                return Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1100,
                                    ),
                                    child: grid,
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
      bottomNavigationBar: _cartCount == 0 || widget.preview
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: FilledButton(
                onPressed: _openCart,
                child: Row(
                  children: [
                    const Icon(FluentIcons.shopping_cart_solid, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.cart,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '$_cartCount · ${formatMoney(_currency, _cartTotal)}',
                      maxLines: 1,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _productCard(Map<String, dynamic> service, _LocalScheme scheme) {
    final id = service['service_id'] as int;
    final qty = _qty[id] ?? 0;
    final price = _unitPrice(service);
    final original = (service['price'] as num?) ?? 0;
    final stock = (service['stock_quantity'] as num?)?.toInt();
    final closed = !_openNow(service);
    final canAdd =
        !closed &&
        (service['track_stock'] != true || stock == null || qty < stock);
    final imageId = service['image_media_id'];
    final isService = '${service['kind'] ?? ''}' == 'service';
    final duration = (service['duration_minutes'] as num?)?.toInt() ?? 0;
    final category = '${service['category'] ?? ''}'.trim();
    final hasDiscount = original > 0 && price < original;
    final discount = hasDiscount
        ? (100 - (price / original * 100)).round().clamp(1, 99)
        : 0;
    final lowStock = stock != null && stock <= 5;
    final token = context.read<AuthStore>().api.accessToken;
    final icon = isService ? FluentIcons.repair : _categoryIcon(category);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        onTap: widget.preview ? null : () => _openProductPreview(service),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 112,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageId is int)
                    AppNetworkImage(
                      url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
                      headers: token == null || token.isEmpty
                          ? null
                          : {'Authorization': 'Bearer $token'},
                      fit: BoxFit.cover,
                      lowQuality: true,
                      thumbnailWidth: 300,
                    )
                  else
                    ColoredBox(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.10),
                        scheme.surfaceContainerLow,
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          size: 38,
                          color: scheme.primary.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  if (hasDiscount)
                    PositionedDirectional(
                      top: 6,
                      start: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: context.sekitar.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '-$discount%',
                          style: TextStyle(
                            color: context.sekitar.accent.basedOnLuminance(),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    bottom: 6,
                    start: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isService
                                ? FluentIcons.repair
                                : FluentIcons.package,
                            size: 10,
                            color: scheme.onPrimary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            UiText.t(context, isService ? 'Jasa' : 'Barang'),
                            style: TextStyle(
                              color: scheme.onPrimary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!widget.preview)
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: qty == 0
                          ? _addControl(
                              enabled: canAdd,
                              onTap: () {
                                setState(() => _qty[id] = qty + 1);
                                _persistCart();
                              },
                            )
                          : Container(
                              decoration: BoxDecoration(
                                color: scheme.surface.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: scheme.outlineVariant.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _qtyButton(
                                    icon: FluentIcons.remove,
                                    onTap: () {
                                      setState(() {
                                        if (qty <= 1) {
                                          _qty.remove(id);
                                        } else {
                                          _qty[id] = qty - 1;
                                        }
                                      });
                                      _persistCart();
                                    },
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Text(
                                      '$qty',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  _qtyButton(
                                    icon: FluentIcons.add,
                                    onTap: canAdd
                                        ? () {
                                            setState(() => _qty[id] = qty + 1);
                                            _persistCart();
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                    ),
                  if (closed)
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color(0x73000000),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xB3000000),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              AppLocalizations.of(context).unavailableNow,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${service['name'] ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  if ((service['rating_count'] as num? ?? 0) > 0) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          FluentIcons.favorite_star_fill,
                          size: 13,
                          color: context.sekitar.warningBright,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${((service['rating_average'] as num?) ?? 0).toStringAsFixed(1)} '
                          '(${service['rating_count']})',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              formatMoney(_currency, price),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: hasDiscount
                                    ? context.sekitar.accent
                                    : scheme.onSurface,
                              ),
                            ),
                            if (hasDiscount)
                              Text(
                                formatMoney(_currency, original),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (isService && duration > 0)
                                  UiText.t(context, 'Durasi {0} mnt', [
                                    '$duration',
                                  ]),
                                if (!isService && lowStock)
                                  '${UiText.t(context, 'stok')} $stock'
                                else if (!isService &&
                                    service['track_stock'] == true &&
                                    stock != null)
                                  '${UiText.t(context, 'stok')} $stock',
                                if (service['sold_count'] is num &&
                                    (service['sold_count'] as num) > 0)
                                  '${service['sold_count']} ${UiText.t(context, 'terjual')}',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: lowStock
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: lowStock
                                    ? context.sekitar.warningStrong
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addControl({required bool enabled, required VoidCallback onTap}) {
    final scheme = _schemeOf(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        color: const Color(0x00000000),
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FluentIcons.add,
                  size: 18,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _qtyButton({required IconData icon, VoidCallback? onTap}) {
    final scheme = _schemeOf(context);
    return Container(
      color: const Color(0x00000000),
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              child: Icon(
                icon,
                size: 16,
                color: onTap == null
                    ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                    : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _categoryIcon(String category) {
    final value = category.toLowerCase();
    if (value.contains('minum') ||
        value.contains('kopi') ||
        value.contains('teh')) {
      return FluentIcons.coffee;
    }
    if (value.contains('makan') ||
        value.contains('snack') ||
        value.contains('kue')) {
      return FluentIcons.eat_drink;
    }
    return FluentIcons.package;
  }

  Future<void> _openReviews(Map<String, dynamic> service) async {
    final serviceId = service['service_id'];
    if (serviceId is! int) return;
    final scheme = _schemeOf(context);
    await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        var loading = true;
        String? error;
        Map<String, dynamic>? data;
        Future<void> load(StateSetter setSheetState) async {
          setSheetState(() {
            loading = true;
            error = null;
          });
          try {
            final result = await context.read<AuthStore>().api.get(
              'services/$serviceId/reviews',
            );
            if (!sheetContext.mounted) return;
            setSheetState(() {
              data = result is Map ? Map<String, dynamic>.from(result) : null;
              loading = false;
            });
          } catch (err) {
            if (!sheetContext.mounted) return;
            setSheetState(() {
              error = apiErrorMessage(sheetContext, err);
              loading = false;
            });
          }
        }

        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            if (data == null && error == null && loading) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (sheetContext.mounted) load(setSheetState);
              });
            }
            final rows = data?['data'] is List
                ? (data!['data'] as List)
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                : <Map<String, dynamic>>[];
            return SafeArea(
              top: false,
              bottom: false,
              child: SizedBox(
                height: MediaQuery.sizeOf(sheetContext).height * 0.62,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${UiText.t(sheetContext, 'Ulasan produk')} · ${service['name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if ((data?['rating_count'] as num? ?? 0) > 0)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  FluentIcons.favorite_star_fill,
                                  size: 16,
                                  color: context.sekitar.warningBright,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${((data?['rating_average'] as num?) ?? 0).toStringAsFixed(1)} (${data?['rating_count']})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: loading
                          ? const Center(child: ProgressRing())
                          : error != null
                          ? Center(
                              child: Button(
                                onPressed: () => load(setSheetState),
                                child: Text(
                                  UiText.t(sheetContext, 'Coba lagi'),
                                ),
                              ),
                            )
                          : rows.isEmpty
                          ? Center(
                              child: Text(
                                UiText.t(sheetContext, 'Belum ada ulasan'),
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              itemCount: rows.length,
                              separatorBuilder: (_, __) => const Divider(),
                              itemBuilder: (context, index) {
                                final row = rows[index];
                                final rating =
                                    (row['rating'] as num?)?.toInt() ?? 0;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${row['display_name'] ?? ''}',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (var i = 1; i <= 5; i++)
                                                Icon(
                                                  i <= rating
                                                      ? FluentIcons.favorite_star_fill
                                                      : FluentIcons.favorite_star,
                                                  size: 13,
                                                  color: context
                                                      .sekitar
                                                      .warningBright,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      if ('${row['body'] ?? ''}'
                                          .trim()
                                          .isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: Text(
                                            '${row['body']}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          timeAgo('${row['created_at'] ?? ''}'),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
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
        );
      },
    );
  }

  Future<void> _openProductPreview(Map<String, dynamic> service) async {
    final scheme = _schemeOf(context);
    final imageId = service['image_media_id'];
    final price = _unitPrice(service);
    final original = (service['price'] as num?) ?? 0;
    final stock = (service['stock_quantity'] as num?)?.toInt();
    final closed = !_openNow(service);
    final token = context.read<AuthStore>().api.accessToken;
    await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (imageId is int)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: AppNetworkImage(
                      url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
                      headers: token == null || token.isEmpty
                          ? null
                          : {'Authorization': 'Bearer $token'},
                      fit: BoxFit.cover,
                      lowQuality: true,
                      thumbnailWidth: 600,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                '${service['name'] ?? ''}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              GestureDetector(
                onTap: () => _openReviews(service),
                child: Row(
                  children: [
                    Icon(
                      FluentIcons.favorite_star_fill,
                      size: 15,
                      color: context.sekitar.warningBright,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      (service['rating_count'] as num? ?? 0) > 0
                          ? '${((service['rating_average'] as num?) ?? 0).toStringAsFixed(1)} · '
                                '${service['rating_count']} ${UiText.t(sheetContext, 'ulasan')}'
                          : UiText.t(sheetContext, 'Belum ada ulasan'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      FluentIcons.chevron_right,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatMoney(_currency, price),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: price < original
                      ? context.sekitar.accent
                      : scheme.onSurface,
                ),
              ),
              if (original > price)
                Text(
                  formatMoney(_currency, original),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                [
                  '${UiText.t(sheetContext, 'Jenis')}: '
                      '${UiText.t(sheetContext, '${service['kind']}' == 'service' ? 'Jasa' : 'Barang')}',
                  if ('${service['category'] ?? ''}'.isNotEmpty)
                    '${service['category']}',
                  if ('${service['sku'] ?? ''}'.isNotEmpty)
                    'SKU ${service['sku']}',
                  if ('${service['kind']}' == 'service' &&
                      (service['duration_minutes'] as num? ?? 0) > 0)
                    UiText.t(sheetContext, 'Durasi {0} mnt', [
                      '${(service['duration_minutes'] as num).toInt()}',
                    ]),
                  if ('${service['kind']}' != 'service' && stock != null)
                    '${UiText.t(sheetContext, 'stok')} $stock',
                  if (service['sold_count'] is num &&
                      (service['sold_count'] as num) > 0)
                    '${service['sold_count']} ${UiText.t(sheetContext, 'terjual')}',
                ].join(' · '),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (closed) ...[
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context).unavailableNow,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (!widget.preview)
                FilledButton(
                  onPressed:
                      closed ||
                          (service['track_stock'] == true &&
                              stock != null &&
                              (_qty[service['service_id'] as int] ?? 0) >=
                                  stock)
                      ? null
                      : () {
                          final id = service['service_id'] as int;
                          setState(() => _qty[id] = (_qty[id] ?? 0) + 1);
                          _persistCart();
                          Navigator.of(sheetContext).pop();
                        },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.add_to_shopping_list, size: 18),
                      const SizedBox(width: 6),
                      Text(UiText.t(sheetContext, 'Tambah')),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        _t.cardColor,
        _t.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainer => surface;
  Color get surfaceContainerLow => surface;
  Color get surfaceContainerHigh => surface;
  Color get surfaceContainerHighest => Color.alphaBlend(
        _t.resources.controlFillColorDefault,
        surface,
      );
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);
