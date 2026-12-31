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
  bool _busy = false;
  Object? _error;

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

  String? _filterName() {
    final id = _serviceFilter;
    if (id == null) return null;
    for (final item in _tracked) {
      if (item['service_id'] == id) return '${item['name'] ?? ''}';
    }
    return '#$id';
  }

  Widget _dialogField(
    BuildContext context,
    String label,
    Widget field, {
    String? helper,
    String? errorText,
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
        field,
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              errorText,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
        if (helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              helper,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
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
    String? countedError;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final selected = _tracked.firstWhere(
            (item) => item['service_id'] == serviceId,
            orElse: () => _tracked.first,
          );
          final scheme = _Scheme(dialogContext);
          return AppAlertDialog(
            title: Row(
              children: [
                Icon(
                  FluentIcons.check_list,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    UiText.t(dialogContext, 'Stok opname'),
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
                  _dialogField(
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
                          countedError = null;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  _dialogField(
                    dialogContext,
                    UiText.t(dialogContext, 'Stok fisik'),
                    TextBox(
                      controller: counted,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      prefix: const Padding(
                        padding: EdgeInsetsDirectional.only(start: 10),
                        child: Icon(FluentIcons.package, size: 15),
                      ),
                      suffix: countedError == null
                          ? null
                          : Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(end: 8),
                              child: Icon(
                                FluentIcons.error_badge,
                                size: 15,
                                color: scheme.error,
                              ),
                            ),
                      onChanged: (_) {
                        if (countedError != null) {
                          setDialogState(() => countedError = null);
                        }
                      },
                    ),
                    errorText: countedError,
                    helper:
                        '${UiText.t(dialogContext, 'Stok sistem')}: ${selected['stock_quantity'] ?? 0}',
                  ),
                  const SizedBox(height: 10),
                  _dialogField(
                    dialogContext,
                    UiText.t(dialogContext, 'Catatan (opsional)'),
                    TextBox(
                      controller: note,
                      maxLength: 200,
                      style: const TextStyle(fontSize: 13),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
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
                onPressed: () {
                  final parsed = int.tryParse(counted.text.trim());
                  if (parsed == null || parsed < 0) {
                    setDialogState(
                      () => countedError = UiText.t(
                        dialogContext,
                        'Jumlah fisik harus angka ≥ 0.',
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
    final countedValue = int.tryParse(counted.text.trim());
    final noteValue = note.text.trim();
    counted.dispose();
    note.dispose();
    if (saved != true || !mounted) return;
    if (countedValue == null || countedValue < 0) return;
    setState(() => _busy = true);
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
      await _load(silent: true);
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFilter() async {
    final value = await showAppSheet<int>(
      context: context,
      isScrollControlled: true,
      maxWidth: 460,
      builder: (sheetContext) {
        final scheme = _Scheme(sheetContext);
        final theme = FluentTheme.of(sheetContext);
        final media = MediaQuery.sizeOf(sheetContext);

        Widget tile({
          required int value,
          required String label,
          required bool selected,
        }) {
          return SizedBox(
            height: 40,
            child: Button(
              onPressed: () => Navigator.of(sheetContext).pop(value),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                foregroundColor: WidgetStatePropertyAll(
                  selected ? scheme.primary : scheme.onSurface,
                ),
                backgroundColor: WidgetStatePropertyAll(
                  selected
                      ? Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.14),
                          scheme.surfaceContainerHigh,
                        )
                      : scheme.surfaceContainerHigh,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: selected
                          ? scheme.primary.withValues(alpha: 0.55)
                          : scheme.outlineVariant,
                    ),
                  ),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.start,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(
                        FluentIcons.check_mark,
                        size: 13,
                        color: scheme.primary,
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.height * 0.78),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.resources.dividerStrokeColorDefault,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 6, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            scheme.primary.withValues(alpha: 0.12),
                            scheme.surfaceContainerHigh,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          FluentIcons.filter,
                          size: 15,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          UiText.t(sheetContext, 'Filter produk'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        iconButtonMode: IconButtonMode.small,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(FluentIcons.cancel, size: 17),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(
                      12,
                      0,
                      12,
                      10 + MediaQuery.viewPaddingOf(sheetContext).bottom,
                    ),
                    children: [
                      tile(
                        value: -1,
                        label: UiText.t(sheetContext, 'Semua produk'),
                        selected: _serviceFilter == null,
                      ),
                      for (final item in _tracked) ...[
                        const SizedBox(height: 5),
                        tile(
                          value: item['service_id'] as int,
                          label: '${item['name'] ?? ''}',
                          selected:
                              _serviceFilter == item['service_id'] as int,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (value == null || !mounted) return;
    setState(() => _serviceFilter = value == -1 ? null : value);
    await _load();
  }

  Widget _movementCard(BuildContext context, Map<String, dynamic> item) {
    final scheme = _Scheme(context);
    final delta = (item['delta'] as num?)?.toInt() ?? 0;
    final positive = delta >= 0;
    final statusColor = positive ? scheme.success : scheme.error;
    final note = '${item['note'] ?? ''}'.trim();
    final actor = '${item['actor_name'] ?? ''}'.trim();
    final detailParts = [
      if (note.isNotEmpty) note,
      if (actor.isNotEmpty) actor,
    ];
    final type = '${item['type'] ?? ''}';

    return Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                statusColor.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              positive ? FluentIcons.add : FluentIcons.remove,
              size: 15,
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
                  '${item['service_name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.1),
                          scheme.surfaceContainerHigh,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _typeLabel(type),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        timeAgo('${item['created_at'] ?? ''}'),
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
                if (detailParts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      detailParts.join(' · '),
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
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                statusColor.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${positive ? '+' : ''}$delta',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = _Scheme(context);
    final filterName = _filterName();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.package,
              size: 21,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            UiText.t(context, 'Belum ada mutasi stok.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (filterName != null) ...[
            const SizedBox(height: 9),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                onPressed: () {
                  setState(() => _serviceFilter = null);
                  _load();
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.cancel, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      UiText.t(context, 'Semua produk'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_tracked.isNotEmpty) ...[
            const SizedBox(height: 9),
            SizedBox(
              height: 34,
              child: FilledButton(
                onPressed: _busy ? null : _opname,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.check_list, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      UiText.t(context, 'Stok opname'),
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
    final filterName = _filterName();

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final twoCol = constraints.maxWidth >= 640 &&
              (constraints.maxWidth > constraints.maxHeight ||
                  constraints.maxWidth >= 760);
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
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FluentIcons.package,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${UiText.t(context, 'Mutasi stok')} (${_items.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (_busy)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: ProgressRing(strokeWidth: 2),
                              ),
                          ],
                        ),
                        if (filterName != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.primary.withValues(alpha: 0.1),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  FluentIcons.filter,
                                  size: 12,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    '${UiText.t(context, 'Filter produk')}: $filterName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: UiText.t(context, 'Semua produk'),
                                  child: IconButton(
                                    iconButtonMode: IconButtonMode.small,
                                    onPressed: () {
                                      setState(() => _serviceFilter = null);
                                      _load();
                                    },
                                    icon: Icon(
                                      FluentIcons.cancel,
                                      size: 14,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        if (_items.isEmpty)
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: box.maxWidth < 420
                                  ? box.maxWidth
                                  : 420,
                              child: _emptyState(context),
                            ),
                          )
                        else
                          Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final item in _items)
                                SizedBox(
                                  width: cardWidth,
                                  child: _movementCard(context, item),
                                ),
                            ],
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

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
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
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Filter produk'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : _openFilter,
              icon: Icon(
                FluentIcons.filter,
                size: 18,
                color: _serviceFilter != null
                    ? scheme.primary
                    : scheme.onSurface,
              ),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Stok opname'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : _opname,
              icon: const Icon(FluentIcons.check_list, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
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
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
