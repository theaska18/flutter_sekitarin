import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../services/location_service.dart';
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
  List<Map<String, dynamic>> _shifts = [];
  Map<String, dynamic>? _open;
  List<Map<String, dynamic>> _activity = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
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
      await _load();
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

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Absensi & shift')
              : '${UiText.t(context, 'Absensi & shift')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              icon: const Icon(FluentIcons.refresh),
              onPressed: _load,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _open != null
                                    ? FluentIcons.timer
                                    : FluentIcons.timer,
                                color: _open != null
                                    ? context.sekitar.success
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _open != null
                                      ? UiText.t(
                                          context,
                                          'Shift aktif sejak {0}',
                                          [_timeLabel('${_open!['clock_in']}')],
                                        )
                                      : UiText.t(
                                          context,
                                          'Belum ada shift aktif.',
                                        ),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 44,
                            child: FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _clock(_open != null ? 'out' : 'in'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _open != null
                                        ? FluentIcons.sign_out
                                        : FluentIcons.signin,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    UiText.t(
                                      context,
                                      _open != null
                                          ? 'Absen pulang'
                                          : 'Absen masuk',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    UiText.t(context, 'Riwayat shift bulan ini'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_shifts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          UiText.t(context, 'Belum ada shift bulan ini.'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final shift in _shifts)
                            ListTile(
                              title: Text(
                                '${shift['display_name'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${_timeLabel('${shift['clock_in']}')} → ${shift['clock_out'] == null ? UiText.t(context, 'aktif') : _timeLabel('${shift['clock_out']}')}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: Text(
                                _durationLabel(shift),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: shift['clock_out'] == null
                                      ? context.sekitar.success
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (_activity.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      UiText.t(context, 'Aktivitas terbaru'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Card(
                      margin: EdgeInsets.zero,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final item in _activity)
                            ListTile(
                              leading: Icon(
                                switch ('${item['action']}') {
                                  'clock_in' => FluentIcons.signin,
                                  'clock_out' => FluentIcons.sign_out,
                                  'pos_void' => FluentIcons.undo,
                                  _ => FluentIcons.calculator,
                                },
                                size: 18,
                              ),
                              title: Text(
                                '${_actionLabel('${item['action']}')} · ${item['display_name'] ?? ''}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              subtitle: Text(
                                '${item['detail'] ?? ''}${'${item['detail'] ?? ''}'.isEmpty ? '' : ' · '}${timeAgo('${item['created_at'] ?? ''}')}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
}
