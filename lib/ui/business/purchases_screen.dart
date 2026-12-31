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
  bool _busy = false;
  Object? _error;
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _purchases = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
    }
  }

  Widget _fieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _textField({
    required BuildContext context,
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    IconData? icon,
    String? errorText,
    VoidCallback? onChanged,
  }) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _fieldLabel(context, label),
        TextBox(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          prefix: icon == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  child: Icon(icon, size: 15),
                ),
          suffix: errorText == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Icon(
                    FluentIcons.error_badge,
                    size: 15,
                    color: scheme.error,
                  ),
                ),
          onChanged: onChanged == null ? null : (_) => onChanged(),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              errorText,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
      ],
    );
  }

  Widget _sheetHandle(BuildContext context) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _sheetHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onClose,
  }) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 15, color: scheme.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            iconButtonMode: IconButtonMode.small,
            onPressed: onClose,
            icon: const Icon(FluentIcons.cancel, size: 17),
          ),
        ],
      ),
    );
  }

  Widget _sheetFooter(
    BuildContext context, {
    required VoidCallback onCancel,
    required VoidCallback onSave,
  }) {
    final scheme = _Scheme(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant, width: 0.5),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Button(
            onPressed: onCancel,
            child: Text(UiText.t(context, 'Batal')),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onSave,
            child: Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ),
    );
  }

  Future<void> _addSupplier() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final notes = TextEditingController();
    String? nameError;
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 520,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final landscape = media.width > media.height;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;

          final nameField = _textField(
            context: sheetContext,
            label: _t('Nama'),
            controller: name,
            icon: FluentIcons.delivery_truck,
            errorText: nameError,
            onChanged: () {
              if (nameError != null) {
                setSheetState(() => nameError = null);
              }
            },
          );
          final phoneField = _textField(
            context: sheetContext,
            label: _t('Nomor telepon'),
            controller: phone,
            keyboardType: TextInputType.phone,
            icon: FluentIcons.phone,
          );
          final notesField = _textField(
            context: sheetContext,
            label: _t('Catatan (opsional)'),
            controller: notes,
            icon: FluentIcons.edit,
          );

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sheetHandle(sheetContext),
                    _sheetHeader(
                      sheetContext,
                      icon: FluentIcons.delivery_truck,
                      title: _t('Tambah supplier'),
                      onClose: () => Navigator.of(sheetContext).pop(false),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: landscape
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      nameField,
                                      const SizedBox(height: 8),
                                      phoneField,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: notesField),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                nameField,
                                const SizedBox(height: 8),
                                phoneField,
                                const SizedBox(height: 8),
                                notesField,
                              ],
                            ),
                    ),
                    _sheetFooter(
                      sheetContext,
                      onCancel: () => Navigator.of(sheetContext).pop(false),
                      onSave: () {
                        if (name.text.trim().isEmpty) {
                          setSheetState(
                            () => nameError = _t('Nama dan nomor wajib diisi.'),
                          );
                          return;
                        }
                        Navigator.of(sheetContext).pop(true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
    if (n.isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/suppliers',
            {'name': n, if (p.isNotEmpty) 'phone': p, if (nt.isNotEmpty) 'notes': nt},
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Supplier ditambahkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSupplier(Map<String, dynamic> supplier) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus supplier?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${supplier['name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              UiText.t(
                dialogContext,
                'Supplier akan dihapus permanen.',
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'accounts/${widget.accountId}/suppliers/${supplier['supplier_id']}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Supplier dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createPurchase() async {
    final note = TextEditingController();
    final itemName = TextEditingController();
    final itemQty = TextEditingController(text: '1');
    final itemCost = TextEditingController();
    int? supplierId;
    String? formError;
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 560,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final scheme = _Scheme(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final landscape = media.width > media.height;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;

          final supplierField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _fieldLabel(sheetContext, _t('Supplier (opsional)')),
              ComboBox<int?>(
                value: supplierId,
                isExpanded: true,
                placeholder: Text(_t('Tanpa supplier')),
                items: [
                  ComboBoxItem<int?>(
                    value: null,
                    child: Text(_t('Tanpa supplier')),
                  ),
                  ..._suppliers.map(
                    (s) => ComboBoxItem<int?>(
                      value: s['supplier_id'] as int,
                      child: Text('${s['name'] ?? ''}'),
                    ),
                  ),
                ],
                onChanged: (value) =>
                    setSheetState(() => supplierId = value),
              ),
            ],
          );
          final itemNameField = _textField(
            context: sheetContext,
            label: _t('Nama barang (1 item)'),
            controller: itemName,
            icon: FluentIcons.package,
            onChanged: () {
              if (formError != null) setSheetState(() => formError = null);
            },
          );
          final itemQtyField = _textField(
            context: sheetContext,
            label: _t('Jumlah'),
            controller: itemQty,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
          );
          final itemCostField = _textField(
            context: sheetContext,
            label: _t('Harga satuan'),
            controller: itemCost,
            keyboardType: TextInputType.number,
            icon: FluentIcons.money,
          );
          final noteField = _textField(
            context: sheetContext,
            label: _t('Catatan (opsional)'),
            controller: note,
            icon: FluentIcons.edit,
          );

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sheetHandle(sheetContext),
                    _sheetHeader(
                      sheetContext,
                      icon: FluentIcons.package,
                      title: _t('Buat purchase order'),
                      onClose: () => Navigator.of(sheetContext).pop(false),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (landscape)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      supplierField,
                                      const SizedBox(height: 8),
                                      itemNameField,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: itemQtyField),
                                          const SizedBox(width: 8),
                                          Expanded(child: itemCostField),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      noteField,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            supplierField,
                            const SizedBox(height: 8),
                            itemNameField,
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: itemQtyField),
                                const SizedBox(width: 8),
                                Expanded(child: itemCostField),
                              ],
                            ),
                            const SizedBox(height: 8),
                            noteField,
                          ],
                          if (formError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                formError!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _sheetFooter(
                      sheetContext,
                      onCancel: () => Navigator.of(sheetContext).pop(false),
                      onSave: () {
                        final qty = double.tryParse(itemQty.text.trim()) ?? 0;
                        final cost = double.tryParse(itemCost.text.trim()) ?? -1;
                        if (itemName.text.trim().isEmpty ||
                            qty <= 0 ||
                            cost < 0) {
                          setSheetState(
                            () => formError = _t(
                              'Item purchase order belum lengkap.',
                            ),
                          );
                          return;
                        }
                        Navigator.of(sheetContext).pop(true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
    if (n.isEmpty || qty <= 0 || cost < 0) return;
    setState(() => _busy = true);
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
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Purchase order dibuat.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _receive(Map<String, dynamic> purchase) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = _Scheme(dialogContext);
        return AppAlertDialog(
          title: Row(
            children: [
              Icon(FluentIcons.package, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Terima barang'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${purchase['code'] ?? ''} · ${purchase['supplier_name'] ?? _t('Tanpa supplier')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.06),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        FluentIcons.info,
                        size: 12,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        UiText.t(
                          dialogContext,
                          'Stok barang akan ditambah, harga modal diperbarui, dan pembelian dicatat sebagai pengeluaran.',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.check_mark, size: 14),
                  const SizedBox(width: 5),
                  Text(UiText.t(dialogContext, 'Terima barang')),
                ],
              ),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'purchases/${purchase['purchase_id']}/receive',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Pembelian diterima.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _supplierCard(BuildContext context, Map<String, dynamic> s) {
    final scheme = _Scheme(context);
    final phone = '${s['phone'] ?? ''}'.trim();
    final notes = '${s['notes'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              FluentIcons.delivery_truck,
              size: 14,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${s['name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (phone.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(
                          FluentIcons.phone,
                          size: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            phone,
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
                  ),
                if (notes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      notes,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Tooltip(
            message: _t('Hapus'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _deleteSupplier(s),
              icon: Icon(
                FluentIcons.delete,
                size: 15,
                color: scheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _purchaseCard(BuildContext context, Map<String, dynamic> p) {
    final scheme = _Scheme(context);
    final received = '${p['status']}' == 'received';
    final statusColor = received ? scheme.success : scheme.warning;
    final currency = '${p['currency_code'] ?? p['currency'] ?? 'IDR'}';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 9, 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    statusColor.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  received
                      ? FluentIcons.check_mark
                      : FluentIcons.package,
                  size: 14,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${p['code'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${p['supplier_name'] ?? _t('Tanpa supplier')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatMoney(currency, (p['total'] as num?) ?? 0),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        statusColor.withValues(alpha: 0.12),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      received ? _t('Diterima') : _t('Draft'),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (!received) ...[
            const SizedBox(height: 7),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SizedBox(
                height: 30,
                child: FilledButton(
                  onPressed: _busy ? null : () => _receive(p),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.check_mark, size: 12),
                      const SizedBox(width: 4),
                      Text(
                        _t('Terima barang'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyState(
    BuildContext context, {
    required IconData icon,
    required String message,
    required String cta,
    required VoidCallback onCta,
  }) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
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
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: 34,
            child: FilledButton(
              onPressed: _busy ? null : onCta,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 5),
                  Text(
                    cta,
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
    );
  }

  Widget _errorState(BuildContext context) {
    final scheme = _Scheme(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                FluentIcons.error_badge,
                size: 21,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              _t('Gagal memuat data.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      _t('Coba lagi'),
                      style: const TextStyle(
                        fontSize: 12,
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
    );
  }

  Widget _tabButton(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = _Scheme(context);
    return Expanded(
      child: SizedBox(
        height: 30,
        child: Button(
          onPressed: onTap,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              selected ? scheme.primary : Colors.transparent,
            ),
            foregroundColor: WidgetStatePropertyAll(
              selected
                  ? scheme.primary.basedOnLuminance()
                  : scheme.onSurfaceVariant,
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final twoCol = width >= 640 &&
              (width > constraints.maxHeight || width >= 760);
          const gap = 8.0;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final cardWidth = twoCol
                        ? (box.maxWidth - gap) / 2
                        : box.maxWidth;
                    if (_tab == 0) {
                      if (_suppliers.isEmpty) {
                        return Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: twoCol
                                ? (box.maxWidth < 420
                                    ? box.maxWidth
                                    : 420)
                                : box.maxWidth,
                            child: _emptyState(
                              context,
                              icon: FluentIcons.delivery_truck,
                              message: _t('Belum ada supplier.'),
                              cta: _t('Tambah supplier'),
                              onCta: _addSupplier,
                            ),
                          ),
                        );
                      }
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final s in _suppliers)
                            SizedBox(
                              width: cardWidth,
                              child: _supplierCard(context, s),
                            ),
                        ],
                      );
                    }
                    if (_purchases.isEmpty) {
                      return Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          width: twoCol
                              ? (box.maxWidth < 420
                                  ? box.maxWidth
                                  : 420)
                              : box.maxWidth,
                          child: _emptyState(
                            context,
                            icon: FluentIcons.package,
                            message: _t('Belum ada purchase order.'),
                            cta: _t('Buat purchase order'),
                            onCta: _createPurchase,
                          ),
                        ),
                      );
                    }
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final p in _purchases)
                          SizedBox(
                            width: cardWidth,
                            child: _purchaseCard(context, p),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      );
    }

    final tabLabel = _tab == 0 ? _t('Tambah supplier') : _t('Buat purchase order');
    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        leading: businessBackButton(context),
        title: Text(
          _t('Supplier & pembelian'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: tabLabel,
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy || _loading
                  ? null
                  : (_tab == 0 ? _addSupplier : _createPurchase),
              icon: const Icon(FluentIcons.add, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(42),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Container(
              height: 36,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  _tabButton(
                    context,
                    label: '${_t('Supplier')} (${_suppliers.length})',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 3),
                  _tabButton(
                    context,
                    label: '${_t('Pembelian')} (${_purchases.length})',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: body(),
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
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get warning => palette.warningStrong;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
