import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

/// Suppliers and purchase orders (stock receiving + expense/COGS).
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _purchases = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final sup = await api.get('accounts/${widget.accountId}/suppliers');
      final pur = await api.get('accounts/${widget.accountId}/purchases');
      if (!mounted) return;
      setState(() {
        _suppliers = (sup['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _purchases = (pur['data'] as List? ?? [])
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

  Future<void> _addSupplier() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tambah supplier')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(labelText: _t('Nama'), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration:
                  InputDecoration(labelText: _t('Nomor telepon'), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              decoration:
                  InputDecoration(labelText: _t('Catatan (opsional)'), isDense: true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Simpan')),
          ),
        ],
      ),
    );
    final n = name.text.trim();
    final p = phone.text.trim();
    final nt = notes.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    phone.dispose();
    notes.dispose();
    if (ok != true || !mounted) return;
    if (n.isEmpty) {
      showErrorSnack(context, _t('Nama dan nomor wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/suppliers',
        {'name': n, if (p.isNotEmpty) 'phone': p, if (nt.isNotEmpty) 'notes': nt},
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteSupplier(Map<String, dynamic> supplier) async {
    try {
      await context.read<AuthStore>().api.delete(
          'accounts/${widget.accountId}/suppliers/${supplier['supplier_id']}');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _createPurchase() async {
    final note = TextEditingController();
    final itemName = TextEditingController();
    final itemQty = TextEditingController(text: '1');
    final itemCost = TextEditingController();
    int? supplierId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat purchase order')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int?>(
                  value: supplierId,
                  isExpanded: true,
                  decoration:
                      InputDecoration(labelText: _t('Supplier (opsional)'), isDense: true),
                  items: [
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text(_t('Tanpa supplier')),
                    ),
                    ..._suppliers.map((s) => DropdownMenuItem<int?>(
                          value: s['supplier_id'] as int,
                          child: Text('${s['name'] ?? ''}'),
                        )),
                  ],
                  onChanged: (value) => setDialogState(() => supplierId = value),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: itemName,
                  decoration: InputDecoration(
                    labelText: _t('Nama barang (1 item)'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: itemQty,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: _t('Jumlah'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: itemCost,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _t('Harga satuan'),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: _t('Catatan (opsional)'),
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
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    final n = itemName.text.trim();
    final qty = double.tryParse(itemQty.text.trim()) ?? 0;
    final cost = double.tryParse(itemCost.text.trim()) ?? -1;
    final nt = note.text.trim();
    final chosenSupplier = supplierId;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    note.dispose();
    itemName.dispose();
    itemQty.dispose();
    itemCost.dispose();
    if (ok != true || !mounted) return;
    if (n.isEmpty || qty <= 0 || cost < 0) {
      showErrorSnack(context, _t('Item purchase order belum lengkap.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/purchases',
        {
          if (chosenSupplier != null) 'supplier_id': chosenSupplier,
          if (nt.isNotEmpty) 'note': nt,
          'items': [
            {'name': n, 'quantity': qty, 'unit_cost': cost},
          ],
        },
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _receive(Map<String, dynamic> purchase) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Terima barang')),
        content: Text(
          _t('Stok barang akan ditambah, harga modal diperbarui, dan pembelian dicatat sebagai pengeluaran.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Terima barang')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .post('purchases/${purchase['purchase_id']}/receive');
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Pembelian diterima.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Supplier & pembelian')),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: '${_t('Supplier')} (${_suppliers.length})'),
            Tab(text: '${_t('Pembelian')} (${_purchases.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loading ? null : (_tabs.index == 0 ? _addSupplier : _createPurchase),
        tooltip: _tabs.index == 0 ? _t('Tambah supplier') : _t('Buat purchase order'),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                _suppliers.isEmpty
                    ? Center(child: Text(_t('Belum ada supplier.')))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: _suppliers.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final s = _suppliers[index];
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.local_shipping_outlined, size: 20),
                            title: Text('${s['name'] ?? ''}',
                                style: const TextStyle(fontSize: 13.5)),
                            subtitle: Text(
                              '${s['phone'] ?? ''}${'${s['notes'] ?? ''}'.isEmpty ? '' : ' · ${s['notes']}'}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: IconButton(
                              tooltip: UiText.t(context, 'Hapus'),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => _deleteSupplier(s),
                            ),
                          );
                        },
                      ),
                _purchases.isEmpty
                    ? Center(child: Text(_t('Belum ada purchase order.')))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: _purchases.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final p = _purchases[index];
                          final received = '${p['status']}' == 'received';
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              received ? Icons.check_circle_outline : Icons.inventory_2_outlined,
                              size: 20,
                              color: received ? scheme.primary : scheme.outline,
                            ),
                            title: Text(
                              '${p['code'] ?? ''} · ${formatMoney('IDR', (p['total'] as num?) ?? 0)}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              '${p['supplier_name'] ?? _t('Tanpa supplier')} · ${received ? _t('Diterima') : _t('Draft')}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: received
                                ? null
                                : FilledButton.tonal(
                                    onPressed: () => _receive(p),
                                    child: Text(_t('Terima barang'),
                                        style: const TextStyle(fontSize: 11)),
                                  ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
