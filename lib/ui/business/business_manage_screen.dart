import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
import '../widgets/app_dialog.dart';
import '../theme.dart';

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
        borderRadius: BorderRadius.circular(6),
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
    ColorScheme scheme,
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

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusinessLocationScreen(accountId: widget.accountId),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openRecipe(Map<String, dynamic> service) async {
    final id = service['service_id'];
    if (id is! int) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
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
      payload = await showDialog<Map<String, dynamic>>(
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
        MaterialPageRoute<Map<String, dynamic>>(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).serviceSaved)),
        );
      }
      if (again && mounted) await _editService();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<bool> _confirmDelete(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.delete),
        content: Text('${service['name'] ?? ''}'),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.serviceSaved)),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.serviceDeleted),
            action: SnackBarAction(
              label: l10n.undo,
              onPressed: () => _restoreService(service),
            ),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.catalogExported)),
        );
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
      MaterialPageRoute<void>(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Template katalog diunduh.'))),
        );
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
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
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
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(dialogContext).serviceName,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(dialogContext).servicePrice,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: categoryController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(dialogContext).catalogCategory,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descriptionController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(dialogContext).serviceDescription,
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).serviceSaved)),
        );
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.catalogImportError)),
          );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.catalogImportDone(imported))),
        );
      }
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Widget _filterBar(
    AppLocalizations l10n,
    ColorScheme scheme,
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
          padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  l10n.catalogSummary(total, activeCount, closedCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                tooltip: l10n.catalogSort,
                initialValue: _sort,
                onSelected: (value) => setState(() => _sort = value),
                itemBuilder: (_) => [
                  for (final entry in <({String value, String label})>[
                    (value: 'newest', label: l10n.catalogSortNewest),
                    (value: 'cheapest', label: l10n.catalogSortCheapest),
                    (value: 'name', label: l10n.catalogSortName),
                  ])
                    PopupMenuItem<String>(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      value: entry.value,
                      child: Row(
                        children: [
                          Icon(
                            _sort == entry.value
                                ? Icons.check
                                : Icons.sort_outlined,
                            size: 17,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(entry.label),
                        ],
                      ),
                    ),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.swap_vert,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          sortLabel,
                          style: const TextStyle(
                            fontSize: 12,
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
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final item = items[index];
              return Center(
                child: FilterChip(
                  shape: const StadiumBorder(),
                  label: Text(item.label),
                  selected: _chipSelected(item.value),
                  onSelected: (_) => _selectChip(item.value),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  showCheckmark: false,
                ),
              );
            },
          ),
        ),
        if (_categories.isNotEmpty) ...[
          const SizedBox(height: 4),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: _categories.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final value =
                    index == 0 ? 'all' : _categories[index - 1];
                return Center(
                  child: FilterChip(
                    shape: const StadiumBorder(),
                    label: Text(
                      index == 0 ? l10n.catalogAllCategories : value,
                    ),
                    selected: _categoryFilter == value,
                    onSelected: (_) => setState(() {
                      _categoryFilter = value;
                    }),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    labelStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    showCheckmark: false,
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _thumb(
    Map<String, dynamic> service,
    ColorScheme scheme, {
    double size = 50,
  }) {
    final imageId = service['image_media_id'];
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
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
                    ? Icons.inventory_2_outlined
                    : Icons.handyman_outlined,
                size: size * 0.44,
                color: scheme.primary,
              ),
            ),
    );
  }

  PopupMenuButton<String> _rowMenu(
    AppLocalizations l10n,
    Map<String, dynamic> service,
  ) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      onSelected: (value) {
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
      itemBuilder: (_) => [
        for (final entry in <({String value, IconData icon, String label})>[
          (
            value: 'edit',
            icon: Icons.edit_outlined,
            label: l10n.editService
          ),
          if ('${service['kind']}' != 'ride')
            (
              value: 'recipe',
              icon: Icons.restaurant_menu_outlined,
              label: UiText.t(context, 'Resep & HPP')
            ),
          (
            value: 'duplicate',
            icon: Icons.copy_all_outlined,
            label: l10n.catalogDuplicate
          ),
          (
            value: 'delete',
            icon: Icons.delete_outline,
            label: l10n.delete
          ),
        ])
          PopupMenuItem(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
    );
  }

  Widget _dismissible(
    AppLocalizations l10n,
    ColorScheme scheme,
    Map<String, dynamic> service,
    Widget child,
  ) {
    return Dismissible(
      key: ValueKey('service-${service['service_id']}'),
      background: Container(
        color: scheme.primary.withValues(alpha: 0.12),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Icon(Icons.edit_outlined, color: scheme.primary),
      ),
      secondaryBackground: Container(
        color: scheme.error.withValues(alpha: 0.12),
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Icon(Icons.delete_outline, color: scheme.error),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _editService(service);
          return false;
        }
        return _confirmDelete(service);
      },
      onDismissed: (_) {
        final id = service['service_id'];
        setState(() {
          _services.removeWhere((item) => item['service_id'] == id);
        });
        _performDelete(service);
      },
      child: child,
    );
  }

  Widget _emptyState(AppLocalizations l10n, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 48, 28, 24),
      child: Column(
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 46,
            color: scheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.emptyServices,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.catalogEmptyHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _editService(),
            icon: const Icon(Icons.add, size: 18),
            label: Text(l10n.addService),
          ),
        ],
      ),
    );
  }

  Widget _serviceCard(
    AppLocalizations l10n,
    ColorScheme scheme,
    Map<String, dynamic> service,
  ) {
    return _dismissible(
      l10n,
      scheme,
      service,
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: InkWell(
          onTap: () => _editService(service),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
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
    ColorScheme scheme,
    List<Map<String, dynamic>> services,
    bool wide,
  ) {
    if (_services.isEmpty) {
      return ListView(children: [_emptyState(l10n, scheme)]);
    }
    if (services.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 44),
            child: Center(
              child: Text(
                l10n.catalogNoMatch,
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (wide) {
      return MasonryGridView.count(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        itemCount: services.length,
        itemBuilder: (_, index) =>
            _serviceCard(l10n, scheme, services[index]),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        for (final service in services) ...[
          _serviceRow(l10n, scheme, service),
          const Divider(height: 1),
        ],
      ],
    );
  }

  Widget _serviceRow(
    AppLocalizations l10n,
    ColorScheme scheme,
    Map<String, dynamic> service,
  ) {
    final track = service['track_stock'] == true;
    return _dismissible(
      l10n,
      scheme,
      service,
      InkWell(
        onTap: () => _editService(service),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 12,
            top: 10,
            bottom: 10,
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
                  width: 66,
                  child: TextField(
                    controller: _stockController(service),
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: l10n.stockLabel,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (value) => _updateStock(service, value),
                  ),
                ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              _rowMenu(l10n, service),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final name = '${_account?['display_name'] ?? ''}';
    final typeCode = '${_account?['type_code'] ?? ''}';
    final isDriver =
        typeCode.startsWith('driver_') || typeCode == 'courier';
    final services = _filteredServices;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: _searching
          ? null
          : AppBar(
              title: Text(name.isEmpty ? l10n.sectionAccount : name),
              actions: [
                if (!isDriver)
                  PopupMenuButton<String>(
                    tooltip: l10n.catalogExportCsv,
                    onSelected: (value) {
                      if (value == 'export') {
                        _exportCsv();
                      } else if (value == 'import') {
                        _importCsv();
                      } else if (value == 'preview') {
                        _openPreview();
                      } else if (value == 'template') {
                        _downloadCatalogTemplate();
                      } else if (value == 'import_ai') {
                        _importFromPhotoAi();
                      } else if (value == 'staff') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StaffScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'outlets') {
                        Navigator.of(context)
                            .push(
                              MaterialPageRoute<void>(
                                builder: (_) => OutletsScreen(
                                  accountId: widget.accountId,
                                  accountName: '${_account?['display_name'] ?? ''}',
                                ),
                              ),
                            )
                            .then((_) => _load());
                      } else if (value == 'loyalty') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LoyaltyScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'analytics') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => AnalyticsScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'stock_movements') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StockMovementsScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'booking') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => BookingManageScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'finance') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => FinanceScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'events') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ManageEventsScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'stock_forecast') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StockForecastScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'auto_reply') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => AutoReplyScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'webhooks') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => WebhooksScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'payroll') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PayrollScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'self_order') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SelfOrderScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'purchases') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PurchasesScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      } else if (value == 'shifts') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StaffShiftScreen(
                              accountId: widget.accountId,
                              accountName: '${_account?['display_name'] ?? ''}',
                            ),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'export',
                        child: Row(
                          children: [
                            const Icon(Icons.upload_file_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(l10n.catalogExportCsv),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'import',
                        child: Row(
                          children: [
                            const Icon(Icons.download_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(l10n.catalogImportCsv),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'preview',
                        child: Row(
                          children: [
                            const Icon(Icons.visibility_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(l10n.catalogPreviewAction),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'template',
                        child: Row(
                          children: [
                            const Icon(Icons.description_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Template CSV')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'import_ai',
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Impor dari foto (AI)')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        value: 'staff',
                        child: Row(
                          children: [
                            const Icon(Icons.group_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Anggota & staf')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'outlets',
                        child: Row(
                          children: [
                            const Icon(Icons.storefront_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Outlet')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'loyalty',
                        child: Row(
                          children: [
                            const Icon(Icons.loyalty_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Loyalty pelanggan')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'analytics',
                        child: Row(
                          children: [
                            const Icon(Icons.insights_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Analitik bisnis')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'stock_movements',
                        child: Row(
                          children: [
                            const Icon(Icons.swap_vert, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Mutasi stok')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'booking',
                        child: Row(
                          children: [
                            const Icon(Icons.event_available_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Booking')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'finance',
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Keuangan')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'events',
                        child: Row(
                          children: [
                            const Icon(Icons.event_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Event & tiket')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'stock_forecast',
                        child: Row(
                          children: [
                            const Icon(Icons.trending_down, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Prakiraan stok')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'auto_reply',
                        child: Row(
                          children: [
                            const Icon(Icons.quickreply_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Balasan otomatis')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'webhooks',
                        child: Row(
                          children: [
                            const Icon(Icons.webhook_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Integrasi & webhook')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'payroll',
                        child: Row(
                          children: [
                            const Icon(Icons.payments_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Payroll & absensi')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'self_order',
                        child: Row(
                          children: [
                            const Icon(Icons.qr_code_2, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Self-order QR & KDS')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'purchases',
                        child: Row(
                          children: [
                            const Icon(Icons.inventory_2_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Supplier & pembelian')),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        value: 'shifts',
                        child: Row(
                          children: [
                            const Icon(Icons.access_time_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(UiText.t(context, 'Absensi & shift')),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (!isDriver)
                  IconButton(
                    tooltip: UiText.t(context, 'Kasir'),
                    onPressed: _account == null
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PosScreen(
                                  accountId: widget.accountId,
                                  account: _account!,
                                ),
                              ),
                            ),
                    icon: const Icon(Icons.point_of_sale_outlined),
                  ),
                if (!isDriver)
                  IconButton(
                    tooltip: l10n.catalogPreviewAction,
                    onPressed: _openPreview,
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                IconButton(
                  tooltip: l10n.businessSettings,
                  onPressed: _openSettings,
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
      floatingActionButton: (_loading || isDriver)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _editService(),
              icon: const Icon(Icons.add),
              label: Text(l10n.addService),
            ),
      body: isDriver
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline, size: 42, color: scheme.primary),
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
                      maxWidth: wide ? 900 : double.infinity,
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
                      ? const Center(child: CircularProgressIndicator())
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: Center(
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
  late TimeOfDay? _from = _timeOf(widget.service?['available_from']);
  late TimeOfDay? _to = _timeOf(widget.service?['available_to']);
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

  static TimeOfDay? _timeOf(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.length < 4) return null;
    final parts = text.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = parts.length > 1
        ? int.tryParse(parts[1].substring(0, parts[1].length >= 2 ? 2 : 1))
        : 0;
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String _hhmm(TimeOfDay time) =>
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
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.catalogDiscardTitle),
        content: Text(l10n.catalogDiscardBody),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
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
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _from : _to) ??
          TimeOfDay(hour: start ? 8 : 17, minute: 0),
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

  Widget _sectionTitle(String label, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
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

  Widget _previewCard(AppLocalizations l10n, ColorScheme scheme) {
    final name = _name.text.trim();
    final priceText = _price.text.trim();
    final price = _parseAmount(priceText) ?? 0;
    final discount = _parseAmount(_discount.text);
    final hasDiscount = discount != null && discount > 0 && discount < price;
    final shown = hasDiscount ? discount : price;
    final percent =
        hasDiscount ? (((price - discount) / price) * 100).round() : null;
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: _imageMediaId == null
                ? Container(
                    width: 44,
                    height: 44,
                    color: scheme.primary.withValues(alpha: 0.10),
                    child: Icon(
                      _kind == 'product'
                          ? Icons.inventory_2_outlined
                          : Icons.handyman_outlined,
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
                          borderRadius: BorderRadius.circular(5),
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

  Widget _availabilityFields(AppLocalizations l10n, ColorScheme scheme) {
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
                    return Material(
                      color: selected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: selected
                              ? scheme.primary
                              : scheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => setState(() {
                          if (selected) {
                            _days.remove(entry.day);
                          } else {
                            _days.add(entry.day);
                          }
                          _dirty = true;
                        }),
                        child: SizedBox(
                          height: 44,
                          child: Center(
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
              child: OutlinedButton.icon(
                onPressed: () => _pickTime(true),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.schedule, size: 16),
                label: Text(
                  _from == null
                      ? l10n.openTime
                      : _from!.format(context),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickTime(false),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.schedule_outlined, size: 16),
                label: Text(
                  _to == null ? l10n.closeTime : _to!.format(context),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            if (_from != null || _to != null)
              IconButton(
                tooltip: l10n.cancel,
                constraints:
                    const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => setState(() {
                  _from = null;
                  _to = null;
                  _dirty = true;
                  _scheduleError = null;
                }),
                icon: const Icon(Icons.close, size: 18),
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

  Widget _optionsFields(AppLocalizations l10n, ColorScheme scheme) {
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
                      child: TextField(
                        controller: _options[i].groupController,
                        onChanged: (_) => _markDirty(),
                        decoration: InputDecoration(
                          labelText: l10n.optionGroup,
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.removeOption,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _options.removeAt(i).dispose();
                        _dirty = true;
                      }),
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _options[i].nameController,
                        onChanged: (_) => _markDirty(),
                        decoration: InputDecoration(
                          labelText: l10n.optionName,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 118,
                      child: TextField(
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
                        decoration: InputDecoration(
                          labelText: l10n.optionExtraShort,
                          suffixText: widget.currency.toUpperCase(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _options.length >= 20
                ? null
                : () => setState(() {
                      _options.add(_OptionDraft());
                      _dirty = true;
                    }),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            icon: const Icon(Icons.add, size: 17),
            label: Text(
              l10n.addOption,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _leftFields(AppLocalizations l10n, ColorScheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l10n.catalogSectionInfo, scheme),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l10n.serviceName,
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _kind,
          decoration: InputDecoration(labelText: l10n.serviceKind),
          items: [
            DropdownMenuItem(
              value: 'product',
              child: Text(l10n.serviceProduct),
            ),
            DropdownMenuItem(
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
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            initialValue: _outletId,
            isExpanded: true,
            decoration: InputDecoration(labelText: UiText.t(context, 'Outlet')),
            items: [
              DropdownMenuItem<int?>(
                value: null,
                child: Text(UiText.t(context, 'Tanpa outlet')),
              ),
              for (final outlet in widget.outlets)
                if (outlet['is_active'] != false)
                  DropdownMenuItem<int?>(
                    value: (outlet['outlet_id'] as num).toInt(),
                    child: Text(
                      '${outlet['name'] ?? ''}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
            ],
            onChanged: (value) {
              setState(() {
                _outletId = value;
                _dirty = true;
              });
            },
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _category,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: l10n.catalogCategory,
            hintText: l10n.catalogCategoryHint,
          ),
        ),
        const SizedBox(height: 8),
        if (_kind != 'service')
          TextField(
            controller: _unit,
            decoration: InputDecoration(labelText: l10n.serviceUnit),
          ),
        if (_kind == 'service')
          TextField(
            controller: _duration,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.serviceDuration),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _description,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.serviceDescription),
        ),
        const SizedBox(height: 4),
        _availabilityFields(l10n, scheme),
      ],
    );
  }

  Widget _priceField(AppLocalizations l10n) {
    return TextField(
      controller: _price,
      keyboardType: TextInputType.numberWithOptions(decimal: !_isIdr),
      inputFormatters: _isIdr
          ? [
              FilteringTextInputFormatter.digitsOnly,
              _ThousandsFormatter(),
            ]
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        labelText: l10n.servicePrice,
        suffixText: widget.currency.toUpperCase(),
        errorText: _priceError,
      ),
    );
  }

  Widget _discountField(AppLocalizations l10n) {
    return TextField(
      controller: _discount,
      keyboardType: TextInputType.numberWithOptions(decimal: !_isIdr),
      inputFormatters: _isIdr
          ? [
              FilteringTextInputFormatter.digitsOnly,
              _ThousandsFormatter(),
            ]
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        labelText: l10n.catalogDiscountShort,
        suffixText: widget.currency.toUpperCase(),
        errorText: _discountError,
      ),
    );
  }

  Widget _rightFields(AppLocalizations l10n, ColorScheme scheme) {
    return Column(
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _active,
          onChanged: (value) => setState(() {
            _active = value;
            _dirty = true;
          }),
          title: Text(
            l10n.itemActive,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (_kind != 'service')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _trackStock,
            onChanged: (value) => setState(() {
              _trackStock = value;
              _dirty = true;
            }),
            title: Text(
              l10n.enableStock,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        if (_kind != 'service' && _trackStock)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.stockQuantity,
                    suffixText: l10n.stockLabel,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _stockMin,
                  keyboardType: TextInputType.number,
                  decoration:
                      InputDecoration(labelText: l10n.stockMinimum),
                ),
              ),
            ],
          ),
        if (_kind != 'service')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _minOrder,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.minOrder),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _sku,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: l10n.catalogSku),
              ),
            ),
            if (_kind == 'product') ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _weight,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.catalogWeight),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        _sectionTitle(l10n.catalogSectionMedia, scheme),
        Row(
          children: [
            Text(
              l10n.serviceImage,
              style: const TextStyle(fontSize: 13),
            ),
            const Spacer(),
            if (_imageMediaId != null)
              IconButton(
                tooltip: l10n.removeImage,
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _imageMediaId = null;
                  _dirty = true;
                }),
                icon: const Icon(Icons.delete_outline, size: 19),
              ),
            TextButton.icon(
              onPressed: _imageBusy ? null : _pickImage,
              icon: _imageBusy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.image_outlined, size: 18),
              label: Text(l10n.chooseImage),
            ),
          ],
        ),
        if (_imageMediaId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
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
        const SizedBox(height: 4),
        _optionsFields(l10n, scheme),
      ],
    );
  }

  Widget _formFields(
    AppLocalizations l10n,
    ColorScheme scheme, {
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
    final saveAndAdd = OutlinedButton.icon(
      onPressed: () => _save(again: true),
      icon: const Icon(Icons.playlist_add, size: 18),
      label: Text(l10n.catalogSaveAndAdd),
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
                    child: TextButton.icon(
                      onPressed: () => _save(again: true),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                      ),
                      icon: const Icon(Icons.playlist_add, size: 18),
                      label: Text(
                        l10n.catalogSaveAndAdd,
                        style: const TextStyle(fontSize: 12.5),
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
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final title = widget.duplicate
        ? l10n.catalogDuplicate
        : widget.service == null
            ? l10n.addService
            : l10n.editService;
    if (widget.fullScreen) {
      final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
      return PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          final discard = await _confirmDiscard();
          if (discard == true && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          // Keep the page and footer fixed when the keyboard opens; only the
          // scrollable content gets extra bottom room so inputs stay reachable.
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            title: Text(title),
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: _close,
              icon: const Icon(Icons.close),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    24 + keyboardInset,
                  ),
                  child: _formFields(l10n, scheme),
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
                    child: _actions(l10n),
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
        child: Dialog(
          insetPadding:
              EdgeInsets.fromLTRB(wide ? 64 : 6, 20, wide ? 64 : 6, 20),
          child: AppDialogTheme(
            child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide ? 760 : double.infinity,
              maxHeight: screen.height - 48,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip:
                            MaterialLocalizations.of(context).closeButtonTooltip,
                        visualDensity: VisualDensity.compact,
                        onPressed: _close,
                        icon: const Icon(Icons.close, size: 20),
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
                const Divider(height: 1),
                Padding(
                  padding: EdgeInsets.only(bottom: keyboard),
                  child: _actions(l10n, compact: wide),
                ),
              ],
            ),
          ),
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
