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
    final picked = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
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
                          icon: const Icon(FluentIcons.cancel, size: 20),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: TextBox(
                      onChanged: (v) => setSheetState(() => query = v),
                      placeholder: 'Cari bahan…',
                      prefix: const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(FluentIcons.search, size: 18),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, i) {
                        final e = filtered[i];
                        final cost = e['cost_price'];
                        return ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          title: Text('${e['name'] ?? ''}',
                              style: const TextStyle(fontSize: 13)),
                          subtitle: Text(
                            '${_t('HPP')}: '
                            '${cost is num ? _money(cost) : '-'} / ${e['unit'] ?? ''}',
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          trailing: const Icon(FluentIcons.add, size: 18),
                          onPressed: () =>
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
    final value = await showAppDialog<double>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text('${item['name'] ?? ''}'),
        content: _labeledField(
          '${_t('Jumlah bahan')} (${item['unit'] ?? ''})',
          controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (v) =>
              Navigator.of(dialogContext).pop(double.tryParse(v.replaceAll(',', '.'))),
        ),
        actions: [
          Button(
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
        showAppToast(context, _t('Resep disimpan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final hpp = _hpp;
    final margin = _effectivePrice - hpp;
    final marginPct =
        _effectivePrice > 0 ? (margin / _effectivePrice * 100) : 0.0;
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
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
          Button(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(_t('Simpan')),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
                children: [
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: EdgeInsets.zero,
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
                      Button(
                        onPressed: _addIngredient,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.add, size: 16),
                            const SizedBox(width: 6),
                            Text(_t('Tambah bahan'),
                                style: const TextStyle(fontSize: 11.5)),
                          ],
                        ),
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
                        padding: EdgeInsets.zero,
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
                              Button(
                                onPressed: () => _editQuantity(item),
                                child: Text(
                                  '${qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2)} '
                                  '${item['unit'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              Tooltip(
                                message: _t('Hapus bahan'),
                                child: IconButton(
                                  icon: Icon(FluentIcons.cancel,
                                      size: 18, color: scheme.error),
                                  onPressed: () =>
                                      setState(() => _items.remove(item)),
                                ),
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
    _Scheme scheme, {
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

Widget _labeledField(
  String label,
  TextEditingController controller, {
  String? hint,
  TextInputType? keyboardType,
  bool autofocus = false,
  ValueChanged<String>? onSubmitted,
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
        autofocus: autofocus,
        onSubmitted: onSubmitted,
      ),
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
