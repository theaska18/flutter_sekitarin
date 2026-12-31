import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Staff attendance: clock in/out and monthly shift list.
class StaffShiftScreen extends StatefulWidget {
  const StaffShiftScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<StaffShiftScreen> createState() => _StaffShiftScreenState();
}

class _StaffShiftScreenState extends State<StaffShiftScreen> {
  bool _loading = true;
  bool _busy = false;
  Object? _error;
  List<Map<String, dynamic>> _shifts = [];
  Map<String, dynamic>? _open;
  List<Map<String, dynamic>> _activity = [];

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
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/shifts',
            accountId: '${widget.accountId}',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      var activity = <Map<String, dynamic>>[];
      try {
        final act = await context.read<AuthStore>().api.get(
              'accounts/${widget.accountId}/activity',
              accountId: '${widget.accountId}',
            );
        if (act is Map && act['data'] is List) {
          activity = (act['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _shifts = rows;
        _activity = activity;
        _open = data is Map && data['open'] is Map
            ? Map<String, dynamic>.from(data['open'] as Map)
            : null;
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

  Future<void> _clock(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      LocationSample? sample;
      try {
        sample = await LocationService.quick();
      } catch (_) {}
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/shifts',
            {
              'action': action,
              if (sample != null) 'lat': sample.latitude,
              if (sample != null) 'lng': sample.longitude,
            },
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(
          context,
          UiText.t(
            context,
            action == 'in' ? 'Absen masuk tercatat.' : 'Absen pulang tercatat.',
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _durationLabel(Map<String, dynamic> shift) {
    final start = DateTime.tryParse('${shift['clock_in'] ?? ''}');
    if (start == null) return '';
    final end = DateTime.tryParse('${shift['clock_out'] ?? ''}') ??
        DateTime.now().toUtc();
    var minutes = end.difference(start).inMinutes;
    if (minutes < 0) minutes = 0;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0) {
      return '$h ${UiText.t(context, 'jam')} $m ${UiText.t(context, 'menit')}';
    }
    return '$m ${UiText.t(context, 'menit')}';
  }

  String _actionLabel(String action) {
    return switch (action) {
      'clock_in' => UiText.t(context, 'Absen masuk'),
      'clock_out' => UiText.t(context, 'Absen pulang'),
      'pos_sale' => UiText.t(context, 'Penjualan kasir'),
      'pos_void' => UiText.t(context, 'Void kasir'),
      _ => action,
    };
  }

  String _timeLabel(String? iso) {
    final parsed = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (parsed == null) return '—';
    return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')} '
        '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
  }

  String _initialOf(String name) {
    final text = name.trim();
    if (text.isEmpty) return '?';
    return text.characters.first.toUpperCase();
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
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
        ],
      ),
    );
  }

  Widget _solidCard(BuildContext context, {required Widget child}) {
    final scheme = _Scheme(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _clockCard(BuildContext context) {
    final scheme = _Scheme(context);
    final active = _open != null;
    final accent = active ? scheme.success : scheme.onSurfaceVariant;
    return _solidCard(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      accent.withValues(alpha: active ? 0.14 : 0.1),
                      scheme.surfaceContainerHigh,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    FluentIcons.timer,
                    size: 16,
                    color: active ? scheme.success : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        active
                            ? UiText.t(
                                context,
                                'Shift aktif sejak {0}',
                                [_timeLabel('${_open!['clock_in']}')],
                              )
                            : UiText.t(context, 'Belum ada shift aktif.'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (active)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            _durationLabel(_open!),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            SizedBox(
              height: 36,
              child: FilledButton(
                onPressed:
                    _busy ? null : () => _clock(_open != null ? 'out' : 'in'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_busy)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    else
                      Icon(
                        _open != null
                            ? FluentIcons.sign_out
                            : FluentIcons.signin,
                        size: 16,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      UiText.t(
                        context,
                        _open != null ? 'Absen pulang' : 'Absen masuk',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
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

  Widget _shiftsSection(BuildContext context) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.timer,
          title: UiText.t(context, 'Riwayat shift bulan ini'),
        ),
        if (_shifts.isEmpty)
          _solidCard(
            context,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.12),
                        scheme.surfaceContainerHigh,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      FluentIcons.timer,
                      size: 18,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    UiText.t(context, 'Belum ada shift bulan ini.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          _solidCard(
            context,
            child: Column(
              children: [
                for (var i = 0; i < _shifts.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Container(
                        height: 1,
                        color: scheme.outlineVariant,
                      ),
                    ),
                  _shiftRow(context, _shifts[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _shiftRow(BuildContext context, Map<String, dynamic> shift) {
    final scheme = _Scheme(context);
    final active = shift['clock_out'] == null;
    final name = '${shift['display_name'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.14),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Text(
              _initialOf(name),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    Icon(
                      FluentIcons.clock,
                      size: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${_timeLabel('${shift['clock_in']}')} → '
                        '${shift['clock_out'] == null ? UiText.t(context, 'aktif') : _timeLabel('${shift['clock_out']}')}',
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
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                (active ? scheme.success : scheme.onSurfaceVariant)
                    .withValues(alpha: 0.1),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: active
                    ? scheme.success.withValues(alpha: 0.3)
                    : scheme.outlineVariant,
              ),
            ),
            child: Text(
              _durationLabel(shift),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: active ? scheme.success : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _activityColor(_Scheme scheme, String action) {
    return switch (action) {
      'clock_in' => scheme.success,
      'clock_out' => scheme.warning,
      'pos_void' => scheme.error,
      _ => scheme.primary,
    };
  }

  IconData _activityIcon(String action) {
    return switch (action) {
      'clock_in' => FluentIcons.signin,
      'clock_out' => FluentIcons.sign_out,
      'pos_void' => FluentIcons.undo,
      _ => FluentIcons.calculator,
    };
  }

  Widget _activitySection(BuildContext context) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.history,
          title: UiText.t(context, 'Aktivitas terbaru'),
        ),
        _solidCard(
          context,
          child: Column(
            children: [
              for (var i = 0; i < _activity.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Container(
                      height: 1,
                      color: scheme.outlineVariant,
                    ),
                  ),
                _activityRow(context, _activity[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _activityRow(BuildContext context, Map<String, dynamic> item) {
    final scheme = _Scheme(context);
    final action = '${item['action']}';
    final color = _activityColor(scheme, action);
    final detail = '${item['detail'] ?? ''}'.trim();
    final time = timeAgo('${item['created_at'] ?? ''}');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                color.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(_activityIcon(action), size: 13, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${_actionLabel(action)} · ${item['display_name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    time,
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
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
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _clockCard(context),
              if (_activity.isNotEmpty) ...[
                const SizedBox(height: 12),
                _activitySection(context),
              ],
            ],
          );
          final right = _shiftsSection(context);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 10),
                          Expanded(child: right),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _clockCard(context),
                          const SizedBox(height: 12),
                          right,
                          if (_activity.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _activitySection(context),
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
              ? UiText.t(context, 'Absensi & shift')
              : '${UiText.t(context, 'Absensi & shift')} · ${widget.accountName}',
          maxLines: 1,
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
