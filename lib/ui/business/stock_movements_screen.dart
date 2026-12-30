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

/// Stock mutation ledger for a business account.
class StockMovementsScreen extends StatefulWidget {
  const StockMovementsScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<StockMovementsScreen> createState() => _StockMovementsScreenState();
}

class _StockMovementsScreenState extends State<StockMovementsScreen> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _tracked = [];
  int? _serviceFilter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get(
        'accounts/${widget.accountId}/stock-movements',
        query: _serviceFilter == null ? null : {'service_id': '$_serviceFilter'},
        accountId: '${widget.accountId}',
      );
      if (_tracked.isEmpty) {
        try {
          final tracked = await api.get(
                'accounts/${widget.accountId}/stock-opname',
                accountId: '${widget.accountId}',
              );
          if (tracked is Map && tracked['data'] is List) {
            _tracked = (tracked['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        } catch (_) {}
      }
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _typeLabel(String type) {
    return switch (type) {
      'order' => UiText.t(context, 'Order'),
      'pos' => UiText.t(context, 'Kasir'),
      'void' => UiText.t(context, 'Void'),
      'in' => UiText.t(context, 'Masuk'),
      'out' => UiText.t(context, 'Keluar'),
      'opname' => UiText.t(context, 'Opname'),
      _ => UiText.t(context, 'Penyesuaian'),
    };
  }

  Future<void> _opname() async {
    if (_tracked.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Belum ada produk berstok.'));
      return;
    }
    var serviceId = _tracked.first['service_id'] as int;
    final counted = TextEditingController(
      text: '${_tracked.first['stock_quantity'] ?? 0}',
    );
    final note = TextEditingController();
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final selected = _tracked.firstWhere(
            (item) => item['service_id'] == serviceId,
            orElse: () => _tracked.first,
          );
          return AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Stok opname')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _field(
                    dialogContext,
                    UiText.t(dialogContext, 'Produk'),
                    ComboBox<int>(
                      value: serviceId,
                      isExpanded: true,
                      items: [
                        for (final item in _tracked)
                          ComboBoxItem<int>(
                            value: item['service_id'] as int,
                            child: Text(
                              '${item['name'] ?? ''} (${item['stock_quantity'] ?? 0})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          serviceId = value;
                          final item = _tracked.firstWhere(
                            (e) => e['service_id'] == value,
                            orElse: () => _tracked.first,
                          );
                          counted.text = '${item['stock_quantity'] ?? 0}';
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  _field(
                    dialogContext,
                    UiText.t(dialogContext, 'Stok fisik'),
                    TextBox(
                      controller: counted,
                      keyboardType: TextInputType.number,
                    ),
                    helper:
                        '${UiText.t(dialogContext, 'Stok sistem')}: ${selected['stock_quantity'] ?? 0}',
                  ),
                  const SizedBox(height: 8),
                  _field(
                    dialogContext,
                    UiText.t(dialogContext, 'Catatan (opsional)'),
                    TextBox(controller: note, maxLength: 200),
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
      ),
    );
    final countedValue = int.tryParse(counted.text.trim());
    final noteValue = note.text.trim();
    counted.dispose();
    note.dispose();
    if (saved != true || !mounted) return;
    if (countedValue == null || countedValue < 0) {
      showErrorSnack(context, UiText.t(context, 'Jumlah fisik harus angka ≥ 0.'));
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/stock-opname',
            {
              'service_id': serviceId,
              'counted_quantity': countedValue,
              'note': noteValue,
            },
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        final delta = (data['delta'] as num?)?.toInt() ?? 0;
        showAppToast(
          context,
          delta == 0
              ? UiText.t(context, 'Stok sudah sesuai.')
              : UiText.t(context, 'Stok disesuaikan: {0}', [
                  '${delta > 0 ? '+' : ''}$delta',
                ]),
        );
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
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Mutasi stok')
              : '${UiText.t(context, 'Mutasi stok')} · ${widget.accountName}',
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
            message: UiText.t(context, 'Filter produk'),
            child: IconButton(
              icon: const Icon(FluentIcons.filter),
              onPressed: () async {
                final value = await _showActionMenu<int>(
                  context,
                  [
                    (
                      value: -1,
                      child: Text(UiText.t(context, 'Semua produk')),
                    ),
                    for (final item in _tracked)
                      (
                        value: item['service_id'] as int,
                        child: Text(
                          '${item['name'] ?? ''}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                );
                if (value == null || !mounted) return;
                setState(() => _serviceFilter = value == -1 ? null : value);
                _load();
              },
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Stok opname'),
            child: IconButton(
              onPressed: _opname,
              icon: const Icon(FluentIcons.check_list),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _items.isEmpty
              ? Center(
                  child: Text(
                    UiText.t(context, 'Belum ada mutasi stok.'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final delta = (item['delta'] as num?)?.toInt() ?? 0;
                      final positive = delta >= 0;
                      return ListTile(
                        leading: Icon(
                          positive
                              ? FluentIcons.add
                              : FluentIcons.remove,
                          size: 20,
                          color: positive
                              ? context.sekitar.success
                              : scheme.error,
                        ),
                        title: Text(
                          '${item['service_name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          [
                            _typeLabel('${item['type'] ?? ''}'),
                            if ('${item['note'] ?? ''}'.trim().isNotEmpty)
                              '${item['note']}',
                            if ('${item['actor_name'] ?? ''}'.trim().isNotEmpty)
                              '${item['actor_name']}',
                            timeAgo('${item['created_at'] ?? ''}'),
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Text(
                          '${positive ? '+' : ''}$delta',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: positive
                                ? context.sekitar.success
                                : scheme.error,
                          ),
                        ),
                      );
                    },
                  ),
    );
  }
}

Widget _field(
  BuildContext context,
  String label,
  Widget field, {
  String? helper,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      field,
      if (helper != null) ...[
        const SizedBox(height: 3),
        Text(
          helper,
          style: TextStyle(
            fontSize: 11,
            color: FluentTheme.of(context).resources.textFillColorSecondary,
          ),
        ),
      ],
    ],
  );
}

Future<T?> _showActionMenu<T>(
  BuildContext context,
  List<({T value, Widget child})> items,
) {
  return showAppSheet<T>(
    context: context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              ListTile(
                title: item.child,
                onPressed: () => Navigator.of(sheetContext).pop(item.value),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get error => palette.danger;
}
