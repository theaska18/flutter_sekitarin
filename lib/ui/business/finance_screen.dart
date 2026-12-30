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
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Persentase pajak (%)')),
        content: TextBox(
          controller: controller,
          keyboardType: TextInputType.number,
          placeholder: '0–50',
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
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Pengaturan faktur pajak')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _labeledField(
                UiText.t(dialogContext, 'Awalan nomor faktur'),
                prefix,
                hint: 'INV',
                textCapitalization: TextCapitalization.characters,
                maxLength: 20,
              ),
              const SizedBox(height: 4),
              _labeledField(
                UiText.t(dialogContext, 'NPWP / nomor pajak'),
                taxId,
                maxLength: 40,
              ),
              const SizedBox(height: 4),
              Text(
                UiText.t(
                  dialogContext,
                  'Nomor faktur dibuat otomatis: AWALAN/YYYYMM/ID_ORDER. PPN mengikuti persentase pajak di Keuangan.',
                ),
                style: TextStyle(
                  fontSize: 11,
                  color: _Scheme(dialogContext).onSurfaceVariant,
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
        showAppToast(context, UiText.t(context, 'Pengaturan faktur disimpan.'));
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
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Tambah pengeluaran')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _labeledField(
                  UiText.t(dialogContext, 'Kategori'),
                  category,
                  hint: UiText.t(dialogContext, 'Bahan baku, listrik, sewa…'),
                ),
                const SizedBox(height: 8),
                _labeledField(
                  UiText.t(dialogContext, 'Nominal'),
                  amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 8),
                _labeledField(
                  UiText.t(dialogContext, 'Catatan (opsional)'),
                  note,
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await _pickDate(
                      context: context,
                      initialDate: date,
                      firstDate: momentMinYear,
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setDialogState(() => date = picked);
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.event, size: 17),
                      const SizedBox(width: 6),
                      Text(
                        '${UiText.t(dialogContext, 'Tanggal')}: '
                        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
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
        showAppToast(context, UiText.t(context, 'Keuangan diekspor.'));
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
    final scheme = _Scheme(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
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
    final scheme = _Scheme(context);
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
    return AppScaffold(
      appBar: AppBar(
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
              onPressed: _load,
              icon: const Icon(FluentIcons.refresh),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Ekspor CSV'),
            child: IconButton(
              onPressed: data == null ? null : _exportCsv,
              icon: const Icon(FluentIcons.download),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : data == null
              ? Center(
                  child: Button(
                    onPressed: _load,
                    child: Text(UiText.t(context, 'Coba lagi')),
                  ),
                )
              : ListView(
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
                            icon: const Icon(FluentIcons.chevron_left),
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
                            icon: const Icon(FluentIcons.chevron_right),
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
                            UiText.t(context, 'Refund'),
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
                          Button(
                            onPressed: () => _editTax(taxPercent),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(FluentIcons.calculator_percentage, size: 16),
                                const SizedBox(width: 6),
                                Text(UiText.t(context, 'Atur pajak (%)')),
                              ],
                            ),
                          ),
                          Button(
                            onPressed: _editInvoiceSettings,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(FluentIcons.receipt_check, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  UiText.t(context, 'Pengaturan faktur pajak'),
                                ),
                              ],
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
                          Button(
                            onPressed: _addExpense,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(FluentIcons.add, size: 17),
                                const SizedBox(width: 6),
                                Text(UiText.t(context, 'Tambah pengeluaran')),
                              ],
                            ),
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
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final raw in expenses)
                                if (raw is Map)
                                  ListTile(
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
                                          icon: Icon(
                                            FluentIcons.delete,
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
    );
  }
}

final DateTime momentMinYear = DateTime(2000, 1, 1);

Widget _labeledField(
  String label,
  TextEditingController controller, {
  String? hint,
  TextInputType? keyboardType,
  int? maxLength,
  TextCapitalization textCapitalization = TextCapitalization.none,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      TextBox(
        controller: controller,
        placeholder: hint,
        keyboardType: keyboardType,
        maxLength: maxLength,
        textCapitalization: textCapitalization,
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
    builder: (dialogContext) => AppAlertDialog(
      title: Text(UiText.t(dialogContext, 'Tanggal')),
      content: SizedBox(
        width: 320,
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
    ),
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
