import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

/// Recipe/BOM ingredients and automatic HPP (COGS) for a catalog item.
class RecipeScreen extends StatefulWidget {
  const RecipeScreen({
    super.key,
    required this.accountId,
    required this.serviceId,
    required this.serviceName,
  });

  final int accountId;
  final int serviceId;
  final String serviceName;

  @override
  State<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends State<RecipeScreen> {
  bool _loading = true;
  bool _saving = false;
  Map<String, dynamic> _service = {};
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _available = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'services/${widget.serviceId}/recipe',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _service = data['service'] is Map
            ? Map<String, dynamic>.from(data['service'] as Map)
            : {};
        _items = (data['items'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _available = (data['available'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _effectivePrice {
    final discount = (_service['discount_price'] as num?)?.toDouble();
    final price = (_service['price'] as num? ?? 0).toDouble();
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  double get _hpp => _items.fold<double>(0, (sum, item) {
        final cost = (item['cost_price'] as num? ?? 0).toDouble();
        final qty = (item['quantity'] as num? ?? 0).toDouble();
        return sum + cost * qty;
      });

  String _money(num value) =>
      formatMoney('${_service['currency'] ?? 'IDR'}', value);

  Future<void> _addIngredient() async {
    final used = _items
        .map((e) => e['ingredient_service_id'])
        .whereType<int>()
        .toSet();
    final candidates = _available
        .where((e) => !used.contains(e['service_id']))
        .toList();
    if (candidates.isEmpty) {
      showErrorSnack(context, _t('Belum ada bahan yang bisa dipilih.'));
      return;
    }
    String query = '';
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final filtered = candidates.where((e) {
            if (query.trim().isEmpty) return true;
            return '${e['name'] ?? ''}'
                .toLowerCase()
                .contains(query.trim().toLowerCase());
          }).toList();
          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.62,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _t('Pilih bahan'),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: TextField(
                      onChanged: (v) => setSheetState(() => query = v),
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Cari bahan…',
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final e = filtered[i];
                        final cost = e['cost_price'];
                        return ListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          title: Text('${e['name'] ?? ''}',
                              style: const TextStyle(fontSize: 13)),
                          subtitle: Text(
                            '${_t('HPP')}: '
                            '${cost is num ? _money(cost) : '-'} / ${e['unit'] ?? ''}',
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          trailing: const Icon(Icons.add, size: 18),
                          onTap: () =>
                              Navigator.of(sheetContext).pop(Map<String, dynamic>.from(e)),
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
    if (picked == null || !mounted) return;
    setState(() {
      _items.add({
        'ingredient_service_id': picked['service_id'],
        'name': picked['name'],
        'unit': picked['unit'],
        'cost_price': picked['cost_price'],
        'quantity': 1.0,
      });
    });
  }

  Future<void> _editQuantity(Map<String, dynamic> item) async {
    final controller = TextEditingController(
      text: '${item['quantity'] ?? 1}',
    );
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text('${item['name'] ?? ''}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '${_t('Jumlah bahan')} (${item['unit'] ?? ''})',
            isDense: true,
          ),
          onSubmitted: (v) =>
              Navigator.of(dialogContext).pop(double.tryParse(v.replaceAll(',', '.'))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
                double.tryParse(controller.text.trim().replaceAll(',', '.'))),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    if (value == null || value <= 0 || !mounted) return;
    setState(() => item['quantity'] = value);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_items.any((e) => (e['quantity'] as num? ?? 0) <= 0)) {
      showErrorSnack(context, _t('Jumlah bahan'));
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AuthStore>().api.put(
            'services/${widget.serviceId}/recipe',
            {
              'items': [
                for (final item in _items)
                  {
                    'ingredient_service_id': item['ingredient_service_id'],
                    'quantity': item['quantity'],
                  }
              ],
            },
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Resep disimpan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hpp = _hpp;
    final margin = _effectivePrice - hpp;
    final marginPct =
        _effectivePrice > 0 ? (margin / _effectivePrice * 100) : 0.0;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t('Resep & HPP'), style: const TextStyle(fontSize: 16)),
            Text(
              widget.serviceName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_t('Simpan')),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
                children: [
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Expanded(
                            child: _stat(
                              _t('Harga jual'),
                              _money(_effectivePrice),
                              scheme,
                            ),
                          ),
                          Expanded(
                            child: _stat(
                              _t('HPP'),
                              _money(hpp),
                              scheme,
                              color: scheme.primary,
                            ),
                          ),
                          Expanded(
                            child: _stat(
                              _t('Margin'),
                              '${_money(margin)} (${marginPct.toStringAsFixed(1)}%)',
                              scheme,
                              color: margin < 0 ? scheme.error : scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _t('Bahan / komponen'),
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addIngredient,
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(_t('Tambah bahan'),
                            style: const TextStyle(fontSize: 11.5)),
                      ),
                    ],
                  ),
                  if (_items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Center(
                        child: Text(
                          _t('Belum ada bahan.'),
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._items.map((item) {
                      final cost = (item['cost_price'] as num? ?? 0).toDouble();
                      final qty = (item['quantity'] as num? ?? 0).toDouble();
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${item['name'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      '${_money(cost)} / ${item['unit'] ?? ''} · '
                                      '${_money(cost * qty)}',
                                      style: TextStyle(
                                          fontSize: 10.5,
                                          color: scheme.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => _editQuantity(item),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(44, 34),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                ),
                                child: Text(
                                  '${qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2)} '
                                  '${item['unit'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              IconButton(
                                tooltip: _t('Hapus bahan'),
                                icon: Icon(Icons.close,
                                    size: 18, color: scheme.error),
                                onPressed: () =>
                                    setState(() => _items.remove(item)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  if (_items.isNotEmpty)
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_t('Simpan resep')),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _stat(
    String label,
    String value,
    ColorScheme scheme, {
    Color? color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color ?? scheme.onSurface),
        ),
      ],
    );
  }
}
