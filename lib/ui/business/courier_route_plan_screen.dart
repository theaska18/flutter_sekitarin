import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/last_location.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';
import 'offer_route_screen.dart';

/// Optimal stop sequence for a courier carrying several active jobs at once.
class CourierRoutePlanScreen extends StatefulWidget {
  const CourierRoutePlanScreen({super.key, this.accountId});

  final String? accountId;

  @override
  State<CourierRoutePlanScreen> createState() =>
      _CourierRoutePlanScreenState();
}

class _CourierRoutePlanScreenState extends State<CourierRoutePlanScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _stops = [];
  int _totalDistance = 0;
  int _jobsCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cached = LastLocation.cached;
      final query = cached == null
          ? null
          : {
              'lat': '${cached.latitude}',
              'lng': '${cached.longitude}',
            };
      final data = await context.read<AuthStore>().api.get(
            'broadcast/route-plan',
            query: query,
            accountId: widget.accountId,
          );
      final map = data is Map ? data : const {};
      final stops = map['stops'] is List
          ? (map['stops'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _stops = stops;
        _totalDistance = (map['total_distance_m'] as num?)?.toInt() ?? 0;
        _jobsCount = (map['jobs_count'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(context, error);
        _loading = false;
      });
    }
  }

  void _openJob(Map<String, dynamic> stop) {
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OfferRouteScreen(
          pickupLat: (stop['pickup_lat'] as num?)?.toDouble() ?? 0,
          pickupLng: (stop['pickup_lng'] as num?)?.toDouble() ?? 0,
          dropLat: (stop['drop_lat'] as num?)?.toDouble() ?? 0,
          dropLng: (stop['drop_lng'] as num?)?.toDouble() ?? 0,
          pickupLabel: '${stop['pickup_label'] ?? ''}',
          dropLabel: '${stop['drop_label'] ?? ''}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(UiText.t(context, 'Rencana rute multi-order'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(FluentIcons.refresh),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error ?? ''),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _load,
                        child: Text(UiText.t(context, 'Coba lagi')),
                      ),
                    ],
                  ),
                )
              : _stops.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FluentIcons.map_directions,
                              size: 44,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              UiText.t(
                                context,
                                'Belum ada order aktif untuk rute.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        Card(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$_jobsCount ${UiText.t(context, 'order aktif')}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${UiText.t(context, 'Total jarak')} · ${formatDistance(_totalDistance)}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  FluentIcons.map_layers,
                                  color: scheme.primary,
                                  size: 24,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final stop in _stops)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              margin: EdgeInsets.zero,
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                onPressed: () => _openJob(stop),
                                leading: Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: stop['stop_type'] == 'pickup'
                                        ? scheme.primaryContainer
                                        : context.sekitar.success
                                            .withValues(alpha: 0.18),
                                  ),
                                  child: Text(
                                    '${stop['order'] ?? ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: stop['stop_type'] == 'pickup'
                                          ? scheme.onPrimaryContainer
                                          : context.sekitar.success,
                                    ),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: stop['stop_type'] == 'pickup'
                                            ? scheme.primaryContainer
                                            : context.sekitar.success
                                                .withValues(alpha: 0.18),
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        UiText.t(
                                          context,
                                          stop['stop_type'] == 'pickup'
                                              ? 'Ambil'
                                              : 'Antar',
                                        ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: stop['stop_type'] == 'pickup'
                                              ? scheme.onPrimaryContainer
                                              : context.sekitar.success,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${stop['label'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${stop['code'] ?? ''} · ${formatDistance(stop['leg_distance_m'] ?? 0)} · ${UiText.t(context, 'total')} ${formatDistance(stop['cumulative_distance_m'] ?? 0)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: const Icon(
                                  FluentIcons.map_pin,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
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
