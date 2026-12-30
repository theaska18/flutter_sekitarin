import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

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
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
              TextField(
                controller: price,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Harga khusus outlet'),
                  hintText:
                      '${UiText.t(dialogContext, 'Harga dasar')}: ${_money(item['base_price'] as num? ?? 0)}',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: discount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Harga diskon outlet'),
                  hintText: item['base_discount_price'] == null
                      ? UiText.t(dialogContext, 'Kosongkan bila tanpa diskon')
                      : '${UiText.t(dialogContext, 'Diskon dasar')}: ${_money(item['base_discount_price'] as num)}',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stock,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Stok khusus outlet'),
                  hintText:
                      '${UiText.t(dialogContext, 'Stok dasar')}: ${item['base_stock'] ?? '—'}',
                  isDense: true,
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
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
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
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Transfer stok')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: serviceId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Produk'),
                    isDense: true,
                  ),
                  items: [
                    for (final item in transferable)
                      DropdownMenuItem<int>(
                        value: item['service_id'] as int,
                        child: Text(
                          '${item['name'] ?? ''}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => serviceId = value);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: toOutletId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Ke outlet'),
                    isDense: true,
                  ),
                  items: [
                    for (final outlet in others)
                      DropdownMenuItem<int>(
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
                const SizedBox(height: 8),
                TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Jumlah'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${UiText.t(dialogContext, 'Dari')}: ${widget.outletName}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Stok ditransfer.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${UiText.t(context, 'Stok outlet')} · ${widget.outletName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Transfer stok'),
            onPressed: _busy || _loading ? null : _transfer,
            icon: const Icon(Icons.swap_horiz),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text(
                    UiText.t(context, 'Belum ada produk.'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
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
                        dense: true,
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
                                  Icons.tune,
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
                        onTap: _busy ? null : () => _edit(item),
                      );
                    },
                  ),
                ),
    );
  }
}
