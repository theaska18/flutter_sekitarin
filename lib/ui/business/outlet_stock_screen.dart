import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Per-outlet price/discount/stock overrides and stock transfers.
class OutletStockScreen extends StatefulWidget {
  const OutletStockScreen({
    super.key,
    required this.accountId,
    required this.outletId,
    required this.outletName,
    this.currency = 'IDR',
  });

  final int accountId;
  final int outletId;
  final String outletName;
  final String currency;

  @override
  State<OutletStockScreen> createState() => _OutletStockScreenState();
}

class _OutletStockScreenState extends State<OutletStockScreen> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _outlets = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([
        api.get(
          'accounts/${widget.accountId}/outlets/${widget.outletId}/stock',
          accountId: '${widget.accountId}',
        ),
        api.get(
          'accounts/${widget.accountId}/outlets',
          accountId: '${widget.accountId}',
        ),
      ]);
      final items = results[0] is Map && results[0]['data'] is List
          ? (results[0]['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final outlets = results[1] is Map && results[1]['data'] is List
          ? (results[1]['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _items = items;
        _outlets = outlets;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _money(num value) {
    final currency =
        _items.isNotEmpty ? '${_items.first['currency'] ?? widget.currency}' : widget.currency;
    return formatMoney(currency, value);
  }

  Future<void> _edit(Map<String, dynamic> item) async {
    final price = TextEditingController(
      text: item['override_price'] == null
          ? ''
          : '${(item['override_price'] as num).toStringAsFixed(0)}',
    );
    final discount = TextEditingController(
      text: item['override_discount_price'] == null
          ? ''
          : '${(item['override_discount_price'] as num).toStringAsFixed(0)}',
    );
    final stock = TextEditingController(
      text: item['override_stock_quantity'] == null
          ? ''
          : '${item['override_stock_quantity']}',
    );
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Atur harga & stok outlet')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${item['name'] ?? ''}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _field(
                dialogContext,
                UiText.t(dialogContext, 'Harga khusus outlet'),
                '${UiText.t(dialogContext, 'Harga dasar')}: ${_money(item['base_price'] as num? ?? 0)}',
                TextBox(
                  controller: price,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(height: 8),
              _field(
                dialogContext,
                UiText.t(dialogContext, 'Harga diskon outlet'),
                item['base_discount_price'] == null
                    ? UiText.t(dialogContext, 'Kosongkan bila tanpa diskon')
                    : '${UiText.t(dialogContext, 'Diskon dasar')}: ${_money(item['base_discount_price'] as num)}',
                TextBox(
                  controller: discount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(height: 8),
              _field(
                dialogContext,
                UiText.t(dialogContext, 'Stok khusus outlet'),
                '${UiText.t(dialogContext, 'Stok dasar')}: ${item['base_stock'] ?? '—'}',
                TextBox(
                  controller: stock,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  UiText.t(
                    dialogContext,
                    'Kosongkan kolom untuk memakai nilai dasar akun.',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: FluentTheme.of(dialogContext)
                        .resources
                        .textFillColorSecondary,
                  ),
                ),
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
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    double? numOrNull(String text) {
      final cleaned = text
          .trim()
          .replaceAll(RegExp(r'[^0-9.,]'), '')
          .replaceAll(',', '.');
      if (cleaned.isEmpty) return null;
      return double.tryParse(cleaned);
    }

    final body = {
      'price': numOrNull(price.text),
      'discount_price': numOrNull(discount.text),
      'stock_quantity':
          stock.text.trim().isEmpty ? null : int.tryParse(stock.text.trim()),
    };
    price.dispose();
    discount.dispose();
    stock.dispose();
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/outlets/${widget.outletId}/stock/${item['service_id']}',
            body,
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transfer() async {
    final transferable = _items.where((item) {
      final base = int.tryParse('${item['base_stock'] ?? ''}') ?? 0;
      return base > 0 || item['track_stock'] == true;
    }).toList();
    if (transferable.isEmpty || _outlets.length < 2) {
      showErrorSnack(
        context,
        UiText.t(context, 'Butuh minimal 2 outlet dan produk berstok.'),
      );
      return;
    }
    var serviceId = transferable.first['service_id'] as int;
    final others =
        _outlets.where((o) => o['outlet_id'] != widget.outletId).toList();
    var toOutletId = others.first['outlet_id'] as int;
    final quantity = TextEditingController(text: '1');
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Transfer stok')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(
                  dialogContext,
                  UiText.t(dialogContext, 'Produk'),
                  null,
                  ComboBox<int>(
                    value: serviceId,
                    isExpanded: true,
                    items: [
                      for (final item in transferable)
                        ComboBoxItem<int>(
                          value: item['service_id'] as int,
                          child: Text(
                            '${item['name'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => serviceId = value);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
                _field(
                  dialogContext,
                  UiText.t(dialogContext, 'Ke outlet'),
                  null,
                  ComboBox<int>(
                    value: toOutletId,
                    isExpanded: true,
                    items: [
                      for (final outlet in others)
                        ComboBoxItem<int>(
                          value: outlet['outlet_id'] as int,
                          child: Text(
                            '${outlet['name'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => toOutletId = value);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
                _field(
                  dialogContext,
                  UiText.t(dialogContext, 'Jumlah'),
                  null,
                  TextBox(
                    controller: quantity,
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${UiText.t(dialogContext, 'Dari')}: ${widget.outletName}',
                  style: TextStyle(
                    fontSize: 11,
                    color: FluentTheme.of(dialogContext)
                        .resources
                        .textFillColorSecondary,
                  ),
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
              child: Text(UiText.t(dialogContext, 'Transfer')),
            ),
          ],
        ),
      ),
    );
    final qty = int.tryParse(quantity.text.trim()) ?? 0;
    quantity.dispose();
    if (saved != true || !mounted || qty <= 0) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/outlets/transfer',
            {
              'service_id': serviceId,
              'from_outlet_id': widget.outletId,
              'to_outlet_id': toOutletId,
              'quantity': qty,
            },
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Stok ditransfer.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          '${UiText.t(context, 'Stok outlet')} · ${widget.outletName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              onPressed: _busy || _loading ? null : _load,
              icon: const Icon(FluentIcons.refresh),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Transfer stok'),
            child: IconButton(
              onPressed: _busy || _loading ? null : _transfer,
              icon: const Icon(FluentIcons.sync),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _items.isEmpty
              ? Center(
                  child: Text(
                    UiText.t(context, 'Belum ada produk.'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final hasOverride = item['has_override'] == true;
                      final price = (item['effective_price'] as num?) ?? 0;
                      final basePrice = (item['base_price'] as num?) ?? 0;
                      final stock = item['stock_quantity'];
                      final baseStock = item['base_stock'];
                      final stockChanged =
                          item['override_stock_quantity'] != null;
                      final low = stock is num && stock <= 0;
                      return ListTile(
                        title: Text(
                          '${item['name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${_money(price)}${price != basePrice ? ' (${UiText.t(context, 'dasar')} ${_money(basePrice)})' : ''} · ${UiText.t(context, 'Stok')}: ${stock ?? '—'}${stockChanged && baseStock != null ? ' (${UiText.t(context, 'dasar')} $baseStock)' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: low ? scheme.error : scheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (hasOverride)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 4,
                                ),
                                child: Icon(
                                  FluentIcons.settings,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                              ),
                            Text(
                              _money(price),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        onPressed: _busy ? null : () => _edit(item),
                      );
                    },
                  ),
    );
  }
}

Widget _field(
  BuildContext context,
  String label,
  String? hint,
  Widget field,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      field,
      if (hint != null) ...[
        const SizedBox(height: 3),
        Text(
          hint,
          style: TextStyle(
            fontSize: 11,
            color: FluentTheme.of(context).resources.textFillColorSecondary,
          ),
        ),
      ],
    ],
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get error => palette.danger;
}
