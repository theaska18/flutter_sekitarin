import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';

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
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _monthKey =>
      '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() => _loading = true);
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
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _editTax(double current) async {
    final controller = TextEditingController(text: '${current.round()}');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Persentase pajak (%)')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '0–50',
            isDense: true,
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
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Pengaturan faktur pajak')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: prefix,
                textCapitalization: TextCapitalization.characters,
                maxLength: 20,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Awalan nomor faktur'),
                  hintText: 'INV',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: taxId,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'NPWP / nomor pajak'),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                UiText.t(
                  dialogContext,
                  'Nomor faktur dibuat otomatis: AWALAN/YYYYMM/ID_ORDER. PPN mengikuti persentase pajak di Keuangan.',
                ),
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
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(UiText.t(context, 'Pengaturan faktur disimpan.')),
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _addExpense() async {
    final category = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Tambah pengeluaran')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: category,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Kategori'),
                    hintText: UiText.t(dialogContext, 'Bahan baku, listrik, sewa…'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Nominal'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Catatan (opsional)'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: momentMinYear,
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setDialogState(() => date = picked);
                    }
                  },
                  icon: const Icon(Icons.event_outlined, size: 17),
                  label: Text(
                    '${UiText.t(dialogContext, 'Tanggal')}: '
                    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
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
    final body = {
      'category': category.text.trim().isEmpty ? 'Umum' : category.text.trim(),
      'amount': double.tryParse(
            amount.text.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.'),
          ) ??
          0,
      'note': note.text.trim(),
      'expense_date':
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    };
    category.dispose();
    amount.dispose();
    note.dispose();
    if (saved != true || !mounted) return;
    if ((body['amount'] as num) <= 0) {
      showErrorSnack(context, UiText.t(context, 'Nominal harus lebih dari 0.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/finance/expenses',
            body,
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteExpense(Map<String, dynamic> expense) async {
    try {
      await context.read<AuthStore>().api.delete(
            'finance/expenses/${expense['expense_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _exportCsv() async {
    final data = _data;
    if (data == null) return;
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
      for (final raw in (data['expenses'] is List ? data['expenses'] as List : const []))
        if (raw is Map)
          [
            '${raw['expense_date'] ?? ''}',
            '${raw['category'] ?? ''}',
            '${raw['amount'] ?? 0}',
            '${raw['note'] ?? ''}',
          ],
      [],
      ['Kode order', 'Status', 'Metode', 'Status bayar', 'Total', 'Komisi', 'Dibuat'],
      for (final raw in (data['orders'] is List ? data['orders'] as List : const []))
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Keuangan diekspor.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _metricCard(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = _data;
    final currency = '${data?['currency'] ?? 'IDR'}';
    final summary = data?['summary'] is Map
        ? Map<String, dynamic>.from(data!['summary'] as Map)
        : const <String, dynamic>{};
    final expenses = data?['expenses'] is List
        ? data!['expenses'] as List
        : const [];
    final taxPercent = (data?['tax_percent'] as num?)?.toDouble() ?? 0;
    final monthLabel = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    final net = summary['net_profit'] as num? ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Keuangan')
              : '${UiText.t(context, 'Keuangan')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Ekspor CSV'),
            onPressed: data == null ? null : _exportCsv,
            icon: const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : data == null
              ? Center(
                  child: TextButton(
                    onPressed: _load,
                    child: Text(UiText.t(context, 'Coba lagi')),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Row(
                        children: [
                          IconButton(
                            onPressed: () {
                              setState(() => _month =
                                  DateTime(_month.year, _month.month - 1));
                              _load();
                            },
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: Center(
                              child: Text(
                                monthLabel,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() => _month =
                                  DateTime(_month.year, _month.month + 1));
                              _load();
                            },
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      GridView.count(
                        crossAxisCount:
                            MediaQuery.sizeOf(context).width >= 700 ? 4 : 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.2,
                        children: [
                          _metricCard(
                            context,
                            UiText.t(context, 'Pendapatan kotor'),
                            formatMoney(
                              currency,
                              summary['gross_revenue'] as num? ?? 0,
                            ),
                          ),
                          _metricCard(
                            context,
                            UiText.t(context, 'Komisi platform'),
                            formatMoney(
                              currency,
                              summary['platform_fee'] as num? ?? 0,
                            ),
                          ),
                          _metricCard(
                            context,
                            UiText.t(context, 'Pengeluaran'),
                            formatMoney(
                              currency,
                              summary['expense_total'] as num? ?? 0,
                            ),
                          ),
                          _metricCard(
                            context,
                            UiText.t(context, 'Laba bersih'),
                            formatMoney(currency, net),
                            color: net >= 0
                                ? context.sekitar.success
                                : scheme.error,
                          ),
                          _metricCard(
                            context,
                            '${UiText.t(context, 'Refund')}',
                            formatMoney(
                              currency,
                              summary['refund_total'] as num? ?? 0,
                            ),
                          ),
                          _metricCard(
                            context,
                            UiText.t(context, 'Komisi staf'),
                            formatMoney(
                              currency,
                              summary['staff_commission_total'] as num? ?? 0,
                            ),
                          ),
                          _metricCard(
                            context,
                            '${UiText.t(context, 'Pajak (estimasi)')} · ${taxPercent.round()}%',
                            formatMoney(
                              currency,
                              summary['tax_amount'] as num? ?? 0,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: () => _editTax(taxPercent),
                            icon: const Icon(Icons.percent, size: 16),
                            label: Text(UiText.t(context, 'Atur pajak (%)')),
                          ),
                          TextButton.icon(
                            onPressed: _editInvoiceSettings,
                            icon: const Icon(Icons.receipt_long_outlined, size: 16),
                            label: Text(
                              UiText.t(context, 'Pengaturan faktur pajak'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              UiText.t(context, 'Pengeluaran'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addExpense,
                            icon: const Icon(Icons.add, size: 17),
                            label: Text(UiText.t(context, 'Tambah pengeluaran')),
                          ),
                        ],
                      ),
                      if (expenses.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Center(
                            child: Text(
                              UiText.t(context, 'Belum ada pengeluaran.'),
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        Card(
                          margin: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final raw in expenses)
                                if (raw is Map)
                                  ListTile(
                                    dense: true,
                                    title: Text(
                                      '${raw['category'] ?? ''}${'${raw['note'] ?? ''}'.trim().isEmpty ? '' : ' · ${raw['note']}'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    subtitle: Text(
                                      '${raw['expense_date'] ?? ''}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          formatMoney(
                                            currency,
                                            raw['amount'] as num? ?? 0,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: scheme.error,
                                          ),
                                          onPressed: () => _deleteExpense(
                                            Map<String, dynamic>.from(raw),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

final DateTime momentMinYear = DateTime(2000, 1, 1);
