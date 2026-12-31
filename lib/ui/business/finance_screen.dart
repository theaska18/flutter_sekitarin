import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Monthly business finance: P&L summary, expenses, tax estimate, CSV export.
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  bool _exporting = false;
  Object? _error;
  Map<String, dynamic>? _data;

  static const _monthKeys = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _monthKey =>
      '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';

  String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/finance/summary',
            query: {'month': _monthKey},
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _data = data is Map ? Map<String, dynamic>.from(data) : null;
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

  Future<void> _editTax(double current) async {
    final controller = TextEditingController(text: '${current.round()}');
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = _Scheme(dialogContext);
        return AppAlertDialog(
          title: Row(
            children: [
              Icon(
                FluentIcons.calculator_percentage,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Atur pajak (%)'),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  UiText.t(dialogContext, 'Persentase pajak (%)'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextBox(
                controller: controller,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 13),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                prefix: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 10),
                  child: Icon(FluentIcons.calculator_percentage, size: 15),
                ),
                suffix: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Text(
                    '%',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                placeholder: '0–50',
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
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        );
      },
    );
    final value = double.tryParse(controller.text.trim()) ?? current;
    controller.dispose();
    if (saved != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/finance/tax',
            {'tax_percent': value.clamp(0, 50)},
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _editInvoiceSettings() async {
    Map<String, dynamic> settings = const {};
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/invoice-settings',
            accountId: '${widget.accountId}',
          );
      if (data is Map && data['settings'] is Map) {
        settings = Map<String, dynamic>.from(data['settings'] as Map);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    final prefix = TextEditingController(
      text: '${settings['invoice_prefix'] ?? 'INV'}',
    );
    final taxId = TextEditingController(text: '${settings['tax_id'] ?? ''}');
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = _Scheme(dialogContext);
        final media = MediaQuery.sizeOf(dialogContext);
        final landscape = media.width > media.height;
        final prefixField = _dialogField(
          dialogContext,
          UiText.t(dialogContext, 'Awalan nomor faktur'),
          prefix,
          hint: 'INV',
          textCapitalization: TextCapitalization.characters,
          maxLength: 20,
          icon: FluentIcons.edit,
        );
        final taxIdField = _dialogField(
          dialogContext,
          UiText.t(dialogContext, 'NPWP / nomor pajak'),
          taxId,
          maxLength: 40,
          icon: FluentIcons.receipt_check,
        );
        return AppAlertDialog(
          title: Row(
            children: [
              Icon(
                FluentIcons.receipt_check,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Pengaturan faktur pajak'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (landscape)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: prefixField),
                      const SizedBox(width: 10),
                      Expanded(child: taxIdField),
                    ],
                  )
                else ...[
                  prefixField,
                  const SizedBox(height: 6),
                  taxIdField,
                ],
                const SizedBox(height: 8),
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
                            'Nomor faktur dibuat otomatis: AWALAN/YYYYMM/ID_ORDER. PPN mengikuti persentase pajak di Keuangan.',
                          ),
                          style: TextStyle(
                            fontSize: 10.5,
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
        );
      },
    );
    final prefixValue = prefix.text.trim();
    final taxIdValue = taxId.text.trim();
    prefix.dispose();
    taxId.dispose();
    if (saved != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/invoice-settings',
            {
              'invoice_prefix': prefixValue.isEmpty ? 'INV' : prefixValue,
              'tax_id': taxIdValue,
            },
            '${widget.accountId}',
          );
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Pengaturan faktur disimpan.'),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  double? _parseAmount(String raw) {
    final cleaned =
        raw.trim().replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.');
    return double.tryParse(cleaned);
  }

  Future<void> _addExpense() async {
    final category = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    String? amountError;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final scheme = _Scheme(dialogContext);
          final media = MediaQuery.sizeOf(dialogContext);
          final landscape = media.width > media.height;
          final categoryField = _dialogField(
            dialogContext,
            UiText.t(dialogContext, 'Kategori'),
            category,
            hint: UiText.t(dialogContext, 'Bahan baku, listrik, sewa…'),
          );
          final amountField = _dialogField(
            dialogContext,
            UiText.t(dialogContext, 'Nominal'),
            amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            icon: FluentIcons.money,
            errorText: amountError,
            onChanged: () {
              if (amountError != null) {
                setDialogState(() => amountError = null);
              }
            },
          );
          final noteField = _dialogField(
            dialogContext,
            UiText.t(dialogContext, 'Catatan (opsional)'),
            note,
            icon: FluentIcons.edit,
          );
          final dateLabel = chatDateLabel(_isoDate(date));
          final dateField = SizedBox(
            height: 40,
            child: Button(
              onPressed: () async {
                final picked = await _pickDate(
                  context: dialogContext,
                  initialDate: date,
                  firstDate: momentMinYear,
                  lastDate: now.add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setDialogState(() => date = picked);
                }
              },
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                backgroundColor: WidgetStatePropertyAll(
                  Color.alphaBlend(
                    scheme.controlFill,
                    scheme.surfaceContainerHigh,
                  ),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: scheme.outline),
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(FluentIcons.calendar, size: 15),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(dialogContext, 'Tanggal'),
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    FluentIcons.chevron_right,
                    size: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          );
          return AppAlertDialog(
            title: Row(
              children: [
                Icon(FluentIcons.money, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    UiText.t(dialogContext, 'Tambah pengeluaran'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: landscape
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              categoryField,
                              const SizedBox(height: 10),
                              amountField,
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              noteField,
                              const SizedBox(height: 10),
                              dateField,
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        categoryField,
                        const SizedBox(height: 10),
                        amountField,
                        const SizedBox(height: 10),
                        noteField,
                        const SizedBox(height: 10),
                        dateField,
                      ],
                    ),
            ),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              FilledButton(
                onPressed: () {
                  final parsed = _parseAmount(amount.text);
                  if (parsed == null || parsed <= 0) {
                    setDialogState(
                      () => amountError = UiText.t(
                        dialogContext,
                        'Nominal harus lebih dari 0.',
                      ),
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: Text(UiText.t(dialogContext, 'Simpan')),
              ),
            ],
          );
        },
      ),
    );
    final body = {
      'category': category.text.trim().isEmpty ? 'Umum' : category.text.trim(),
      'amount': _parseAmount(amount.text) ?? 0,
      'note': note.text.trim(),
      'expense_date': _isoDate(date),
    };
    category.dispose();
    amount.dispose();
    note.dispose();
    if (saved != true || !mounted) return;
    if ((body['amount'] as num) <= 0) return;
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/finance/expenses',
            body,
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Pengeluaran ditambahkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteExpense(Map<String, dynamic> expense) async {
    final currency = '${_data?['currency'] ?? 'IDR'}';
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus pengeluaran?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${expense['category'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatMoney(currency, expense['amount'] as num? ?? 0),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              UiText.t(
                dialogContext,
                'Pengeluaran akan dihapus permanen.',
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
    try {
      await context.read<AuthStore>().api.delete(
            'finance/expenses/${expense['expense_id']}',
            accountId: '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Pengeluaran dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _exportCsv() async {
    final data = _data;
    if (data == null || _exporting) return;
    setState(() => _exporting = true);
    final currency = '${data['currency'] ?? 'IDR'}';
    final summary = data['summary'] is Map
        ? Map<String, dynamic>.from(data['summary'] as Map)
        : <String, dynamic>{};
    final rows = <List<String>>[
      ['Bulan', _monthKey],
      ['Mata uang', currency],
      [
        'Pendapatan kotor',
        '${summary['gross_revenue'] ?? 0}',
      ],
      ['Komisi platform', '${summary['platform_fee'] ?? 0}'],
      ['Refund', '${summary['refund_total'] ?? 0}'],
      ['Pengeluaran', '${summary['expense_total'] ?? 0}'],
      ['Komisi staf', '${summary['staff_commission_total'] ?? 0}'],
      ['Pajak estimasi', '${summary['tax_amount'] ?? 0}'],
      ['Laba bersih', '${summary['net_profit'] ?? 0}'],
      [],
      ['Tanggal', 'Kategori', 'Nominal', 'Catatan'],
      for (final raw
          in (data['expenses'] is List ? data['expenses'] as List : const []))
        if (raw is Map)
          [
            '${raw['expense_date'] ?? ''}',
            '${raw['category'] ?? ''}',
            '${raw['amount'] ?? 0}',
            '${raw['note'] ?? ''}',
          ],
      [],
      [
        'Kode order',
        'Status',
        'Metode',
        'Status bayar',
        'Total',
        'Komisi',
        'Dibuat'
      ],
      for (final raw
          in (data['orders'] is List ? data['orders'] as List : const []))
        if (raw is Map)
          [
            '${raw['code'] ?? ''}',
            '${raw['status'] ?? ''}',
            '${raw['payment_method'] ?? ''}',
            '${raw['payment_status'] ?? ''}',
            '${raw['total'] ?? 0}',
            '${raw['platform_fee'] ?? 0}',
            '${raw['created_at'] ?? ''}',
          ],
    ];
    String cell(String value) =>
        value.contains(',') || value.contains('"') || value.contains('\n')
            ? '"${value.replaceAll('"', '""')}"'
            : value;
    final csv = rows.map((row) => row.map(cell).join(',')).join('\n');
    try {
      await Share.shareXFiles(
        [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(csv)),
            mimeType: 'text/csv',
            name: 'keuangan-$_monthKey.csv',
          ),
        ],
        subject: 'Keuangan $_monthKey',
      );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Keuangan diekspor.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? action,
  }) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _metricCard(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    final scheme = _Scheme(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsCard(
    BuildContext context, {
    required String currency,
    required double taxPercent,
    required num taxAmount,
  }) {
    final scheme = _Scheme(context);

    Widget row({
      required IconData icon,
      required String title,
      String? subtitle,
      required VoidCallback onTap,
    }) {
      return SizedBox(
        height: 42,
        child: Button(
          onPressed: onTap,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
            backgroundColor: WidgetStatePropertyAll(
              scheme.surfaceContainerHigh,
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.1),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 14, color: scheme.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                FluentIcons.chevron_right,
                size: 12,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(
            icon: FluentIcons.calculator_percentage,
            title: UiText.t(context, 'Atur pajak (%)'),
            subtitle:
                '${UiText.t(context, 'Pajak (estimasi)')} · ${taxPercent.round()}% · ${formatMoney(currency, taxAmount)}',
            onTap: () => _editTax(taxPercent),
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
            color: scheme.outlineVariant,
          ),
          row(
            icon: FluentIcons.receipt_check,
            title: UiText.t(context, 'Pengaturan faktur pajak'),
            onTap: _editInvoiceSettings,
          ),
        ],
      ),
    );
  }

  Widget _expenseCard(BuildContext context, Map<String, dynamic> raw) {
    final scheme = _Scheme(context);
    final currency = '${_data?['currency'] ?? 'IDR'}';
    final category = '${raw['category'] ?? ''}'.trim();
    final note = '${raw['note'] ?? ''}'.trim();
    final date = chatDateLabel(raw['expense_date']);

    return Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 4, 8),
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
                scheme.primary.withValues(alpha: 0.1),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              FluentIcons.receipt_check,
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
                  category.isEmpty ? '—' : category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (date.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              formatMoney(currency, raw['amount'] as num? ?? 0),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Hapus'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: () => _deleteExpense(
                Map<String, dynamic>.from(raw),
              ),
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

  Widget _expensesSection(BuildContext context, List<dynamic> expenses) {
    final scheme = _Scheme(context);
    final rows = expenses.whereType<Map>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.money,
          title:
              '${UiText.t(context, 'Pengeluaran')}${rows.isEmpty ? '' : ' (${rows.length})'}',
          action: rows.isEmpty
              ? null
              : SizedBox(
                  height: 30,
                  child: Button(
                    onPressed: _addExpense,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8),
                      ),
                      backgroundColor: WidgetStatePropertyAll(
                        Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.1),
                          scheme.surfaceContainerHigh,
                        ),
                      ),
                      foregroundColor: WidgetStatePropertyAll(scheme.primary),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.add, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          UiText.t(context, 'Tambah pengeluaran'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (rows.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      scheme.primary.withValues(alpha: 0.12),
                      scheme.surfaceContainerHigh,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    FluentIcons.receipt_check,
                    size: 19,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  UiText.t(context, 'Belum ada pengeluaran.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: 34,
                  child: FilledButton(
                    onPressed: _addExpense,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.add, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          UiText.t(context, 'Tambah pengeluaran'),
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
          )
        else
          Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _expenseCard(context, Map<String, dynamic>.from(rows[i])),
              ],
            ],
          ),
      ],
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
              UiText.t(context, 'Gagal memuat data.'),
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
                      UiText.t(context, 'Coba lagi'),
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

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final data = _data;

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null || data == null) {
        return _errorState(context);
      }
      final currency = '${data['currency'] ?? 'IDR'}';
      final summary = data['summary'] is Map
          ? Map<String, dynamic>.from(data['summary'] as Map)
          : const <String, dynamic>{};
      final expenses =
          data['expenses'] is List ? data['expenses'] as List : const [];
      final taxPercent = (data['tax_percent'] as num?)?.toDouble() ?? 0;
      final net = summary['net_profit'] as num? ?? 0;
      final monthName = UiText.t(context, _monthKeys[_month.month - 1]);

      final metricData = <(String, String, Color?)>[
        (
          UiText.t(context, 'Pendapatan kotor'),
          formatMoney(currency, summary['gross_revenue'] as num? ?? 0),
          null,
        ),
        (
          UiText.t(context, 'Komisi platform'),
          formatMoney(currency, summary['platform_fee'] as num? ?? 0),
          null,
        ),
        (
          UiText.t(context, 'Pengeluaran'),
          formatMoney(currency, summary['expense_total'] as num? ?? 0),
          null,
        ),
        (
          UiText.t(context, 'Laba bersih'),
          formatMoney(currency, net),
          net >= 0 ? scheme.success : scheme.error,
        ),
        (
          UiText.t(context, 'Refund'),
          formatMoney(currency, summary['refund_total'] as num? ?? 0),
          null,
        ),
        (
          UiText.t(context, 'Komisi staf'),
          formatMoney(currency, summary['staff_commission_total'] as num? ?? 0),
          null,
        ),
        (
          '${UiText.t(context, 'Pajak (estimasi)')} · ${taxPercent.round()}%',
          formatMoney(currency, summary['tax_amount'] as num? ?? 0),
          null,
        ),
      ];

      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
          final cols = width >= 760 ? 4 : 2;
          const gap = 8.0;
          final cardWidth = (width - 20 - gap * (cols - 1)) / cols;

          final monthNav = Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: () {
                  setState(() => _month =
                      DateTime(_month.year, _month.month - 1));
                  _load();
                },
                icon: const Icon(FluentIcons.chevron_left, size: 16),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '$monthName ${_month.year}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: () {
                  setState(() =>
                      _month = DateTime(_month.year, _month.month + 1));
                  _load();
                },
                icon: const Icon(FluentIcons.chevron_right, size: 16),
              ),
            ],
          );

          final metrics = Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final metric in metricData)
                SizedBox(
                  width: cardWidth,
                  child: _metricCard(
                    context,
                    metric.$1,
                    metric.$2,
                    color: metric.$3,
                  ),
                ),
            ],
          );

          final settingsCard = _settingsCard(
            context,
            currency: currency,
            taxPercent: taxPercent,
            taxAmount: summary['tax_amount'] as num? ?? 0,
          );
          final expensesSection = _expensesSection(context, expenses);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    monthNav,
                    const SizedBox(height: 6),
                    metrics,
                    const SizedBox(height: 10),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: settingsCard),
                          const SizedBox(width: 10),
                          Expanded(child: expensesSection),
                        ],
                      )
                    else ...[
                      settingsCard,
                      const SizedBox(height: 12),
                      expensesSection,
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Keuangan')
              : '${UiText.t(context, 'Keuangan')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Ekspor CSV'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed:
                  data == null || _exporting ? null : _exportCsv,
              icon: _exporting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : const Icon(FluentIcons.download, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body(),
    );
  }
}

final DateTime momentMinYear = DateTime(2000, 1, 1);

Widget _dialogField(
  BuildContext context,
  String label,
  TextEditingController controller, {
  String? hint,
  TextInputType? keyboardType,
  int? maxLength,
  TextCapitalization textCapitalization = TextCapitalization.none,
  IconData? icon,
  String? errorText,
  VoidCallback? onChanged,
}) {
  final scheme = _Scheme(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      TextBox(
        controller: controller,
        placeholder: hint,
        keyboardType: keyboardType,
        maxLength: maxLength,
        textCapitalization: textCapitalization,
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

Future<DateTime?> _pickDate({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  var selected = initialDate.isBefore(firstDate)
      ? firstDate
      : (initialDate.isAfter(lastDate) ? lastDate : initialDate);
  return showAppDialog<DateTime>(
    context: context,
    builder: (dialogContext) {
      final scheme = _Scheme(dialogContext);
      return AppAlertDialog(
        title: Row(
          children: [
            Icon(FluentIcons.calendar, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                UiText.t(dialogContext, 'Tanggal'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 300,
          child: DatePicker(
            selected: selected,
            startDate: firstDate,
            endDate: lastDate,
            onChanged: (d) => selected = d,
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(selected),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      );
    },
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
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get controlFill => theme.resources.controlFillColorDefault;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Brightness get brightness => theme.brightness;
}
