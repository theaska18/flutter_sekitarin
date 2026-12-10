import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../profile/business_location_screen.dart';
import '../widgets/app_network_image.dart';
import '../widgets/app_search_field.dart';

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
  final Map<int, TextEditingController> _stockControllers = {};
  final TextEditingController _filterController = TextEditingController();
  final FocusNode _filterFocus = FocusNode();
  String _query = '';
  bool _searching = false;
  bool _loading = true;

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

  List<Map<String, dynamic>> get _filteredServices {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _services;
    return _services.where((service) {
      final kind = '${service['kind'] ?? ''}';
      return '${service['name'] ?? ''}'.toLowerCase().contains(query) ||
          '${service['description'] ?? ''}'.toLowerCase().contains(query) ||
          kind.contains(query);
    }).toList();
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

  Widget _serviceSubtitle(
    AppLocalizations l10n,
    Map<String, dynamic> service,
    ColorScheme scheme,
    String query,
  ) {
    final kind = '${service['kind'] ?? 'service'}';
    final unit = '${service['unit'] ?? ''}';
    final price = service['price'] as num? ?? 0;
    final discount = service['discount_price'] as num?;
    final unitSuffix =
        kind != 'service' && unit.isNotEmpty ? ' / $unit' : '';
    final extra = [
      if ((service['min_order'] as num? ?? 1) > 1)
        '${l10n.minOrder}: ${service['min_order']}',
      if (service['is_active'] == false) l10n.inactive,
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                _kindLabel(l10n, kind),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              ' · ',
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (discount != null) ...[
              Text(
                formatMoney(_currency, price),
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                formatMoney(_currency, discount),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
              Text(
                unitSuffix,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else
              Text(
                '${formatMoney(_currency, price)}$unitSuffix',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        if (extra.isNotEmpty)
          Text(
            extra,
            style: TextStyle(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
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

  static bool _descriptionMatches(
    Map<String, dynamic> service,
    String query,
  ) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return false;
    final description = '${service['description'] ?? ''}'.trim();
    return description.toLowerCase().contains(needle);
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
      ]);
      if (!mounted) return;
      final account = results[0] is Map ? results[0]['account'] : null;
      final services = results[1] is Map && results[1]['data'] is List
          ? (results[1]['data'] as List)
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

  Future<void> _editService([Map<String, dynamic>? service]) async {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final Map<String, dynamic>? payload;
    if (wide) {
      payload = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _ServiceDialog(service: service),
        ),
      );
    } else {
      payload = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute<Map<String, dynamic>>(
          fullscreenDialog: true,
          builder: (_) => _ServiceDialog(
            service: service,
            fullScreen: true,
          ),
        ),
      );
    }
    if (payload == null || !mounted) return;
    final saved = payload;
    final api = context.read<AuthStore>().api;
    try {
      if (service == null) {
        await api.post('accounts/${widget.accountId}/services', saved);
        await _load();
      } else {
        final response =
            await api.patch('services/${service['service_id']}', saved);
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
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteService(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.delete),
        content: Text('${service['name'] ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete(
            'services/${service['service_id']}',
          );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.serviceDeleted)),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _kindLabel(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'product' => l10n.serviceProduct,
      'ride' => l10n.serviceRide,
      _ => l10n.serviceService,
    };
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
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: _searching
          ? null
          : AppBar(
              title: Text(name.isEmpty ? l10n.sectionAccount : name),
              actions: [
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
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    _searching
                        ? MediaQuery.paddingOf(context).top + 8
                        : 6,
                    12,
                    8,
                  ),
                  child: AppSearchField(
                    controller: _filterController,
                    focusNode: _filterFocus,
                    hint: '${l10n.businessServices}…',
                    onChanged: (value) => setState(() => _query = value),
                    onFocusChange: (focused) =>
                        setState(() => _searching = focused),
                    showClear: _query.isNotEmpty,
                    onClear: () {
                      _filterController.clear();
                      setState(() => _query = '');
                    },
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.only(bottom: 110),
                            children: [
                              if (services.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 40),
                                  child: Center(
                                    child: Text(l10n.emptyServices),
                                  ),
                                ),
                              for (final service in services) ...[
                                ListTile(
                                  contentPadding:
                                      const EdgeInsetsDirectional.only(
                                    start: 14,
                                    end: 0,
                                  ),
                                  tileColor: scheme.surface,
                                  leading: service['image_media_id'] is int
                                      ? ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: AppNetworkImage(
                                            url: AppConfig.absoluteUrl(
                                              '/api/v1/media/${service['image_media_id']}',
                                            ),
                                            headers: {
                                              'Authorization':
                                                  'Bearer ${context.read<AuthStore>().api.accessToken ?? ''}',
                                            },
                                            width: 46,
                                            height: 46,
                                            fit: BoxFit.cover,
                                            lowQuality: true,
                                            thumbnailWidth: 120,
                                          ),
                                        )
                                      : Icon(
                                          '${service['kind']}' == 'product'
                                              ? Icons.inventory_2_outlined
                                              : Icons.handyman_outlined,
                                          color: scheme.primary,
                                        ),
                                  title: Text.rich(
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
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: _serviceSubtitle(
                                    l10n,
                                    service,
                                    scheme,
                                    _query,
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (service['track_stock'] == true)
                                        SizedBox(
                                          width: 76,
                                          child: TextField(
                                            controller:
                                                _stockController(service),
                                            keyboardType:
                                                TextInputType.number,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                            decoration: InputDecoration(
                                              isDense: true,
                                              labelText: l10n.stockLabel,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 8,
                                              ),
                                              border:
                                                  const OutlineInputBorder(),
                                            ),
                                            onSubmitted: (value) =>
                                                _updateStock(service, value),
                                          ),
                                        ),
                                      PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        onSelected: (value) {
                                          if (value == 'edit') {
                                            _editService(service);
                                          } else if (value == 'delete') {
                                            _deleteService(service);
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            height: 40,
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                            value: 'edit',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.edit_outlined,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(l10n.editService),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            height: 40,
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.delete_outline,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(l10n.delete),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                ),
              ],
            ),
    );
  }

}

class _ServiceDialog extends StatefulWidget {
  const _ServiceDialog({this.service, this.fullScreen = false});

  final Map<String, dynamic>? service;
  final bool fullScreen;

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  late final TextEditingController _name =
      TextEditingController(text: '${widget.service?['name'] ?? ''}');
  late final TextEditingController _price = TextEditingController(
    text: widget.service == null
        ? ''
        : '${(widget.service?['price'] as num? ?? 0).toStringAsFixed(0)}',
  );
  late final TextEditingController _description = TextEditingController(
    text: '${widget.service?['description'] ?? ''}',
  );
  late final TextEditingController _unit =
      TextEditingController(text: '${widget.service?['unit'] ?? ''}');
  late String _kind = '${widget.service?['kind'] ?? 'product'}';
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
        : '${(widget.service?['discount_price'] as num? ?? 0).toStringAsFixed(0)}',
  );
  late final TextEditingController _duration = TextEditingController(
    text: widget.service?['duration_minutes'] == null
        ? ''
        : '${widget.service?['duration_minutes']}',
  );
  late int? _imageMediaId = widget.service?['image_media_id'] as int?;
  bool _imageBusy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    _unit.dispose();
    _stock.dispose();
    _stockMin.dispose();
    _minOrder.dispose();
    _duration.dispose();
    _discount.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_imageBusy) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() => _imageBusy = true);
    try {
      final media = await context.read<AuthStore>().api.uploadFile(
            'media',
            filePath: picked.path,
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

  void _save() {
    final name = _name.text.trim();
    final price = double.tryParse(_price.text.replaceAll('.', ''));
    if (name.isEmpty) {
      setState(() => _error = AppLocalizations.of(context).serviceName);
      return;
    }
    if (price == null || price < 0) {
      setState(() => _error = AppLocalizations.of(context).servicePrice);
      return;
    }
    final discountText = _discount.text.replaceAll('.', '');
    final parsedDiscount = double.tryParse(discountText);
    final discount = parsedDiscount != null && parsedDiscount > 0
        ? parsedDiscount
        : null;
    if (discount != null && discount >= price) {
      setState(
        () => _error = AppLocalizations.of(context).discountTooHigh,
      );
      return;
    }
    Navigator.of(context).pop({
      'name': name,
      'price': price,
      'discount_price': discount,
      'kind': _kind,
      'description': _description.text.trim(),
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
      'is_active': _active,
      'image_media_id': _imageMediaId,
    });
  }

  Widget _formFields(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      decoration:
                          InputDecoration(labelText: l10n.serviceName),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration:
                          InputDecoration(labelText: l10n.servicePrice),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _discount,
                      keyboardType: TextInputType.number,
                      decoration:
                          InputDecoration(labelText: l10n.discountPrice),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _kind,
                      decoration:
                          InputDecoration(labelText: l10n.serviceKind),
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
                        if (value != null) setState(() => _kind = value);
                      },
                    ),
                    const SizedBox(height: 8),
                    if (_kind != 'service')
                      TextField(
                        controller: _unit,
                        decoration:
                            InputDecoration(labelText: l10n.serviceUnit),
                      ),
                    if (_kind == 'service')
                      TextField(
                        controller: _duration,
                        keyboardType: TextInputType.number,
                        decoration:
                            InputDecoration(labelText: l10n.serviceDuration),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _active,
                      onChanged: (value) =>
                          setState(() => _active = value),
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
                        onChanged: (value) =>
                            setState(() => _trackStock = value),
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
                                  labelText: l10n.stockQuantity),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _stockMin,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                  labelText: l10n.stockMinimum),
                            ),
                          ),
                        ],
                      ),
                    if (_kind != 'service') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _minOrder,
                        keyboardType: TextInputType.number,
                        decoration:
                            InputDecoration(labelText: l10n.minOrder),
                      ),
                    ],
                    const SizedBox(height: 10),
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
                            onPressed: () =>
                                setState(() => _imageMediaId = null),
                            icon:
                                const Icon(Icons.delete_outline, size: 19),
                          ),
                        TextButton.icon(
                          onPressed: _imageBusy ? null : _pickImage,
                          icon: _imageBusy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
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
                            height: 160,
                            fit: BoxFit.cover,
                            lowQuality: true,
                            thumbnailWidth: 480,
                          ),
                        ),
                      ),
                    TextField(
                      controller: _description,
                      maxLines: 3,
                      decoration: InputDecoration(
                          labelText: l10n.serviceDescription),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
      ],
    );
  }

  Widget _actions(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _save,
              child: Text(l10n.save),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final title =
        widget.service == null ? l10n.addService : l10n.editService;
    if (widget.fullScreen) {
      final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
      return Scaffold(
        // Keep the page and footer fixed when the keyboard opens; only the
        // scrollable content gets extra bottom room so inputs stay reachable.
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: Text(title),
          leading: const CloseButton(),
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
                child: _formFields(l10n),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: keyboardInset),
                child: _actions(l10n),
              ),
            ),
          ],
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
      child: Dialog(
      insetPadding: EdgeInsets.fromLTRB(wide ? 64 : 6, 20, wide ? 64 : 6, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: wide ? 640 : double.infinity,
          maxHeight: screen.height - 48,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: _formFields(l10n),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: _actions(l10n),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
