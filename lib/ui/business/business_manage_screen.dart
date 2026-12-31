import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../orders/business_catalog_screen.dart';
import '../orders/pos_screen.dart';
import 'staff_screen.dart';
import 'outlets_screen.dart';
import 'loyalty_screen.dart';
import 'analytics_screen.dart';
import 'stock_movements_screen.dart';
import 'booking_manage_screen.dart';
import 'finance_screen.dart';
import 'purchases_screen.dart';
import 'recipe_screen.dart';
import 'self_order_screen.dart';
import 'payroll_screen.dart';
import 'webhooks_screen.dart';
import 'auto_reply_screen.dart';
import 'events_screen.dart';
import 'stock_forecast_screen.dart';
import 'staff_shift_screen.dart';
import '../profile/business_location_screen.dart';
import '../widgets/app_network_image.dart';
import '../widgets/app_search_field.dart';
import '../widgets/type_glyph.dart';
import '../widgets/app_dialog.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Business workspace opened from the Akun tab. Non-driver businesses manage
/// their products/services here; the gear in the app bar opens the full
/// profile/location settings.
class BusinessManageScreen extends StatefulWidget {
  const BusinessManageScreen({super.key, required this.accountId});

  final int accountId;

  @override
  State<BusinessManageScreen> createState() => _BusinessManageScreenState();
}

class _BusinessManageScreenState extends State<BusinessManageScreen> {
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _outlets = [];
  final Map<int, TextEditingController> _stockControllers = {};
  final TextEditingController _filterController = TextEditingController();
  final FocusNode _filterFocus = FocusNode();
  String _query = '';
  bool _searching = false;
  bool _loading = true;
  String _kindFilter = 'all';
  String _statusFilter = 'all';
  String _categoryFilter = 'all';
  String _sort = 'newest';

  String get _currency => '${_account?['currency_code'] ?? 'IDR'}';

  @override
  void dispose() {
    for (final controller in _stockControllers.values) {
      controller.dispose();
    }
    _filterController.dispose();
    _filterFocus.dispose();
    super.dispose();
  }

  num _priceOf(Map<String, dynamic> service) {
    final price = service['price'] as num? ?? 0;
    final discount = service['discount_price'] as num?;
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  static List<int> _dayList(Object? raw) {
    return [
      for (final part in '${raw ?? ''}'.split(','))
        if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
    ];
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
    final days = _dayList(service['available_days']);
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
    return values.toList()..sort();
  }

  List<Map<String, dynamic>> get _filteredServices {
    final query = _query.trim().toLowerCase();
    final list = _services.where((service) {
      final kind = '${service['kind'] ?? 'service'}';
      if (_kindFilter != 'all' && kind != _kindFilter) return false;
      if (_categoryFilter != 'all' &&
          '${service['category'] ?? ''}' != _categoryFilter) {
        return false;
      }
      final track = service['track_stock'] == true;
      final stock = (service['stock_quantity'] as num?)?.toInt() ?? 0;
      if (_statusFilter == 'out' && !(track && stock <= 0)) return false;
      if (_statusFilter == 'active' && service['is_active'] == false) {
        return false;
      }
      if (_statusFilter == 'open' &&
          (service['is_active'] == false || !_openNow(service))) {
        return false;
      }
      if (_statusFilter == 'closed' &&
          (service['is_active'] == false || _openNow(service))) {
        return false;
      }
      if (query.isEmpty) return true;
      return '${service['name'] ?? ''}'.toLowerCase().contains(query) ||
          '${service['description'] ?? ''}'.toLowerCase().contains(query) ||
          '${service['sku'] ?? ''}'.toLowerCase().contains(query) ||
          '${service['category'] ?? ''}'.toLowerCase().contains(query) ||
          kind.contains(query);
    }).toList();
    switch (_sort) {
      case 'cheapest':
        list.sort((a, b) => _priceOf(a).compareTo(_priceOf(b)));
      case 'name':
        list.sort(
          (a, b) => '${a['name'] ?? ''}'
              .toLowerCase()
              .compareTo('${b['name'] ?? ''}'.toLowerCase()),
        );
      default:
        list.sort(
          (a, b) => ((b['service_id'] as num?) ?? 0)
              .compareTo((a['service_id'] as num?) ?? 0),
        );
    }
    return list;
  }

  void _selectChip(String value) {
    setState(() {
      switch (value) {
        case 'product':
        case 'service':
          _kindFilter = value;
          _statusFilter = 'all';
        case 'active':
        case 'out':
        case 'open':
        case 'closed':
          _statusFilter = value;
          _kindFilter = 'all';
        default:
          _kindFilter = 'all';
          _statusFilter = 'all';
      }
    });
  }

  bool _chipSelected(String value) {
    if (value == 'all') {
      return _kindFilter == 'all' && _statusFilter == 'all';
    }
    if (value == 'product' || value == 'service') {
      return _kindFilter == value;
    }
    return _statusFilter == value;
  }

  void _clearFilters() {
    _filterController.clear();
    _filterFocus.unfocus();
    setState(() {
      _query = '';
      _searching = false;
      _kindFilter = 'all';
      _statusFilter = 'all';
      _categoryFilter = 'all';
    });
  }

  Widget _filterChip(
    _Scheme scheme, {
    required String label,
    required bool checked,
    required VoidCallback onTap,
  }) {
    final radius = BorderRadius.circular(17);
    return SizedBox(
      height: 34,
      child: ToggleButton(
        checked: checked,
        onChanged: (_) => onTap(),
      style: ToggleButtonThemeData(
        checkedButtonStyle: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9),
          ),
          backgroundColor: WidgetStatePropertyAll(scheme.primary),
          foregroundColor: WidgetStatePropertyAll(
            scheme.primary.basedOnLuminance(),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: radius),
          ),
        ),
        uncheckedButtonStyle: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9),
          ),
          backgroundColor: WidgetStatePropertyAll(
            Color.alphaBlend(
              scheme.theme.cardColor,
              scheme.theme.resources.solidBackgroundFillColorBase,
            ),
          ),
          foregroundColor: WidgetStatePropertyAll(scheme.onSurfaceVariant),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ),
      ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// Splits [text] into spans, highlighting every match of [query].
  static List<InlineSpan> _markSpans(
    String text,
    String query,
    TextStyle highlight,
  ) {
    final needle = query.trim();
    if (needle.isEmpty) return [TextSpan(text: text)];
    final lowerText = text.toLowerCase();
    final lowerNeedle = needle.toLowerCase();
    final spans = <InlineSpan>[];
    var index = 0;
    while (index < text.length) {
      final found = lowerText.indexOf(lowerNeedle, index);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        spans.add(TextSpan(text: text.substring(index, found)));
      }
      spans.add(
        TextSpan(
          text: text.substring(found, found + needle.length),
          style: highlight,
        ),
      );
      index = found + needle.length;
    }
    return spans.isEmpty ? [TextSpan(text: text)] : spans;
  }

  /// A short window around the first match so it is visible in the list.
  static String _markSnippet(
    String text,
    String query, {
    int before = 32,
    int after = 60,
  }) {
    final needle = query.trim();
    if (needle.isEmpty) return text;
    final at = text.toLowerCase().indexOf(needle.toLowerCase());
    if (at < 0) return text;
    final start = at - before < 0 ? 0 : at - before;
    final end = at + needle.length + after;
    final cut = text.substring(start, end > text.length ? text.length : end);
    return '${start > 0 ? '…' : ''}$cut${end < text.length ? '…' : ''}';
  }

  static bool _descriptionMatches(
    Map<String, dynamic> service,
    String query,
  ) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return false;
    final description = '${service['description'] ?? ''}'.trim();
    return description.toLowerCase().contains(needle);
  }

  TextEditingController _stockController(Map<String, dynamic> service) {
    final id = (service['service_id'] as num).toInt();
    return _stockControllers.putIfAbsent(
      id,
      () => TextEditingController(
        text: '${service['stock_quantity'] ?? 0}',
      ),
    );
  }

  Future<void> _updateStock(
    Map<String, dynamic> service,
    String value,
  ) async {
    final quantity = int.tryParse(value);
    if (quantity == null || quantity < 0) {
      _stockController(service).text = '${service['stock_quantity'] ?? 0}';
      return;
    }
    try {
      await context.read<AuthStore>().api.patch(
        'services/${service['service_id']}',
        {'track_stock': true, 'stock_quantity': quantity},
      );
      await _load();
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, error);
        _stockController(service).text = '${service['stock_quantity'] ?? 0}';
      }
    }
  }

  Widget _miniChip(String text, Color color, Color background) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _serviceMeta(
    AppLocalizations l10n,
    Map<String, dynamic> service,
    _Scheme scheme,
    String query,
  ) {
    final kind = '${service['kind'] ?? 'service'}';
    final unit = '${service['unit'] ?? ''}';
    final price = service['price'] as num? ?? 0;
    final discount = service['discount_price'] as num?;
    final hasDiscount = discount != null && discount > 0 && discount < price;
    final unitSuffix =
        kind != 'service' && unit.isNotEmpty ? ' / $unit' : '';
    final track = service['track_stock'] == true;
    final stock = (service['stock_quantity'] as num?)?.toInt() ?? 0;
    final stockMin = (service['stock_min'] as num?)?.toInt() ?? 0;
    final outOfStock = track && stock <= 0;
    final lowStock = track && stock > 0 && stockMin > 0 && stock <= stockMin;
    final active = service['is_active'] != false;
    final closed = !_openNow(service);
    final options = service['options'];
    final optionCount = options is List ? options.length : 0;
    final sold = (service['sold_count'] as num?)?.toInt() ?? 0;
    final days = _dayList(service['available_days']);
    final from = '${service['available_from'] ?? ''}'.trim();
    final to = '${service['available_to'] ?? ''}'.trim();
    final dayLabels = [
      UiText.t(context, 'Sen'),
      UiText.t(context, 'Sel'),
      UiText.t(context, 'Rab'),
      UiText.t(context, 'Kam'),
      UiText.t(context, 'Jum'),
      UiText.t(context, 'Sab'),
      UiText.t(context, 'Min'),
    ];
    final schedule = [
      if (days.isNotEmpty)
        days.map((day) => dayLabels[day - 1]).join(', '),
      if (from.isNotEmpty && to.isNotEmpty) '$from–$to',
    ].join(' · ');
    final amber = context.sekitar.warningStrong;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (hasDiscount) ...[
              Text(
                formatMoney(_currency, price),
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                '${formatMoney(_currency, hasDiscount ? discount : price)}'
                '$unitSuffix',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: hasDiscount ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        if ('${service['category'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${service['category']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        if (schedule.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              schedule,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        if (track ||
            hasDiscount ||
            !active ||
            closed ||
            optionCount > 0 ||
            sold > 0) ...[
          const SizedBox(height: 3),
          Wrap(
            spacing: 4,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hasDiscount)
                _miniChip(
                  '-${(((price - discount) / price) * 100).round()}%',
                  scheme.onPrimary,
                  scheme.primary,
                ),
              if (track && outOfStock)
                _miniChip(
                  l10n.catalogOutOfStock,
                  scheme.error,
                  scheme.error.withValues(alpha: 0.12),
                )
              else if (track && lowStock)
                _miniChip(
                  l10n.catalogLowStock(stock),
                  amber,
                  amber.withValues(alpha: 0.14),
                )
              else if (track)
                _miniChip(
                  '${l10n.stockLabel} · $stock',
                  scheme.onSurfaceVariant,
                  scheme.surfaceContainerHighest,
                ),
              if (!active)
                _miniChip(
                  l10n.inactive,
                  scheme.error,
                  scheme.error.withValues(alpha: 0.12),
                ),
              if (closed && active)
                _miniChip(
                  l10n.unavailableNow,
                  scheme.error,
                  scheme.error.withValues(alpha: 0.12),
                ),
              if (optionCount > 0)
                _miniChip(
                  '$optionCount × ${l10n.optionLabel}',
                  scheme.onSurfaceVariant,
                  scheme.surfaceContainerHighest,
                ),
              if (sold > 0)
                _miniChip(
                  l10n.soldCount(sold),
                  scheme.onSurfaceVariant,
                  scheme.surfaceContainerHighest,
                ),
            ],
          ),
        ],
        if ((service['min_order'] as num? ?? 1) > 1)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${l10n.minOrder}: ${service['min_order']}',
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
          ),
        if (_descriptionMatches(service, query))
          Text.rich(
            TextSpan(
              children: _markSpans(
                _markSnippet('${service['description'] ?? ''}', query),
                query,
                TextStyle(
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}'),
        api.get(
          'accounts/${widget.accountId}/services',
          query: {'include_inactive': '1'},
        ),
        api.get(
          'accounts/${widget.accountId}/outlets',
          accountId: '${widget.accountId}',
        ),
      ]);
      if (!mounted) return;
      final account = results[0] is Map ? results[0]['account'] : null;
      final services = results[1] is Map && results[1]['data'] is List
          ? (results[1]['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final outlets = results[2] is Map && (results[2] as Map)['data'] is List
          ? ((results[2] as Map)['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      for (final service in services) {
        _stockController(service).text = '${service['stock_quantity'] ?? 0}';
      }
      setState(() {
        _account = account is Map
            ? Map<String, dynamic>.from(account)
            : _account;
        _services = services;
        _outlets = outlets;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        showErrorSnack(context, error);
      }
    }
  }

  Future<void> _handleAppMenu(String value) async {
    if (value == 'export') {
      await _exportCsv();
    } else if (value == 'import') {
      await _importCsv();
    } else if (value == 'preview') {
      await _openPreview();
    } else if (value == 'template') {
      await _downloadCatalogTemplate();
    } else if (value == 'import_ai') {
      await _importFromPhotoAi();
    } else if (value == 'staff') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => StaffScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'outlets') {
      await Navigator.of(context)
          .push(
            FluentPageRoute<void>(
              builder: (_) => OutletsScreen(
                accountId: widget.accountId,
                accountName: '${_account?['display_name'] ?? ''}',
              ),
            ),
          )
          .then((_) => _load());
    } else if (value == 'loyalty') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => LoyaltyScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'analytics') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => AnalyticsScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'stock_movements') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => StockMovementsScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'booking') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => BookingManageScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'finance') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => FinanceScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'events') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ManageEventsScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'stock_forecast') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => StockForecastScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'auto_reply') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => AutoReplyScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'webhooks') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => WebhooksScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'payroll') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => PayrollScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'self_order') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => SelfOrderScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'purchases') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => PurchasesScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    } else if (value == 'shifts') {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => StaffShiftScreen(
            accountId: widget.accountId,
            accountName: '${_account?['display_name'] ?? ''}',
          ),
        ),
      );
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessLocationScreen(accountId: widget.accountId),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openRecipe(Map<String, dynamic> service) async {
    final id = service['service_id'];
    if (id is! int) return;
    await Navigator.of(context).push<void>(
      FluentPageRoute<void>(
        builder: (_) => RecipeScreen(
          accountId: widget.accountId,
          serviceId: id,
          serviceName: '${service['name'] ?? ''}',
        ),
      ),
    );
  }

  Future<void> _editService([
    Map<String, dynamic>? service,
    bool duplicate = false,
  ]) async {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final Map<String, dynamic>? payload;
    if (wide) {
      payload = await showAppDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _ServiceDialog(
            service: service,
            duplicate: duplicate,
            currency: _currency,
            outlets: _outlets,
          ),
        ),
      );
    } else {
      payload = await Navigator.of(context).push<Map<String, dynamic>>(
        FluentPageRoute<Map<String, dynamic>>(
          fullscreenDialog: true,
          builder: (_) => _ServiceDialog(
            service: service,
            duplicate: duplicate,
            currency: _currency,
            fullScreen: true,
            outlets: _outlets,
          ),
        ),
      );
    }
    if (payload == null || !mounted) return;
    final saved = payload;
    final again = saved['__again__'] == true;
    final body = Map<String, dynamic>.from(saved)..remove('__again__');
    final api = context.read<AuthStore>().api;
    try {
      if (service == null || duplicate) {
        await api.post('accounts/${widget.accountId}/services', body);
        await _load();
      } else {
        final response =
            await api.patch('services/${service['service_id']}', body);
        // Trust the server's fresh record when it is returned: the list and
        // the next edit dialog then always show what was really persisted.
        final stored = response['service'];
        final merged = stored is Map
            ? {...saved, ...Map<String, dynamic>.from(stored)}
            : saved;
        if (mounted) {
          setState(() {
            final index = _services.indexWhere(
              (item) => item['service_id'] == service['service_id'],
            );
            if (index >= 0) {
              _services[index] = {
                ..._services[index],
                ...merged,
              };
              _stockController(_services[index]).text =
                  '${merged['stock_quantity'] ?? 0}';
            }
          });
        }
      }
      if (mounted) {
        showAppToast(context, AppLocalizations.of(context).serviceSaved);
      }
      if (again && mounted) await _editService();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<bool> _confirmDelete(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.delete),
        content: Text('${service['name'] ?? ''}'),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              const SizedBox(width: 6),
              AppDangerButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.delete),
              ),
            ],
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _restoreService(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    try {
      await context.read<AuthStore>().api.patch(
        'services/${service['service_id']}',
        {'is_active': true},
      );
      await _load();
      if (mounted) {
        showAppToast(context, l10n.serviceSaved);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _performDelete(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    final id = service['service_id'];
    setState(() {
      _services.removeWhere((item) => item['service_id'] == id);
    });
    try {
      await context.read<AuthStore>().api.delete(
            'services/$id',
          );
      if (mounted) {
        final undo = await showAppDialog<bool>(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title: Text(l10n.serviceDeleted),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tutup')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.undo),
              ),
            ],
          ),
        );
        if (undo == true && mounted) await _restoreService(service);
      }
    } catch (error) {
      if (mounted) {
        await _load();
        showErrorSnack(context, error);
      }
    }
  }

  Future<void> _deleteService(Map<String, dynamic> service) async {
    if (await _confirmDelete(service) && mounted) {
      await _performDelete(service);
    }
  }

  static String _csvCell(Object? value) {
    final text = '${value ?? ''}';
    if (text.contains(',') || text.contains('"') || text.contains('\n')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  static List<String> _csvRow(String line) {
    final cells = <String>[];
    final buffer = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (quoted && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (char == ',' && !quoted) {
        cells.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    cells.add(buffer.toString());
    return cells;
  }

  Future<void> _exportCsv() async {
    final l10n = AppLocalizations.of(context);
    final rows = <List<Object?>>[
      [
        'name',
        'kind',
        'unit',
        'price',
        'discount_price',
        'stock_quantity',
        'stock_min',
        'min_order',
        'is_active',
        'category',
        'sku',
        'weight_grams',
      ],
      for (final service in _services)
        [
          service['name'],
          service['kind'] ?? 'product',
          service['unit'] ?? '',
          service['price'] ?? 0,
          service['discount_price'] ?? '',
          service['stock_quantity'] ?? '',
          service['stock_min'] ?? '',
          service['min_order'] ?? 1,
          service['is_active'] != false,
          service['category'] ?? '',
          service['sku'] ?? '',
          service['weight_grams'] ?? '',
        ],
    ];
    final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\n');
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/catalog-${widget.accountId}.csv');
      await file.writeAsString(csv);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: '${l10n.businessServices} CSV',
      );
      if (mounted) {
        showAppToast(context, l10n.catalogExported);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<Map<String, dynamic>> _parseCsv(String text) {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];
    var header = _csvRow(lines.first)
        .map((cell) => cell.trim().toLowerCase())
        .toList();
    var hasHeader = header.contains('name');
    if (!hasHeader) {
      header = const [
        'name',
        'price',
        'kind',
        'unit',
        'stock_quantity',
        'discount_price',
        'min_order',
        'is_active',
        'category',
        'sku',
        'weight_grams',
      ];
    }
    final index = <String, int>{
      for (var i = 0; i < header.length; i++) header[i]: i,
    };
    final start = hasHeader ? 1 : 0;
    final parsed = <Map<String, dynamic>>[];
    for (var i = start; i < lines.length; i++) {
      final cells = _csvRow(lines[i]);
      String value(String key, int fallback) {
        final at = index[key];
        if (at != null && at < cells.length) return cells[at].trim();
        if (!hasHeader && fallback < cells.length) return cells[fallback].trim();
        return '';
      }

      final name = value('name', 0);
      final price = double.tryParse(
        value('price', 1).replaceAll(RegExp(r'[^0-9.]'), ''),
      );
      if (name.isEmpty || price == null || price < 0) continue;
      final kind = value('kind', 2).toLowerCase() == 'service'
          ? 'service'
          : 'product';
      final stock = int.tryParse(value('stock_quantity', 4));
      final discount = double.tryParse(
        value('discount_price', 5).replaceAll(RegExp(r'[^0-9.]'), ''),
      );
      parsed.add({
        'name': name,
        'kind': kind,
        'unit': kind == 'service' ? '' : value('unit', 3),
        'price': price,
        'discount_price':
            discount != null && discount > 0 && discount < price
                ? discount
                : null,
        'track_stock': kind == 'product' && stock != null,
        'stock_quantity': kind == 'product' && stock != null ? stock : null,
        'stock_min': int.tryParse(value('stock_min', 6)),
        'min_order': kind == 'service'
            ? 1
            : (int.tryParse(value('min_order', 6)) ?? 1),
        'is_active': value('is_active', 7).toLowerCase() != 'false',
        'category': value('category', 8).isEmpty
            ? null
            : value('category', 8),
        'sku': value('sku', 9).isEmpty ? null : value('sku', 9),
        'weight_grams': int.tryParse(value('weight_grams', 10)),
      });
    }
    return parsed;
  }

  Future<void> _openPreview() async {
    final name = '${_account?['display_name'] ?? ''}';
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessCatalogScreen(
          accountId: widget.accountId,
          initialName: name,
          preview: true,
        ),
      ),
    );
  }

  Future<void> _downloadCatalogTemplate() async {
    final csv = [
      'name,price,kind,unit,stock_quantity,discount_price,min_order,is_active,category,sku,weight_grams',
      'Kopi Susu,18000,product,gelas,50,,1,true,Minuman,KOPI-01,250',
      'Servis AC,75000,service,,, ,1,true,Jasa,AC-01,',
    ].join('\n');
    try {
      await Share.shareXFiles(
        [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(csv)),
            mimeType: 'text/csv',
            name: 'template-katalog.csv',
          ),
        ],
        subject: 'Template Katalog CSV',
      );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Template katalog diunduh.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _importFromPhotoAi() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1600,
    );
    if (picked == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final api = context.read<AuthStore>().api;
      final media = await api.uploadFile(
        'media',
        filePath: picked.path,
        purpose: 'service',
      );
      final mediaId = media['media_id'] ??
          (media['media'] is Map ? (media['media'] as Map)['media_id'] : null);
      if (mediaId is! num) {
        throw Exception(UiText.t(context, 'Upload gagal.'));
      }
      final data = await api.post(
        'accounts/${widget.accountId}/services/import-ai',
        {'media_id': mediaId.toInt()},
        '${widget.accountId}',
      );
      if (!mounted) return;
      final raw = data['item'];
      if (raw is! Map) {
        showErrorSnack(
          context,
          UiText.t(context, 'AI belum dapat membaca produk dari foto. Isi manual atau coba foto lain.'),
        );
        return;
      }
      final item = Map<String, dynamic>.from(raw);
      final nameController = TextEditingController(text: '${item['name'] ?? ''}');
      final priceController = TextEditingController(
        text: '${item['price'] ?? 0}',
      );
      final descriptionController = TextEditingController(
        text: '${item['description'] ?? ''}',
      );
      final categoryController = TextEditingController(
        text: '${item['category'] ?? ''}',
      );
      final saved = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Produk dari foto')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  UiText.t(dialogContext, 'Foto produk berhasil dibaca. Periksa lalu simpan.'),
                  style: const TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                _labeledField(
                  dialogContext,
                  label: AppLocalizations.of(dialogContext).serviceName,
                  controller: nameController,
                ),
                const SizedBox(height: 8),
                _labeledField(
                  dialogContext,
                  label: AppLocalizations.of(dialogContext).servicePrice,
                  controller: priceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 8),
                _labeledField(
                  dialogContext,
                  label: AppLocalizations.of(dialogContext).catalogCategory,
                  controller: categoryController,
                ),
                const SizedBox(height: 8),
                _labeledField(
                  dialogContext,
                  label:
                      AppLocalizations.of(dialogContext).serviceDescription,
                  controller: descriptionController,
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan produk')),
            ),
          ],
        ),
      );
      final body = {
        'name': nameController.text.trim(),
        'price': double.tryParse(
              priceController.text.replaceAll(RegExp(r'[^0-9.]'), ''),
            ) ??
            0,
        'description': descriptionController.text.trim(),
        'category': categoryController.text.trim(),
        'kind': '${item['kind'] ?? 'product'}',
        'unit': '${item['kind'] == 'service' ? '' : (item['unit'] ?? 'pcs')}',
        'image_media_id': mediaId.toInt(),
        'is_active': true,
      };
      nameController.dispose();
      priceController.dispose();
      descriptionController.dispose();
      categoryController.dispose();
      if (saved != true || !mounted || '${body['name']}'.isEmpty) return;
      await api.post(
        'accounts/${widget.accountId}/services',
        body,
        '${widget.accountId}',
      );
      await _load();
      if (mounted) {
        showAppToast(context, AppLocalizations.of(context).serviceSaved);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _importCsv() async {
    final l10n = AppLocalizations.of(context);
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    try {
      final bytes = file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw const FormatException('empty');
      final rows = _parseCsv(utf8.decode(bytes, allowMalformed: true));
      if (rows.isEmpty) {
        if (mounted) {
          showAppToast(context, l10n.catalogImportError, error: true);
        }
        return;
      }
      final api = context.read<AuthStore>().api;
      var imported = 0;
      for (final row in rows) {
        await api.post('accounts/${widget.accountId}/services', row);
        imported++;
      }
      await _load();
      if (mounted) {
        showAppToast(context, l10n.catalogImportDone(imported));
      }
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Widget _filterBar(
    AppLocalizations l10n,
    _Scheme scheme,
  ) {
    final total = _services.length;
    final activeCount =
        _services.where((item) => item['is_active'] != false).length;
    final closedCount = _services
        .where((item) => item['is_active'] != false && !_openNow(item))
        .length;
    final items = <({String value, String label})>[
      (value: 'all', label: l10n.catalogAll),
      (value: 'product', label: l10n.serviceProduct),
      (value: 'service', label: l10n.serviceService),
      (value: 'active', label: l10n.catalogActive),
      (value: 'open', label: l10n.openTime),
      (value: 'closed', label: l10n.closeTime),
      (value: 'out', label: l10n.catalogOutOfStock),
    ];
    final sortLabel = switch (_sort) {
      'cheapest' => l10n.catalogSortCheapest,
      'name' => l10n.catalogSortName,
      _ => l10n.catalogSortNewest,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 12, end: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.catalogSummary(total, activeCount, closedCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: l10n.catalogSort,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    final value = await _showActionMenu<String>(
                      context,
                      [
                        for (final entry in <({String value, String label})>[
                          (value: 'newest', label: l10n.catalogSortNewest),
                          (value: 'cheapest', label: l10n.catalogSortCheapest),
                          (value: 'name', label: l10n.catalogSortName),
                        ])
                          (
                            value: entry.value,
                            child: Row(
                              children: [
                                Icon(
                                  _sort == entry.value
                                      ? FluentIcons.check_mark
                                      : FluentIcons.sort,
                                  size: 17,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Text(entry.label),
                              ],
                            ),
                          ),
                      ],
                      title: l10n.catalogSort,
                      icon: FluentIcons.sort,
                    );
                    if (value != null && mounted) {
                      setState(() => _sort = value);
                    }
                  },
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.theme.cardColor,
                        scheme.theme.resources.solidBackgroundFillColorBase,
                      ),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FluentIcons.sort,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          sortLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                _filterChip(
                  scheme,
                  label: items[i].label,
                  checked: _chipSelected(items[i].value),
                  onTap: () => _selectChip(items[i].value),
                ),
              ],
            ],
          ),
        ),
        if (_categories.isNotEmpty) ...[
          const SizedBox(height: 5),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _filterChip(
                  scheme,
                  label: l10n.catalogAllCategories,
                  checked: _categoryFilter == 'all',
                  onTap: () => setState(() => _categoryFilter = 'all'),
                ),
                for (final value in _categories) ...[
                  const SizedBox(width: 5),
                  _filterChip(
                    scheme,
                    label: value,
                    checked: _categoryFilter == value,
                    onTap: () => setState(() => _categoryFilter = value),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 3),
      ],
    );
  }

  Widget _thumb(
    Map<String, dynamic> service,
    _Scheme scheme, {
    double size = 50,
  }) {
    final imageId = service['image_media_id'];
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: imageId is int
          ? AppNetworkImage(
              url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
              headers: {
                'Authorization':
                    'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
              },
              width: size,
              height: size,
              fit: BoxFit.cover,
              lowQuality: true,
              thumbnailWidth: 120,
            )
          : Container(
              width: size,
              height: size,
              color: scheme.primary.withValues(alpha: 0.10),
              child: Icon(
                '${service['kind']}' == 'product'
                    ? FluentIcons.package
                    : FluentIcons.toolbox,
                size: size * 0.44,
                color: scheme.primary,
              ),
            ),
    );
  }

  Widget _rowMenu(
    AppLocalizations l10n,
    Map<String, dynamic> service,
  ) {
    return Tooltip(
      message: UiText.t(context, 'Opsi'),
      child: SizedBox(
        width: 34,
        height: 34,
        child: IconButton(
        iconButtonMode: IconButtonMode.small,
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        icon: const Icon(FluentIcons.more_vertical, size: 18),
        onPressed: () async {
          final value = await _showActionMenu<String>(
            context,
            [
              for (final entry in <({String value, IconData icon, String label})>[
                (
                  value: 'edit',
                  icon: FluentIcons.edit,
                  label: l10n.editService
                ),
                if ('${service['kind']}' != 'ride')
                  (
                    value: 'recipe',
                    icon: FluentIcons.receipt_check,
                    label: UiText.t(context, 'Resep & HPP')
                  ),
                (
                  value: 'duplicate',
                  icon: FluentIcons.copy,
                  label: l10n.catalogDuplicate
                ),
                (
                  value: 'delete',
                  icon: FluentIcons.delete,
                  label: l10n.delete
                ),
              ])
                (
                  value: entry.value,
                  child: Row(
                    children: [
                      Icon(entry.icon, size: 18),
                      const SizedBox(width: 8),
                      Text(entry.label),
                    ],
                  ),
                ),
            ],
            title: '${service['name'] ?? ''}',
            subtitle: [
              '${service['kind']}' == 'product'
                  ? l10n.serviceProduct
                  : l10n.serviceService,
              if ('${service['category'] ?? ''}'.trim().isNotEmpty)
                '${service['category']}'.trim(),
            ].join(' · '),
            icon: '${service['kind']}' == 'product'
                ? FluentIcons.package
                : FluentIcons.toolbox,
            destructiveValue: 'delete',
          );
          if (value == null) return;
          if (value == 'edit') {
            _editService(service);
          } else if (value == 'recipe') {
            _openRecipe(service);
          } else if (value == 'duplicate') {
            _editService(service, true);
          } else if (value == 'delete') {
            _deleteService(service);
          }
        },
      ),
      ),
    );
  }

  Widget _dismissible(
    AppLocalizations l10n,
    _Scheme scheme,
    Map<String, dynamic> service,
    Widget child,
  ) {
    return child;
  }

  Widget _emptyState(AppLocalizations l10n, _Scheme scheme) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              scheme.theme.cardColor,
              scheme.theme.resources.solidBackgroundFillColorBase,
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.12),
                    scheme.theme.resources.solidBackgroundFillColorBase,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FluentIcons.package,
                  size: 22,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.emptyServices,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                l10n.catalogEmptyHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 34,
                child: FilledButton(
                  onPressed: () => _editService(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.add, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        l10n.addService,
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
          ),
        ),
      ),
    );
  }

  Widget _serviceCard(
    AppLocalizations l10n,
    _Scheme scheme,
    Map<String, dynamic> service,
  ) {
    return _dismissible(
      l10n,
      scheme,
      service,
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            scheme.theme.cardColor,
            scheme.theme.resources.solidBackgroundFillColorBase,
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _editService(service),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _thumb(service, scheme, size: 44),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: _markSpans(
                            '${service['name'] ?? ''}',
                            _query,
                            TextStyle(
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _rowMenu(l10n, service),
                  ],
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _serviceMeta(l10n, service, scheme, _query),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    AppLocalizations l10n,
    _Scheme scheme,
    List<Map<String, dynamic>> services,
    bool wide,
  ) {
    if (_services.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [_emptyState(l10n, scheme)],
      );
    }
    if (services.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.theme.cardColor,
                    scheme.theme.resources.solidBackgroundFillColorBase,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.12),
                          scheme.theme.resources
                              .solidBackgroundFillColorBase,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        FluentIcons.filter,
                        size: 20,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      l10n.catalogNoMatch,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 34,
                      child: OutlinedButton(
                        onPressed: _clearFilters,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.clear, size: 14),
                            const SizedBox(width: 5),
                            Text(
                              l10n.catalogClearFilter,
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
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (wide) {
      return MasonryGridView.count(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 72),
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        itemCount: services.length,
        itemBuilder: (_, index) =>
            _serviceCard(l10n, scheme, services[index]),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 72),
      children: [
        for (final service in services)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _serviceRow(l10n, scheme, service),
          ),
      ],
    );
  }

  Widget _serviceRow(
    AppLocalizations l10n,
    _Scheme scheme,
    Map<String, dynamic> service,
  ) {
    final track = service['track_stock'] == true;
    return _dismissible(
      l10n,
      scheme,
      service,
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            scheme.theme.cardColor,
            scheme.theme.resources.solidBackgroundFillColorBase,
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _editService(service),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 10,
            top: 8,
            bottom: 8,
            end: 2,
          ),
          child: Row(
            children: [
              _thumb(service, scheme),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: _markSpans(
                          '${service['name'] ?? ''}',
                          _query,
                          TextStyle(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _serviceMeta(l10n, service, scheme, _query),
                  ],
                ),
              ),
              if (track)
                SizedBox(
                  width: 76,
                  child: _labeledField(
                    context,
                    label: l10n.stockLabel,
                    controller: _stockController(service),
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                    onSubmitted: (value) => _updateStock(service, value),
                  ),
                ),
              Icon(
                FluentIcons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              _rowMenu(l10n, service),
            ],
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    final name = '${_account?['display_name'] ?? ''}';
    final typeCode = '${_account?['type_code'] ?? ''}';
    final isDriver =
        typeCode.startsWith('driver_') || typeCode == 'courier';
    final services = _filteredServices;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return AppScaffold(
      resizeToAvoidBottomInset: false,
      appBar: _searching
          ? null
          : AppBar(
              leading: businessBackButton(context),
              title: Text(
                name.isEmpty ? l10n.sectionAccount : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                Tooltip(
                  message: UiText.t(context, 'Muat ulang'),
                  child: IconButton(
                    icon: const Icon(FluentIcons.refresh),
                    onPressed: _load,
                  ),
                ),
                if (!isDriver)
                  Tooltip(
                    message: l10n.catalogExportCsv,
                    child: IconButton(
                      icon: const Icon(FluentIcons.more_vertical),
                      onPressed: () async {
                        final value = await _showActionMenu<String>(
                          context,
                          [
                            for (final entry in <({
                              String value,
                              IconData icon,
                              String label
                            })>[
                              (
                                value: 'export',
                                icon: FluentIcons.upload,
                                label: l10n.catalogExportCsv
                              ),
                              (
                                value: 'import',
                                icon: FluentIcons.download,
                                label: l10n.catalogImportCsv
                              ),
                              (
                                value: 'preview',
                                icon: FluentIcons.view,
                                label: l10n.catalogPreviewAction
                              ),
                              (
                                value: 'template',
                                icon: FluentIcons.document,
                                label: UiText.t(context, 'Template CSV')
                              ),
                              (
                                value: 'import_ai',
                                icon: FluentIcons.starburst,
                                label: UiText.t(context, 'Impor dari foto (AI)')
                              ),
                              (
                                value: 'staff',
                                icon: FluentIcons.group,
                                label: UiText.t(context, 'Anggota & staf')
                              ),
                              (
                                value: 'outlets',
                                icon: FluentIcons.shop,
                                label: UiText.t(context, 'Outlet')
                              ),
                              (
                                value: 'loyalty',
                                icon: FluentIcons.favorite_star,
                                label: UiText.t(context, 'Loyalty pelanggan')
                              ),
                              (
                                value: 'analytics',
                                icon: FluentIcons.chart,
                                label: UiText.t(context, 'Analitik bisnis')
                              ),
                              (
                                value: 'stock_movements',
                                icon: FluentIcons.sort,
                                label: UiText.t(context, 'Mutasi stok')
                              ),
                              (
                                value: 'booking',
                                icon: FluentIcons.event_accepted,
                                label: UiText.t(context, 'Booking')
                              ),
                              (
                                value: 'finance',
                                icon: FluentIcons.money,
                                label: UiText.t(context, 'Keuangan')
                              ),
                              (
                                value: 'events',
                                icon: FluentIcons.event,
                                label: UiText.t(context, 'Event & tiket')
                              ),
                              (
                                value: 'stock_forecast',
                                icon: FluentIcons.trending12,
                                label: UiText.t(context, 'Prakiraan stok')
                              ),
                              (
                                value: 'auto_reply',
                                icon: FluentIcons.reply,
                                label: UiText.t(context, 'Balasan otomatis')
                              ),
                              (
                                value: 'webhooks',
                                icon: FluentIcons.link,
                                label: UiText.t(context, 'Integrasi & webhook')
                              ),
                              (
                                value: 'payroll',
                                icon: FluentIcons.money,
                                label: UiText.t(context, 'Payroll & absensi')
                              ),
                              (
                                value: 'self_order',
                                icon: FluentIcons.q_r_code,
                                label: UiText.t(context, 'Self-order QR & KDS')
                              ),
                              (
                                value: 'purchases',
                                icon: FluentIcons.package,
                                label: UiText.t(context,
                                    'Supplier & pembelian')
                              ),
                              (
                                value: 'shifts',
                                icon: FluentIcons.clock,
                                label: UiText.t(context, 'Absensi & shift')
                              ),
                            ])
                              (
                                value: entry.value,
                                child: Row(
                                  children: [
                                    Icon(entry.icon, size: 18),
                                    const SizedBox(width: 8),
                                    Text(entry.label),
                                  ],
                                ),
                              ),
                          ],
                          title: name.isEmpty ? null : name,
                          subtitle:
                              '${_account?['handle'] ?? ''}'.isEmpty
                                  ? null
                                  : '@${_account?['handle']}',
                          typeCode: typeCode,
                        );
                        if (value == null || !mounted) return;
                        await _handleAppMenu(value);
                      },
                    ),
                  ),
                if (!isDriver)
                  Tooltip(
                    message: UiText.t(context, 'Kasir'),
                    child: IconButton(
                      onPressed: _account == null
                          ? null
                          : () => Navigator.of(context).push(
                                FluentPageRoute<void>(
                                  builder: (_) => PosScreen(
                                    accountId: widget.accountId,
                                    account: _account!,
                                  ),
                                ),
                              ),
                      icon: const Icon(FluentIcons.calculator),
                    ),
                  ),
                if (!isDriver)
                  Tooltip(
                    message: l10n.catalogPreviewAction,
                    child: IconButton(
                      onPressed: _openPreview,
                      icon: const Icon(FluentIcons.view),
                    ),
                  ),
                Tooltip(
                  message: l10n.businessSettings,
                  child: IconButton(
                    onPressed: _openSettings,
                    icon: const Icon(FluentIcons.settings),
                  ),
                ),
              ],
            ),
      floatingActionButton: (_loading || isDriver || _services.isEmpty)
          ? null
          : SizedBox(
              height: 38,
              child: FilledButton(
                onPressed: () => _editService(),
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 12),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.add, size: 16),
                    const SizedBox(width: 5),
                    Text(
                      l10n.addService,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: isDriver
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(FluentIcons.info, size: 42, color: scheme.primary),
                    const SizedBox(height: 14),
                    Text(
                      l10n.driverNoCatalog,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 1100 : double.infinity,
                    ),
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
                            controller: _filterController,
                            focusNode: _filterFocus,
                            hint: '${l10n.businessServices}…',
                            onChanged: (value) =>
                                setState(() => _query = value),
                            onFocusChange: (focused) =>
                                setState(() => _searching = focused),
                            showClear: _query.isNotEmpty,
                            onClear: () {
                              _filterController.clear();
                              setState(() => _query = '');
                            },
                          ),
                        ),
                        if (!_loading && _services.isNotEmpty)
                          _filterBar(l10n, scheme),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: ProgressRing())
                      : Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: wide ? 1100 : double.infinity,
                            ),
                            child: _buildList(
                              l10n,
                              scheme,
                              services,
                              wide,
                            ),
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}

class _ServiceDialog extends StatefulWidget {
  const _ServiceDialog({
    this.service,
    this.duplicate = false,
    this.currency = 'IDR',
    this.fullScreen = false,
    this.outlets = const [],
  });

  final Map<String, dynamic>? service;
  final bool duplicate;
  final String currency;
  final bool fullScreen;
  final List<Map<String, dynamic>> outlets;

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  late final TextEditingController _name =
      TextEditingController(text: '${widget.service?['name'] ?? ''}');
  late final TextEditingController _price = TextEditingController(
    text: widget.service == null
        ? ''
        : _money(widget.service?['price'] as num? ?? 0),
  );
  late final TextEditingController _description = TextEditingController(
    text: '${widget.service?['description'] ?? ''}',
  );
  late final TextEditingController _unit =
      TextEditingController(text: '${widget.service?['unit'] ?? ''}');
  late final TextEditingController _category =
      TextEditingController(text: '${widget.service?['category'] ?? ''}');
  late final TextEditingController _sku =
      TextEditingController(text: '${widget.service?['sku'] ?? ''}');
  late final TextEditingController _weight = TextEditingController(
    text: widget.service?['weight_grams'] == null
        ? ''
        : '${widget.service?['weight_grams']}',
  );
  late String _kind = '${widget.service?['kind'] ?? 'product'}';
  late int? _outletId = (widget.service?['outlet_id'] as num?)?.toInt();
  late bool _trackStock = widget.service?['track_stock'] == true;
  late bool _active = widget.service?['is_active'] != false;
  late final TextEditingController _stock = TextEditingController(
    text: widget.service?['stock_quantity'] == null
        ? ''
        : '${widget.service?['stock_quantity']}',
  );
  late final TextEditingController _stockMin = TextEditingController(
    text: widget.service?['stock_min'] == null
        ? ''
        : '${widget.service?['stock_min']}',
  );
  late final TextEditingController _minOrder = TextEditingController(
    text: '${widget.service?['min_order'] ?? 1}',
  );
  late final TextEditingController _discount = TextEditingController(
    text: widget.service?['discount_price'] == null
        ? ''
        : _money(widget.service?['discount_price'] as num? ?? 0),
  );
  late final TextEditingController _duration = TextEditingController(
    text: widget.service?['duration_minutes'] == null
        ? ''
        : '${widget.service?['duration_minutes']}',
  );
  late Set<int> _days = {
    for (final part
        in '${widget.service?['available_days'] ?? ''}'.split(','))
      if (int.tryParse(part.trim()) != null)
        int.parse(part.trim()),
  };
  late _TimeOfDay? _from = _timeOf(widget.service?['available_from']);
  late _TimeOfDay? _to = _timeOf(widget.service?['available_to']);
  late final List<_OptionDraft> _options = [
    for (final raw in (widget.service?['options'] as List? ?? const []))
      if (raw is Map)
        _OptionDraft(
          group: '${raw['group_name'] ?? ''}',
          name: '${raw['name'] ?? ''}',
          delta: (raw['price_delta'] as num?) ?? 0,
        ),
  ];
  String? _scheduleError;
  late int? _imageMediaId = widget.service?['image_media_id'] as int?;
  bool _imageBusy = false;
  bool _dirty = false;
  bool _showErrors = false;
  String? _nameError;
  String? _priceError;
  String? _discountError;

  bool get _isIdr => widget.currency.toUpperCase() == 'IDR';
  bool get _isNew => widget.service == null || widget.duplicate;

  String _money(num value) {
    if (_isIdr) return NumberFormat.decimalPattern('id_ID').format(value);
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  double? _parseAmount(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9.,]'), '').trim();
    if (cleaned.isEmpty) return null;
    if (_isIdr) {
      return double.tryParse(cleaned.replaceAll('.', '').replaceAll(',', ''));
    }
    return double.tryParse(cleaned.replaceAll(',', '.'));
  }

  static _TimeOfDay? _timeOf(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.length < 4) return null;
    final parts = text.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = parts.length > 1
        ? int.tryParse(parts[1].substring(0, parts[1].length >= 2 ? 2 : 1))
        : 0;
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return _TimeOfDay(hour: hour, minute: minute);
  }

  static String _hhmm(_TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  num _deltaOf(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9.,]'), '').trim();
    if (cleaned.isEmpty) return 0;
    if (_isIdr) {
      return int.tryParse(cleaned.replaceAll('.', '').replaceAll(',', '')) ?? 0;
    }
    return double.tryParse(cleaned.replaceAll(',', '.')) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _name,
      _price,
      _discount,
      _description,
      _unit,
      _category,
      _sku,
      _weight,
      _stock,
      _stockMin,
      _minOrder,
      _duration,
    ]) {
      controller.addListener(_onChanged);
    }
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      _dirty = true;
      if (_showErrors) _validateErrors();
    });
  }

  void _validateErrors() {
    final l10n = AppLocalizations.of(context);
    final price = _parseAmount(_price.text);
    final discount = _parseAmount(_discount.text);
    _nameError =
        _name.text.trim().isEmpty ? l10n.catalogNameRequired : null;
    _priceError =
        price == null || price < 0 ? l10n.catalogPriceInvalid : null;
    _discountError = discount != null && discount > 0
        ? (price == null || discount >= price
            ? l10n.catalogDiscountTooHighShort
            : null)
        : null;
    _scheduleError = (_from == null) != (_to == null)
        ? l10n.availabilityHint
        : null;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    _unit.dispose();
    _category.dispose();
    _sku.dispose();
    _weight.dispose();
    _stock.dispose();
    _stockMin.dispose();
    _minOrder.dispose();
    _duration.dispose();
    _discount.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<bool?> _confirmDiscard() {
    final l10n = AppLocalizations.of(context);
    return showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.catalogDiscardTitle),
        content: Text(l10n.catalogDiscardBody),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              const SizedBox(width: 6),
              AppDangerButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.catalogDiscardConfirm),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _close() async {
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await _confirmDiscard();
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _pickTime(bool start) async {
    final picked = await _showTimePickerFluent(
      context,
      (start ? _from : _to) ??
          _TimeOfDay(hour: start ? 8 : 17, minute: 0),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _from = picked;
      } else {
        _to = picked;
      }
      _dirty = true;
      _scheduleError = null;
    });
  }

  Future<void> _pickImage() async {
    if (_imageBusy) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _imageBusy = true;
      _dirty = true;
    });
    try {
      final media = await context.read<AuthStore>().api.uploadBytes(
            'media',
            bytes: await picked.readAsBytes(),
            filename: picked.name,
            purpose: 'service',
          );
      final payload = media['media'];
      if (payload is Map && payload['media_id'] is int) {
        setState(() => _imageMediaId = payload['media_id'] as int);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  void _save({bool again = false}) {
    setState(() {
      _showErrors = true;
      _validateErrors();
    });
    if (_nameError != null ||
        _priceError != null ||
        _discountError != null ||
        _scheduleError != null) {
      return;
    }
    final price = _parseAmount(_price.text)!;
    final parsedDiscount = _parseAmount(_discount.text);
    final discount = parsedDiscount != null && parsedDiscount > 0
        ? parsedDiscount
        : null;
    _dirty = false;
    Navigator.of(context).pop({
      'name': _name.text.trim(),
      'price': price,
      'discount_price': discount,
      'kind': _kind,
      'description': _description.text.trim(),
      'category': _category.text.trim().isEmpty
          ? null
          : _category.text.trim(),
      'sku': _sku.text.trim().isEmpty ? null : _sku.text.trim(),
      'weight_grams': _kind == 'product'
          ? (int.tryParse(_weight.text) ?? 0) > 0
              ? int.tryParse(_weight.text)
              : null
          : null,
      'unit': _kind == 'service' ? '' : _unit.text.trim(),
      'track_stock': _kind == 'service' ? false : _trackStock,
      'stock_quantity': _kind != 'service' && _trackStock
          ? (int.tryParse(_stock.text) ?? 0)
          : null,
      'stock_min': _kind != 'service' && _trackStock
          ? (int.tryParse(_stockMin.text) ?? 0)
          : null,
      'min_order': _kind == 'service'
          ? 1
          : (int.tryParse(_minOrder.text) ?? 1),
      'duration_minutes': _kind == 'service'
          ? (int.tryParse(_duration.text) ?? 0)
          : null,
      'outlet_id': _outletId,
      'is_active': _active,
      'available_days':
          _days.isEmpty ? null : (_days.toList()..sort()).join(','),
      'available_from': _from == null ? null : _hhmm(_from!),
      'available_to': _to == null ? null : _hhmm(_to!),
      'options': [
        for (final option in _options)
          if (option.nameController.text.trim().isNotEmpty)
            {
              'group_name': option.groupController.text.trim(),
              'name': option.nameController.text.trim(),
              'price_delta': _deltaOf(option.deltaController.text),
              'is_active': option.active,
            },
      ],
      'image_media_id': _imageMediaId,
      if (again) '__again__': true,
    });
  }

  Widget _sectionTitle(String label, _Scheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 5),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: scheme.primary,
        ),
      ),
    );
  }

  Widget _sectionCard(_Scheme scheme, Widget child) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scheme.theme.cardColor,
          scheme.theme.resources.solidBackgroundFillColorBase,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: child,
    );
  }

  Widget _previewCard(AppLocalizations l10n, _Scheme scheme) {
    final name = _name.text.trim();
    final priceText = _price.text.trim();
    final price = _parseAmount(priceText) ?? 0;
    final discount = _parseAmount(_discount.text);
    final hasDiscount = discount != null && discount > 0 && discount < price;
    final shown = hasDiscount ? discount : price;
    final percent =
        hasDiscount ? (((price - discount) / price) * 100).round() : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scheme.theme.cardColor,
          scheme.theme.resources.solidBackgroundFillColorBase,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _imageMediaId == null
                ? Container(
                    width: 44,
                    height: 44,
                    color: scheme.primary.withValues(alpha: 0.10),
                    child: Icon(
                      _kind == 'product'
                          ? FluentIcons.package
                          : FluentIcons.toolbox,
                      size: 20,
                      color: scheme.primary,
                    ),
                  )
                : AppNetworkImage(
                    url: AppConfig.absoluteUrl(
                      '/api/v1/media/$_imageMediaId',
                    ),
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
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.catalogPreview.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  name.isEmpty ? l10n.catalogPreviewName : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: name.isEmpty
                        ? scheme.onSurfaceVariant
                        : scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    if (hasDiscount) ...[
                      Text(
                        formatMoney(widget.currency, price),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: scheme.onSurfaceVariant,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      priceText.isEmpty
                          ? '—'
                          : formatMoney(widget.currency, shown),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: hasDiscount ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    if (percent != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '-$percent%',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _availabilityFields(AppLocalizations l10n, _Scheme scheme) {
    final weekdays = <({int day, String label})>[
      (day: 1, label: UiText.t(context, 'Sen')),
      (day: 2, label: UiText.t(context, 'Sel')),
      (day: 3, label: UiText.t(context, 'Rab')),
      (day: 4, label: UiText.t(context, 'Kam')),
      (day: 5, label: UiText.t(context, 'Jum')),
      (day: 6, label: UiText.t(context, 'Sab')),
      (day: 7, label: UiText.t(context, 'Min')),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l10n.availability, scheme),
        Row(
          children: [
            for (var i = 0; i < weekdays.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Builder(
                  builder: (chipContext) {
                    final entry = weekdays[i];
                    final selected = _days.contains(entry.day);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        if (selected) {
                          _days.remove(entry.day);
                        } else {
                          _days.add(entry.day);
                        }
                        _dirty = true;
                      }),
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: selected
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected
                                ? scheme.primary
                                : scheme.outlineVariant,
                          ),
                        ),
                        child: Text(
                          entry.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? scheme.onPrimaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pickTime(true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.clock, size: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _from == null
                            ? l10n.openTime
                            : _from!.format(context),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pickTime(false),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.clock, size: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _to == null ? l10n.closeTime : _to!.format(context),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_from != null || _to != null)
              Tooltip(
                message: l10n.cancel,
                child: IconButton(
                  onPressed: () => setState(() {
                    _from = null;
                    _to = null;
                    _dirty = true;
                    _scheduleError = null;
                  }),
                  icon: const Icon(FluentIcons.cancel, size: 18),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            l10n.availabilityHint,
            style: TextStyle(
              fontSize: 10.5,
              color: _scheduleError != null
                  ? scheme.error
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _optionsFields(AppLocalizations l10n, _Scheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l10n.optionsTitle, scheme),
        for (var i = 0; i < _options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _labeledField(
                        context,
                        label: l10n.optionGroup,
                        controller: _options[i].groupController,
                        onChanged: (_) => _markDirty(),
                      ),
                    ),
                    Tooltip(
                      message: l10n.removeOption,
                      child: IconButton(
                        onPressed: () => setState(() {
                          _options.removeAt(i).dispose();
                          _dirty = true;
                        }),
                        icon: const Icon(FluentIcons.delete, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _labeledField(
                        context,
                        label: l10n.optionName,
                        controller: _options[i].nameController,
                        onChanged: (_) => _markDirty(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 118,
                      child: _labeledField(
                        context,
                        label: l10n.optionExtraShort,
                        controller: _options[i].deltaController,
                        keyboardType: TextInputType.numberWithOptions(
                            decimal: !_isIdr),
                        inputFormatters: _isIdr
                            ? [
                                FilteringTextInputFormatter.digitsOnly,
                                _ThousandsFormatter(),
                              ]
                            : [
                                FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.,]')),
                              ],
                        onChanged: (_) => _markDirty(),
                        suffixText: widget.currency.toUpperCase(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Button(
            onPressed: _options.length >= 20
                ? null
                : () => setState(() {
                      _options.add(_OptionDraft());
                      _dirty = true;
                    }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.add, size: 17),
                const SizedBox(width: 6),
                Text(
                  l10n.addOption,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _leftFields(AppLocalizations l10n, _Scheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionCard(
          scheme,
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionTitle(l10n.catalogSectionInfo, scheme),
              _labeledField(
                context,
                label: l10n.serviceName,
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                errorText: _nameError,
              ),
              const SizedBox(height: 7),
              Text(
                l10n.serviceKind,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              ComboBox<String>(
                value: _kind,
                isExpanded: true,
                items: [
                  ComboBoxItem<String>(
                    value: 'product',
                    child: Text(l10n.serviceProduct),
                  ),
                  ComboBoxItem<String>(
                    value: 'service',
                    child: Text(l10n.serviceService),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _kind = value;
                      _dirty = true;
                    });
                  }
                },
              ),
              if (widget.outlets.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  UiText.t(context, 'Outlet'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                ComboBox<int>(
                  value: _outletId ?? 0,
                  isExpanded: true,
                  items: [
                    ComboBoxItem<int>(
                      value: 0,
                      child: Text(UiText.t(context, 'Tanpa outlet')),
                    ),
                    for (final outlet in widget.outlets)
                      if (outlet['is_active'] != false)
                        ComboBoxItem<int>(
                          value: (outlet['outlet_id'] as num).toInt(),
                          child: Text(
                            '${outlet['name'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _outletId = value == null || value == 0 ? null : value;
                      _dirty = true;
                    });
                  },
                ),
              ],
              const SizedBox(height: 7),
              _labeledField(
                context,
                label: l10n.catalogCategory,
                controller: _category,
                hint: l10n.catalogCategoryHint,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 7),
              if (_kind != 'service')
                _labeledField(
                  context,
                  label: l10n.serviceUnit,
                  controller: _unit,
                ),
              if (_kind == 'service')
                _labeledField(
                  context,
                  label: l10n.serviceDuration,
                  controller: _duration,
                  keyboardType: TextInputType.number,
                ),
              const SizedBox(height: 7),
              _labeledField(
                context,
                label: l10n.serviceDescription,
                controller: _description,
                maxLines: 3,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _sectionCard(scheme, _availabilityFields(l10n, scheme)),
      ],
    );
  }

  Widget _priceField(AppLocalizations l10n) {
    return _labeledField(
      context,
      label: l10n.servicePrice,
      controller: _price,
      keyboardType: TextInputType.numberWithOptions(decimal: !_isIdr),
      inputFormatters: _isIdr
          ? [
              FilteringTextInputFormatter.digitsOnly,
              _ThousandsFormatter(),
            ]
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      suffixText: widget.currency.toUpperCase(),
      errorText: _priceError,
    );
  }

  Widget _discountField(AppLocalizations l10n) {
    return _labeledField(
      context,
      label: l10n.catalogDiscountShort,
      controller: _discount,
      keyboardType: TextInputType.numberWithOptions(decimal: !_isIdr),
      inputFormatters: _isIdr
          ? [
              FilteringTextInputFormatter.digitsOnly,
              _ThousandsFormatter(),
            ]
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      suffixText: widget.currency.toUpperCase(),
      errorText: _discountError,
    );
  }

  Widget _rightFields(AppLocalizations l10n, _Scheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionCard(
          scheme,
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionTitle(l10n.catalogSectionPricing, scheme),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _priceField(l10n)),
                  const SizedBox(width: 8),
                  Expanded(child: _discountField(l10n)),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.itemActive,
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: ToggleSwitch(
                  checked: _active,
                  onChanged: (value) => setState(() {
                    _active = value;
                    _dirty = true;
                  }),
                ),
                onPressed: () => setState(() {
                  _active = !_active;
                  _dirty = true;
                }),
              ),
              if (_kind != 'service')
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.enableStock,
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: ToggleSwitch(
                    checked: _trackStock,
                    onChanged: (value) => setState(() {
                      _trackStock = value;
                      _dirty = true;
                    }),
                  ),
                  onPressed: () => setState(() {
                    _trackStock = !_trackStock;
                    _dirty = true;
                  }),
                ),
              if (_kind != 'service' && _trackStock)
                Row(
                  children: [
                    Expanded(
                      child: _labeledField(
                        context,
                        label: l10n.stockQuantity,
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        suffixText: l10n.stockLabel,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _labeledField(
                        context,
                        label: l10n.stockMinimum,
                        controller: _stockMin,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
              if (_kind != 'service')
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: _labeledField(
                    context,
                    label: l10n.minOrder,
                    controller: _minOrder,
                    keyboardType: TextInputType.number,
                  ),
                ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: _labeledField(
                      context,
                      label: l10n.catalogSku,
                      controller: _sku,
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                  if (_kind == 'product') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: _labeledField(
                        context,
                        label: l10n.catalogWeight,
                        controller: _weight,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          scheme,
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionTitle(l10n.catalogSectionMedia, scheme),
              Row(
                children: [
                  Text(
                    l10n.serviceImage,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (_imageMediaId != null)
                    Tooltip(
                      message: l10n.removeImage,
                      child: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        onPressed: () => setState(() {
                          _imageMediaId = null;
                          _dirty = true;
                        }),
                        icon: const Icon(FluentIcons.delete, size: 18),
                      ),
                    ),
                  SizedBox(
                    height: 34,
                    child: Button(
                      onPressed: _imageBusy ? null : _pickImage,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 9),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_imageBusy)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          else
                            const Icon(FluentIcons.photo, size: 16),
                          const SizedBox(width: 5),
                          Text(
                            l10n.chooseImage,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_imageMediaId != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: AppNetworkImage(
                      url: AppConfig.absoluteUrl(
                        '/api/v1/media/$_imageMediaId',
                      ),
                      headers: {
                        'Authorization':
                            'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
                      },
                      width: double.infinity,
                      height: 150,
                      fit: BoxFit.cover,
                      lowQuality: true,
                      thumbnailWidth: 480,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _sectionCard(scheme, _optionsFields(l10n, scheme)),
      ],
    );
  }

  Widget _formFields(
    AppLocalizations l10n,
    _Scheme scheme, {
    bool twoColumn = false,
  }) {
    final preview = _previewCard(l10n, scheme);
    if (twoColumn) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          preview,
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _leftFields(l10n, scheme)),
              const SizedBox(width: 20),
              Expanded(child: _rightFields(l10n, scheme)),
            ],
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        preview,
        const SizedBox(height: 8),
        _leftFields(l10n, scheme),
        const SizedBox(height: 4),
        _rightFields(l10n, scheme),
      ],
    );
  }

  Widget _actions(AppLocalizations l10n, {bool compact = false}) {
    final cancel = OutlinedButton(
      onPressed: _close,
      child: Text(l10n.cancel),
    );
    final save = FilledButton(
      onPressed: _save,
      child: Text(l10n.save),
    );
    final saveAndAdd = OutlinedButton(
      onPressed: () => _save(again: true),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(FluentIcons.add_to, size: 18),
          const SizedBox(width: 6),
          Text(l10n.catalogSaveAndAdd),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: compact
          ? Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 112, child: cancel),
                  const SizedBox(width: 8),
                  if (_isNew) ...[
                    SizedBox(width: 208, child: saveAndAdd),
                    const SizedBox(width: 8),
                  ],
                  SizedBox(width: 112, child: save),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isNew)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Button(
                      onPressed: () => _save(again: true),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.add_to, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            l10n.catalogSaveAndAdd,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(child: cancel),
                    const SizedBox(width: 10),
                    Expanded(child: save),
                  ],
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final title = widget.duplicate
        ? l10n.catalogDuplicate
        : widget.service == null
            ? l10n.addService
            : l10n.editService;
    if (widget.fullScreen) {
      final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
      final fullWide = MediaQuery.sizeOf(context).width >= 700;
      return PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          final discard = await _confirmDiscard();
          if (discard == true && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: AppScaffold(
          // Keep the page and footer fixed when the keyboard opens; only the
          // scrollable content gets extra bottom room so inputs stay reachable.
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            leading: Tooltip(
              message: UiText.t(context, 'Tutup'),
              child: IconButton(
                onPressed: _close,
                icon: const Icon(FluentIcons.cancel),
              ),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    fullWide ? 12 : 16,
                    8,
                    fullWide ? 12 : 16,
                    24 + keyboardInset,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: fullWide ? 1000 : double.infinity,
                      ),
                      child: _formFields(
                        l10n,
                        scheme,
                        twoColumn: fullWide,
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(
                    top: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: keyboardInset),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: fullWide ? 1000 : double.infinity,
                        ),
                        child: _actions(l10n, compact: fullWide),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final screen = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // On tablets keep the window centred and unaffected by the keyboard; the
    // dialog must not be pushed up or resized when the keyboard appears.
    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          final discard = await _confirmDiscard();
          if (discard == true && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: ContentDialog(
          constraints: appDialogConstraints(
            context,
            maxWidthOverride: wide
                ? math.min(760.0, screen.width - 48)
                : null,
          ),
          style: appDialogThemeData(context),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: FluentTheme.of(context)
                              .resources
                              .textFillColorPrimary,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: UiText.t(context, 'Tutup'),
                      child: IconButton(
                        onPressed: _close,
                        icon: const Icon(FluentIcons.cancel, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: _formFields(
                    l10n,
                    scheme,
                    twoColumn: wide,
                  ),
                ),
              ),
              const Divider(),
              Padding(
                padding: EdgeInsets.only(bottom: keyboard),
                child: _actions(l10n, compact: wide),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThousandsFormatter extends TextInputFormatter {
  static final NumberFormat _format = NumberFormat.decimalPattern('id_ID');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final number = int.tryParse(digits);
    if (number == null) return oldValue;
    final text = _format.format(number);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _OptionDraft {
  _OptionDraft({String group = '', String name = '', num delta = 0})
      : groupController = TextEditingController(text: group),
        nameController = TextEditingController(text: name),
        deltaController = TextEditingController(
          text: delta > 0 ? delta.toStringAsFixed(0) : '',
        );

  final TextEditingController groupController;
  final TextEditingController nameController;
  final TextEditingController deltaController;
  bool active = true;

  void dispose() {
    groupController.dispose();
    nameController.dispose();
    deltaController.dispose();
  }
}

Widget _labeledField(
  BuildContext context, {
  required String label,
  TextEditingController? controller,
  String? hint,
  String? errorText,
  String? suffixText,
  int maxLines = 1,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
  ValueChanged<String>? onChanged,
  ValueChanged<String>? onSubmitted,
  TextAlign textAlign = TextAlign.start,
  TextStyle? style,
  TextCapitalization textCapitalization = TextCapitalization.none,
}) {
  final scheme = _Scheme(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      TextBox(
        controller: controller,
        placeholder: hint,
        maxLines: maxLines,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textAlign: textAlign,
        style: style ?? const TextStyle(fontSize: 13.5),
        textCapitalization: textCapitalization,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        suffix: suffixText == null
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text(
                  suffixText,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
      ),
      if (errorText != null) ...[
        const SizedBox(height: 4),
        Text(
          errorText,
          style: TextStyle(fontSize: 11, color: scheme.error),
        ),
      ],
    ],
  );
}

Future<T?> _showActionMenu<T>(
  BuildContext context,
  List<({T value, Widget child})> items, {
  String? title,
  String? subtitle,
  IconData? icon,
  String? typeCode,
  T? destructiveValue,
}) {
  final media = MediaQuery.sizeOf(context);
  final danger = context.sekitar.danger;
  return showAppSheet<T>(
    context: context,
    isScrollControlled: true,
    maxWidth: 520,
    builder: (sheetContext) {
      final theme = FluentTheme.of(sheetContext);
      final accent = theme.accentColor.normal;
      final muted = theme.resources.textFillColorSecondary;
      final cardColor = Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
      final borderColor = theme.resources.dividerStrokeColorDefault;

      Widget tile(({T value, Widget child}) item) {
        final destructive = destructiveValue != null &&
            item.value == destructiveValue;
        final fg = destructive ? danger : theme.resources.textFillColorPrimary;
        return SizedBox(
          height: 42,
          child: Button(
            onPressed: () => Navigator.of(sheetContext).pop(item.value),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10),
              ),
              foregroundColor: WidgetStatePropertyAll(fg),
              backgroundColor: WidgetStatePropertyAll(
                destructive
                    ? Color.alphaBlend(
                        danger.withValues(alpha: 0.08),
                        cardColor,
                      )
                    : cardColor,
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: destructive
                        ? danger.withValues(alpha: 0.35)
                        : borderColor,
                  ),
                ),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconTheme.merge(
                  data: IconThemeData(color: fg, size: 18),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: fg),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    child: item.child,
                  ),
                ),
              ),
            ),
          ),
        );
      }

      Widget list() {
        return LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 380 && items.length > 1;
            if (!twoCol) {
              return Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    tile(items[i]),
                  ],
                ],
              );
            }
            final rows = <Widget>[];
            for (var i = 0; i < items.length; i += 2) {
              rows.add(
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i + 2 < items.length ? 6 : 0,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: tile(items[i])),
                      const SizedBox(width: 6),
                      Expanded(
                        child: i + 1 < items.length
                            ? tile(items[i + 1])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Column(children: rows);
          },
        );
      }

      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.height * 0.86),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                if (title != null && title.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: typeCode != null && typeCode.isNotEmpty
                                ? TypeGlyph(
                                    type: typeCode,
                                    size: 17,
                                    color: accent,
                                  )
                                : Icon(
                                    icon ?? FluentIcons.shop,
                                    size: 17,
                                    color: accent,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (subtitle != null &&
                                  subtitle.trim().isNotEmpty)
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.zero,
                    child: list(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _TimeOfDay {
  const _TimeOfDay({required this.hour, required this.minute});
  final int hour;
  final int minute;

  String format(BuildContext context) {
    final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    if (use24) {
      return '${hour.toString().padLeft(2, '0')}:'
          '${minute.toString().padLeft(2, '0')}';
    }
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final suffix = hour >= 12 ? 'PM' : 'AM';
    return '$h12:${minute.toString().padLeft(2, '0')} $suffix';
  }
}

Future<_TimeOfDay?> _showTimePickerFluent(
  BuildContext context,
  _TimeOfDay initial,
) {
  return showAppDialog<_TimeOfDay>(
    context: context,
    builder: (dialogContext) => ContentDialog(
      content: _TimePickerLauncher(initial: initial),
    ),
  );
}

class _TimePickerLauncher extends StatefulWidget {
  const _TimePickerLauncher({required this.initial});
  final _TimeOfDay initial;

  @override
  State<_TimePickerLauncher> createState() => _TimePickerLauncherState();
}

class _TimePickerLauncherState extends State<_TimePickerLauncher> {
  final GlobalKey<TimePickerState> _key = GlobalKey<TimePickerState>();
  late DateTime _selected = DateTime(
    2000,
    1,
    1,
    widget.initial.hour,
    widget.initial.minute,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _key.currentState?.open();
    });
  }

  @override
  Widget build(BuildContext context) {
    return TimePicker(
      key: _key,
      selected: _selected,
      hourFormat: HourFormat.HH,
      onChanged: (value) {
        setState(() => _selected = value);
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(
            _TimeOfDay(hour: value.hour, minute: value.minute),
          );
        }
      },
      onCancel: () {
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      },
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
