import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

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
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Laporkan area')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<String>(
                  value: 'name',
                  groupValue: reason,
                  onChanged: (value) =>
                      setDialogState(() => reason = value ?? 'name'),
                  title: Text(
                    UiText.t(dialogContext, 'Nama bangunan tidak sesuai'),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  value: 'missing',
                  groupValue: reason,
                  onChanged: (value) =>
                      setDialogState(() => reason = value ?? 'name'),
                  title:
                      Text(UiText.t(dialogContext, 'Bangunan sudah tidak ada')),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  value: 'location',
                  groupValue: reason,
                  onChanged: (value) =>
                      setDialogState(() => reason = value ?? 'name'),
                  title: Text(UiText.t(dialogContext, 'Lokasi area salah')),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  value: 'other',
                  groupValue: reason,
                  onChanged: (value) =>
                      setDialogState(() => reason = value ?? 'name'),
                  title: Text(UiText.t(dialogContext, 'Lainnya')),
                  contentPadding: EdgeInsets.zero,
                ),
                TextField(
                  controller: note,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Catatan (opsional)'),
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
              child: Text(UiText.t(dialogContext, 'Kirim laporan')),
            ),
          ],
        ),
      ),
    );
    if (submitted != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post('areas/$areaId/report', {
        'reason': reason,
        'note': note.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            UiText.t(context, 'Laporan terkirim. Terima kasih.'),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      note.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                      type == 'area' ? Icons.location_city : Icons.apartment,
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
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _report,
                    tooltip: UiText.t(context, 'Laporkan area'),
                    icon: const Icon(Icons.flag_outlined),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: UiText.t(context, 'Cari bisnis di area ini'),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _search.clear();
                            _load();
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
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
                                  const Divider(height: 1),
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
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            )
                                          : TextButton(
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
                                return Material(
                                  color: highlighted
                                      ? scheme.primary.withValues(alpha: 0.08)
                                      : Colors.transparent,
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).pop(row),
                                    child: Padding(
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
                                                          Icons.verified,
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
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.chevron_right,
                                              size: 20),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
