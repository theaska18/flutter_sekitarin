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

class _PurchasesScreenState extends State<PurchasesScreen> {
  int _tab = 0;
  bool _loading = true;
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _purchases = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tambah supplier')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(context, _t('Nama'), TextBox(controller: name, autofocus: true)),
              const SizedBox(height: 8),
              _field(
                context,
                _t('Nomor telepon'),
                TextBox(controller: phone, keyboardType: TextInputType.phone),
              ),
              const SizedBox(height: 8),
              _field(
                context,
                _t('Catatan (opsional)'),
                TextBox(controller: notes),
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat purchase order')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(
                  dialogContext,
                  _t('Supplier (opsional)'),
                  ComboBox<int?>(
                    value: supplierId,
                    isExpanded: true,
                    placeholder: Text(_t('Tanpa supplier')),
                    items: [
                      ComboBoxItem<int?>(
                        value: null,
                        child: Text(_t('Tanpa supplier')),
                      ),
                      ..._suppliers.map((s) => ComboBoxItem<int?>(
                            value: s['supplier_id'] as int,
                            child: Text('${s['name'] ?? ''}'),
                          )),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => supplierId = value),
                  ),
                ),
                const SizedBox(height: 8),
                _field(
                  dialogContext,
                  _t('Nama barang (1 item)'),
                  TextBox(controller: itemName),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        dialogContext,
                        _t('Jumlah'),
                        TextBox(
                          controller: itemQty,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _field(
                        dialogContext,
                        _t('Harga satuan'),
                        TextBox(
                          controller: itemCost,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _field(
                  dialogContext,
                  _t('Catatan (opsional)'),
                  TextBox(controller: note),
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Terima barang')),
        content: Text(
          _t('Stok barang akan ditambah, harga modal diperbarui, dan pembelian dicatat sebagai pengeluaran.'),
        ),
        actions: [
          Button(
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
        showAppToast(context, _t('Pembelian diterima.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(_t('Supplier & pembelian'), maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: ToggleButton(
                    checked: _tab == 0,
                    onChanged: (_) => setState(() => _tab = 0),
                    child: Text(
                      '${_t('Supplier')} (${_suppliers.length})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ToggleButton(
                    checked: _tab == 1,
                    onChanged: (_) => setState(() => _tab = 1),
                    child: Text(
                      '${_t('Pembelian')} (${_purchases.length})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: Tooltip(
        message: _tab == 0 ? _t('Tambah supplier') : _t('Buat purchase order'),
        child: FilledButton(
          onPressed: _loading
              ? null
              : (_tab == 0 ? _addSupplier : _createPurchase),
          child: const Icon(FluentIcons.add, size: 18),
        ),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _tab == 0
              ? (_suppliers.isEmpty
                  ? Center(child: Text(_t('Belum ada supplier.')))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: _suppliers.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final s = _suppliers[index];
                        return ListTile(
                          leading: const Icon(FluentIcons.delivery_truck, size: 20),
                          title: Text('${s['name'] ?? ''}',
                              style: const TextStyle(fontSize: 13.5)),
                          subtitle: Text(
                            '${s['phone'] ?? ''}${'${s['notes'] ?? ''}'.isEmpty ? '' : ' · ${s['notes']}'}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Tooltip(
                            message: UiText.t(context, 'Hapus'),
                            child: IconButton(
                              icon: const Icon(FluentIcons.delete, size: 18),
                              onPressed: () => _deleteSupplier(s),
                            ),
                          ),
                        );
                      },
                    ))
              : (_purchases.isEmpty
                  ? Center(child: Text(_t('Belum ada purchase order.')))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: _purchases.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final p = _purchases[index];
                        final received = '${p['status']}' == 'received';
                        return ListTile(
                          leading: Icon(
                            received
                                ? FluentIcons.check_mark
                                : FluentIcons.package,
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
                              : OutlinedButton(
                                  onPressed: () => _receive(p),
                                  child: Text(_t('Terima barang'),
                                      style: const TextStyle(fontSize: 11)),
                                ),
                        );
                      },
                    )),
    );
  }
}

Widget _field(BuildContext context, String label, Widget field) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      field,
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
  Color get outline => theme.resources.dividerStrokeColorDefault;
}
