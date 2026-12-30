import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

/// Bottom sheet that lists the businesses inside one map area.
///
/// The list is loaded from `GET /areas/{id}/businesses` (searchable and
/// paginated). Tapping a business pops the sheet with that business map so the
/// map can open its normal detail sheet.
class AreaBusinessSheet extends StatefulWidget {
  const AreaBusinessSheet({
    super.key,
    required this.area,
    required this.from,
    this.highlightAccountId,
  });

  final Map<String, dynamic> area;
  final LatLng from;
  final int? highlightAccountId;

  @override
  State<AreaBusinessSheet> createState() => _AreaBusinessSheetState();
}

class _AreaBusinessSheetState extends State<AreaBusinessSheet> {
  static const _pageSize = 30;

  final _search = TextEditingController();
  final List<Map<String, dynamic>> _rows = [];
  Timer? _debounce;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _total = 0;
  int _offset = 0;

  int? get _areaId {
    final id = widget.area['area_id'];
    return id is num ? id.toInt() : null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final areaId = _areaId;
    if (areaId == null) return;
    if (more) {
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
        _rows.clear();
        _offset = 0;
      });
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'areas/$areaId/businesses',
        query: {
          'limit': '$_pageSize',
          'offset': '$_offset',
          if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
        },
      );
      if (!mounted) return;
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _rows.addAll(rows);
        _offset = _rows.length;
        _total = data is Map && data['total'] is num
            ? (data['total'] as num).toInt()
            : _rows.length;
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load());
  }

  String _distanceLabel(Map<String, dynamic> row) {
    final lat = row['lat'];
    final lng = row['lng'];
    if (lat is! num || lng is! num) return '';
    final meters = const Distance().as(
      LengthUnit.Meter,
      widget.from,
      LatLng(lat.toDouble(), lng.toDouble()),
    );
    return meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(1)} km'
        : '${meters.round()} m';
  }

  Future<void> _report() async {
    final areaId = _areaId;
    if (areaId == null) return;
    var reason = 'name';
    final note = TextEditingController();
    final submitted = await showAppDialog(context: context, builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Laporkan area')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioGroup<String>(
                  groupValue: reason,
                  onChanged: (value) =>
                      setDialogState(() => reason = value ?? 'name'),
                  child: Column(
                    children: [
                  ListTile(contentPadding: EdgeInsets.zero, leading: RadioButton<String>(value: 'name'), title: Text(UiText.t(dialogContext, 'Nama bangunan tidak sesuai'))),
                  ListTile(contentPadding: EdgeInsets.zero, leading: RadioButton<String>(value: 'missing'), title: Text(UiText.t(dialogContext, 'Bangunan sudah tidak ada'))),
                  ListTile(contentPadding: EdgeInsets.zero, leading: RadioButton<String>(value: 'location'), title: Text(UiText.t(dialogContext, 'Lokasi area salah'))),
                  ListTile(contentPadding: EdgeInsets.zero, leading: RadioButton<String>(value: 'other'), title: Text(UiText.t(dialogContext, 'Lainnya'))),
                    ],
                  ),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(dialogContext, 'Catatan (opsional)'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: note, maxLength: 500, maxLines: 2)]),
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
              child: Text(UiText.t(dialogContext, 'Kirim laporan')),
            ),
          ],
        ),
      ));
    if (submitted != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post('areas/$areaId/report', {
        'reason': reason,
        'note': note.text.trim(),
      });
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'Laporan terkirim. Terima kasih.'),);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      note.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final area = widget.area;
    final type = '${area['type'] ?? 'building'}';
    final color =
        type == 'area' ? context.sekitar.success : context.sekitar.info;
    final count = area['business_count'];
    final height = MediaQuery.sizeOf(context).height * 0.72;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      type == 'area' ? FluentIcons.city_next : FluentIcons.city_next,
                      color: color,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${area['name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          [
                            type == 'area'
                                ? UiText.t(context, 'Wilayah')
                                : UiText.t(context, 'Bangunan'),
                            if (count is num)
                              UiText.t(context, '{0} bisnis', ['$count']),
                          ].join(' · '),
                          style: FluentTheme.of(context).typography.caption,
                        ),
                      ],
                    ),
                  ),
                  _iconBtn(onPressed: _report, tooltip: UiText.t(context, 'Laporkan area'), icon: const Icon(FluentIcons.flag)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextBox(controller: _search, onChanged: _onSearchChanged, textInputAction: TextInputAction.search, placeholder: UiText.t(context, 'Cari bisnis di area ini'), prefix: const Padding(padding: EdgeInsetsDirectional.only(start: 10), child: Icon(FluentIcons.search, size: 20)), suffix: _search.text.isEmpty
                      ? null
                      : _iconBtn(icon: const Icon(FluentIcons.cancel, size: 18), onPressed: () {
                            _search.clear();
                            _load();
                          })),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: ProgressRing())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        )
                      : _rows.isEmpty
                          ? Center(
                              child: Text(
                                UiText.t(
                                  context,
                                  'Belum ada bisnis di area ini',
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 16),
                              itemCount: _rows.length +
                                  (_rows.length < _total ? 1 : 0),
                              separatorBuilder: (_, __) =>
                                  const Divider(),
                              itemBuilder: (context, index) {
                                if (index >= _rows.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                    child: Center(
                                      child: _loadingMore
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: ProgressRing(strokeWidth: 2),
                                            )
                                          : Button(
                                              onPressed: () =>
                                                  _load(more: true),
                                              child: Text(
                                                UiText.t(context, 'Muat lagi'),
                                              ),
                                            ),
                                    ),
                                  );
                                }
                                final row = _rows[index];
                                final highlighted =
                                    widget.highlightAccountId != null &&
                                        row['account_id'] ==
                                            widget.highlightAccountId;
                                final rowType = '${row['type_code'] ?? ''}';
                                final unit =
                                    '${row['unit_label'] ?? ''}'.trim();
                                return _Surface(color: highlighted
                                      ? scheme.primary.withValues(alpha: 0.08)
                                      : Colors.transparent, child: GestureDetector(onTap: () => Navigator.of(context).pop(row), child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          AccountTypeAvatar(
                                            account: row,
                                            radius: 20,
                                            token: context
                                                .read<AuthStore>()
                                                .api
                                                .accessToken,
                                            showStatusDot: true,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        '${row['display_name'] ?? ''}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                    if (row['verified'] == true)
                                                      Padding(
                                                        padding:
                                                            EdgeInsets.only(
                                                                left: 4),
                                                        child: Icon(
                                                          FluentIcons.completed,
                                                          size: 15,
                                                          color:
                                                              context.sekitar.success,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                Text(
                                                  [
                                                    businessTypeName(
                                                      context,
                                                      rowType,
                                                      rowType,
                                                    ),
                                                    if (unit.isNotEmpty) unit,
                                                    _distanceLabel(row),
                                                  ].join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: FluentTheme.of(context).typography.caption,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(FluentIcons.chevron_right,
                                              size: 20),
                                        ],
                                      ),
                                    )));
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


Widget _iconBtn({
  required Widget icon, VoidCallback? onPressed, String? tooltip,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}

class _Surface extends StatelessWidget {
  const _Surface({this.child, this.color});
  final Widget? child;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final bg = color ?? Colors.transparent;
    BoxDecoration dec;
    dec = BoxDecoration(color: bg);
    return Container(
      child: child,
      decoration: dec,
    );
  }
}
