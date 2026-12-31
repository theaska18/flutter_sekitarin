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
import '../widgets/inline_message.dart';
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
  String? _error;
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
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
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
    final searchCtrl = TextEditingController();
    final picked = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      maxWidth: 560,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final media = MediaQuery.sizeOf(sheetContext);
          final landscape = media.width > media.height;
          final kb = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final desired = media.height * (landscape ? 0.84 : 0.68);
          final available = media.height * 0.9 - kb;
          final height = desired <= available
              ? desired
              : (available < 180 ? 180.0 : available);
          final theme = FluentTheme.of(sheetContext);
          final accent = theme.accentColor.normal;
          final muted = theme.resources.textFillColorSecondary;
          final cardColor = Color.alphaBlend(
            theme.cardColor,
            theme.resources.solidBackgroundFillColorBase,
          );
          final borderColor = theme.resources.dividerStrokeColorDefault;
          final filtered = candidates.where((e) {
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            return '${e['name'] ?? ''}'.toLowerCase().contains(q) ||
                '${e['unit'] ?? ''}'.toLowerCase().contains(q);
          }).toList();

          Widget tile(Map<String, dynamic> e) {
            final cost = e['cost_price'];
            return SizedBox(
              height: 46,
              child: Button(
                onPressed: () => Navigator.of(sheetContext)
                    .pop(Map<String, dynamic>.from(e)),
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10),
                  ),
                  backgroundColor: WidgetStatePropertyAll(cardColor),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: borderColor),
                    ),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          FluentIcons.test_beaker,
                          size: 15,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${e['name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${_t('HPP')}: '
                              '${cost is num ? _money(cost) : '-'} / ${e['unit'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: muted),
                            ),
                          ],
                        ),
                      ),
                      Icon(FluentIcons.chevron_right, size: 14, color: muted),
                    ],
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            top: false,
            child: SizedBox(
              height: height,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 6, 6),
                    child: Row(
                      children: [
                        Icon(FluentIcons.test_beaker, size: 17, color: accent),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _t('Pilih bahan'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          iconButtonMode: IconButtonMode.small,
                          icon: const Icon(FluentIcons.cancel, size: 18),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: TextBox(
                      controller: searchCtrl,
                      onChanged: (v) {
                        setSheetState(() => query = v);
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      style: const TextStyle(fontSize: 13.5),
                      placeholder: _t('Cari bahan…'),
                      prefix: const Padding(
                        padding: EdgeInsetsDirectional.only(start: 10, end: 6),
                        child: Icon(FluentIcons.search, size: 18),
                      ),
                      suffix: query.isEmpty
                          ? null
                          : Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: IconButton(
                                iconButtonMode: IconButtonMode.small,
                                icon: Icon(
                                  FluentIcons.clear,
                                  size: 15,
                                  color: muted,
                                ),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setSheetState(() => query = '');
                                },
                              ),
                            ),
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    FluentIcons.search,
                                    size: 28,
                                    color: muted,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _t('Tidak ada bahan yang cocok.'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 380
                                  ? 2
                                  : 1;
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  2,
                                  12,
                                  12,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisExtent: 46,
                                  mainAxisSpacing: 6,
                                  crossAxisSpacing: 6,
                                ),
                                itemCount: filtered.length,
                                itemBuilder: (context, i) => tile(filtered[i]),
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
    await Future<void>.delayed(const Duration(milliseconds: 250));
    searchCtrl.dispose();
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
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final bottomPad = 18 + MediaQuery.viewPaddingOf(context).bottom;

    Widget card(Widget child, {EdgeInsetsGeometry? padding}) => Container(
          padding: padding ?? const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    Widget itemCard(Map<String, dynamic> item) {
      final cost = (item['cost_price'] as num? ?? 0).toDouble();
      final qty = (item['quantity'] as num? ?? 0).toDouble();
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(FluentIcons.test_beaker, size: 15, color: accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${item['name'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_money(cost)} / ${item['unit'] ?? ''} · '
                    '${_money(cost * qty)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: _t('Jumlah bahan'),
              child: SizedBox(
                height: 30,
                child: OutlinedButton(
                  onPressed: () => _editQuantity(item),
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  child: Text(
                    '${qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2)} '
                    '${item['unit'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: _t('Hapus bahan'),
              child: SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.zero),
                  ),
                  icon: Icon(
                    FluentIcons.cancel,
                    size: 17,
                    color: scheme.error,
                  ),
                  onPressed: () => setState(() => _items.remove(item)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget itemsList(double maxWidth) {
      if (_items.isEmpty) {
        return card(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
          Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FluentIcons.test_beaker,
                  size: 21,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t('Belum ada bahan.'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _t('Tambahkan bahan untuk menghitung HPP otomatis.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, height: 1.35, color: muted),
              ),
            ],
          ),
        );
      }
      final columns = maxWidth >= 640 ? 2 : 1;
      final itemWidth = columns == 2 ? (maxWidth - 10) / 2 : maxWidth;
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final item in _items)
            SizedBox(width: itemWidth, child: itemCard(item)),
        ],
      );
    }

    final body = _loading
        ? const Center(child: ProgressRing())
        : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InlineMessage(_error!, isError: true),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 38,
                          child: OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _loading = true;
                                _error = null;
                              });
                              _load();
                            },
                            child: Text(_t('Coba lagi')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  return ListView(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              card(
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _stat(
                                          _t('Harga jual'),
                                          _money(_effectivePrice),
                                          scheme,
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 30,
                                        color: borderColor,
                                      ),
                                      Expanded(
                                        child: _stat(
                                          _t('HPP'),
                                          _money(hpp),
                                          scheme,
                                          color: accent,
                                          padLeft: true,
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 30,
                                        color: borderColor,
                                      ),
                                      Expanded(
                                        child: _stat(
                                          _t('Margin'),
                                          '${_money(margin)} (${marginPct.toStringAsFixed(1)}%)',
                                          scheme,
                                          color: margin < 0
                                              ? scheme.error
                                              : accent,
                                          padLeft: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _t('Bahan / komponen'),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 34,
                                    child: OutlinedButton(
                                      onPressed: _addIngredient,
                                      style: const ButtonStyle(
                                        padding: WidgetStatePropertyAll(
                                          EdgeInsets.symmetric(horizontal: 9),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            FluentIcons.add,
                                            size: 15,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            _t('Tambah bahan'),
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
                              const SizedBox(height: 6),
                              LayoutBuilder(
                                builder: (context, c) =>
                                    itemsList(c.maxWidth),
                              ),
                              if (_items.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 360),
                                    child: SizedBox(
                                      height: 40,
                                      width: double.infinity,
                                      child: FilledButton(
                                        onPressed: _saving ? null : _save,
                                        child: _saving
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child: ProgressRing(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : Text(
                                                _t('Simpan resep'),
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );

    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _t('Resep & HPP'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5),
            ),
            Text(
              widget.serviceName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: SizedBox(
              height: 34,
              child: FilledButton(
                onPressed: _loading || _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    : Text(
                        _t('Simpan'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(top: false, child: body),
    );
  }

  Widget _stat(
    String label,
    String value,
    _Scheme scheme, {
    Color? color,
    bool padLeft = false,
  }) {
    return Padding(
      padding: EdgeInsetsDirectional.only(start: padLeft ? 10 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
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
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color ?? scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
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
      Text(
        label,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      TextBox(
        controller: controller,
        placeholder: hint,
        keyboardType: keyboardType,
        autofocus: autofocus,
        onSubmitted: onSubmitted,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        style: const TextStyle(fontSize: 14),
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
