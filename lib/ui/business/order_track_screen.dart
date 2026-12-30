import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';
import '../widgets/pulse_builder.dart';
import '../widgets/side_vehicle_icon.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../fluent/theme.dart';

/// Live order tracking: driver position, pickup point and destination with the
/// road route between them. Read-only (no Start button).
class OrderTrackScreen extends StatefulWidget {
  const OrderTrackScreen({
    super.key,
    required this.order,
    required this.driverAccountId,
    required this.driverName,
  });

  final Map<String, dynamic> order;
  final int driverAccountId;
  final String driverName;

  @override
  State<OrderTrackScreen> createState() => _OrderTrackScreenState();
}

class _OrderTrackScreenState extends State<OrderTrackScreen>
    with WidgetsBindingObserver {
  final MapController _map = MapController();
  final Distance _distance = const Distance();
  LatLng? _driver;
  DateTime? _lastFixAt;
  double _liveSpeedMps = 0;
  List<LatLng> _route = const [];
  List<LatLng> _toPickup = const [];
  List<LatLng> _toDrop = const [];
  Timer? _poll;
  bool _loading = true;
  String? _error;
  bool _mapReady = false;
  bool _hasFitted = false;

  LatLng? get _start {
    final start = widget.order['start'];
    if (start is! Map) return null;
    return LatLng(
        (start['lat'] as num).toDouble(), (start['lng'] as num).toDouble());
  }

  LatLng? get _end {
    final end = widget.order['end'];
    if (end is! Map) return null;
    return LatLng(
        (end['lat'] as num).toDouble(), (end['lng'] as num).toDouble());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _refresh();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _retry() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _refresh();
  }

  Future<void> _refresh() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.driverAccountId}',
          );
      final account = data is Map && data['account'] is Map
          ? Map<String, dynamic>.from(data['account'] as Map)
          : (data is Map && data['data'] is Map
              ? Map<String, dynamic>.from(data['data'] as Map)
              : null);
      final location = account?['location'];
      LatLng? next;
      if (location is Map &&
          location['lat'] is num &&
          location['lng'] is num) {
        next = LatLng(
          (location['lat'] as num).toDouble(),
          (location['lng'] as num).toDouble(),
        );
      }
      if (!mounted) return;
      if (next == null) {
        setState(() {
          _loading = false;
          _error = null;
        });
        return;
      }
      final moved = _driver == null ||
          _distance.as(LengthUnit.Meter, _driver!, next) > 20;
      if (moved && _driver != null && _lastFixAt != null) {
        final elapsed =
            DateTime.now().difference(_lastFixAt!).inMilliseconds / 1000.0;
        if (elapsed >= 1.0) {
          final meters = _distance.as(LengthUnit.Meter, _driver!, next);
          final measured = (meters / elapsed).clamp(0.0, 40.0);
          _liveSpeedMps = _liveSpeedMps <= 0
              ? measured
              : _liveSpeedMps * 0.55 + measured * 0.45;
        }
      }
      if (moved) {
        _lastFixAt = DateTime.now();
      }
      setState(() {
        _loading = false;
        _error = null;
        if (moved) _driver = next;
      });
      if (moved) await _loadRoute();
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(context, error);
        });
      }
    }
  }

  Future<List<LatLng>> _legRoute(LatLng from, LatLng to) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};'
        '${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final routes = data is Map ? data['routes'] : null;
        if (routes is List && routes.isNotEmpty) {
          final geometry = routes[0]['geometry'];
          final coords = geometry is Map ? geometry['coordinates'] : null;
          if (coords is List) {
            return coords
                .whereType<List>()
                .map((c) =>
                    LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
          }
        }
      }
    } catch (_) {}
    return [from, to];
  }

  double _distanceMeters(LatLng a, LatLng b) {
    const earth = 6371000.0;
    double rad(double v) => v * math.pi / 180.0;
    final dLat = rad(b.latitude - a.latitude);
    final dLng = rad(b.longitude - a.longitude);
    final lat1 = rad(a.latitude);
    final lat2 = rad(b.latitude);
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
    return 2 * earth * math.sqrt(h.clamp(0, 1));
  }

  Future<void> _loadRoute() async {
    final start = _start;
    final end = _end;
    final driver = _driver ?? start;
    if (start == null || end == null || driver == null) return;
    // Pick the customer up first, then drive to the destination.
    final pickup = await _legRoute(driver, start);
    final drop = await _legRoute(start, end);
    if (!mounted) return;
    setState(() {
      _toPickup = pickup;
      _toDrop = drop;
      _route = [...pickup, ...drop];
    });
    _fit();
  }

  void _fit({bool force = false}) {
    if ((_hasFitted && !force) || !_mapReady || _route.isEmpty) return;
    _hasFitted = true;
    void apply() {
      try {
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(_route),
            padding: const EdgeInsets.fromLTRB(36, 80, 36, 110),
          ),
        );
      } catch (_) {}
    }

    apply();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) apply();
    });
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted) apply();
    });
  }

  bool get _isDelivering {
    final phase = '${widget.order['trip_phase'] ?? ''}';
    final status = '${widget.order['status'] ?? ''}';
    return phase == 'delivering' ||
        status == 'delivering' ||
        status == 'mengantar';
  }

  String _phaseLabel(BuildContext context) {
    final status = '${widget.order['status'] ?? ''}';
    if (status == 'selesai') return UiText.t(context, 'Selesai');
    if (status == 'dibatalkan') return UiText.t(context, 'Dibatalkan');
    return UiText.t(
      context,
      _isDelivering ? 'Mengantar ke tujuan' : 'Menuju titik jemput',
    );
  }

  String? _etaLabelFor(LatLng target) {
    if (_driver == null) return null;
    final meters = _distance.as(LengthUnit.Meter, _driver!, target);
    if (meters <= 0) return null;
    double seconds;
    final fresh = _lastFixAt != null &&
        DateTime.now().difference(_lastFixAt!).inSeconds <= 45;
    if (fresh && _liveSpeedMps >= 1.2 && _liveSpeedMps <= 35) {
      seconds = meters / _liveSpeedMps * 1.05;
      final realistic = realisticRouteSeconds(meters, meters / 8.3);
      // Clamp a noisy GPS sample to a sane range around the traffic model.
      seconds = seconds.clamp(realistic * 0.45, realistic * 1.6);
    } else {
      seconds = realisticRouteSeconds(meters, meters / 8.3);
    }
    final minutes = (seconds / 60).ceil().clamp(1, 999);
    return UiText.t(context, '{0} mnt', ['$minutes']);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final blueText =
        dark ? context.sekitar.info : context.sekitar.info;
    final delivering = _isDelivering;
    final phaseColor = delivering ? scheme.primary : blueText;
    final vehicleType =
        '${widget.order['vehicle'] ?? widget.order['driver_type'] ?? ''}'
            .toLowerCase();
    final status = '${widget.order['status'] ?? ''}';
    final activePhase = status != 'selesai' && status != 'dibatalkan';
    final phaseVisible = activePhase &&
        const ['disetujui', 'delivering', 'mengantar'].contains(status);
    final driverNearStart = _driver != null &&
        _start != null &&
        _distanceMeters(_driver!, _start!) < 300;
    return AppScaffold(
      appBar: AppBar(
          leading: businessBackButton(context),
          title: Text(UiText.t(context, 'Lacak order'), maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _start ?? _end ?? const LatLng(-6.9147, 107.6098),
              initialZoom: 15,
              onMapReady: () {
                _mapReady = true;
                _fit();
              },
            ),
            children: [
              const ThemeMapTileLayer(),
              if (_toDrop.length >= 2 || _toPickup.length >= 2)
                PolylineLayer(
                  polylines: [
                    if (_toPickup.length >= 2)
                      Polyline(
                        points: _toPickup,
                        strokeWidth: 5,
                        color: context.sekitar.info,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                    if (_toDrop.length >= 2)
                      Polyline(
                        points: _toDrop,
                        strokeWidth: 5,
                        color: scheme.primary,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_driver != null)
                    Marker(
                      point: _driver!,
                      width: 42,
                      height: 42,
                      child: Transform.translate(
                        offset: Offset(0, driverNearStart ? -32 : 0),
                        child: Semantics(
                        label: UiText.t(context, 'Driver'),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: context.sekitar.info,
                              width: 2.2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x42000000),
                                blurRadius: 5,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Center(
                            child: SideVehicleIcon(
                              type: vehicleType,
                              color: context.sekitar.info,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      ),
                    ),
                  if (_start != null)
                    Marker(
                      point: _start!,
                      width: 34,
                      height: 34,
                      child: Transform.translate(
                        offset: Offset(0, driverNearStart ? 22 : 0),
                        child: Semantics(
                          label: UiText.t(context, 'Titik awal'),
                          child: Icon(
                            FluentIcons.location_circle,
                            color: context.sekitar.info,
                            size: 28,
                            shadows: [
                              Shadow(color: Colors.white, blurRadius: 3),
                              Shadow(
                                  color: Color(0x61000000), blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_end != null)
                    Marker(
                      point: _end!,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: Icon(FluentIcons.location_fill,
                          color: context.sekitar.accent,
                          size: 40,
                          shadows: [
                            Shadow(color: Colors.white, blurRadius: 3),
                            Shadow(
                                color: Color(0x61000000), blurRadius: 4),
                          ]),
                    ),
                ],
              ),
            ],
          ),
          if (_loading)
            const Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing()),
            ),
          if (!_loading && (_error != null || _driver == null))
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x26000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                      child: Row(
                        children: [
                          Icon(FluentIcons.blocked,
                              size: 18, color: scheme.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error ??
                                  UiText.t(context,
                                      'Lokasi driver belum tersedia'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          Button(
                            onPressed: _retry,
                            child: Text(UiText.t(context, 'Coba lagi')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2.5),
                            child: Text(
                              '© Google · © OpenStreetMap contributors',
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Semantics(
                          button: true,
                          label: UiText.t(context, 'Lihat seluruh jalur'),
                          child: Tooltip(
                            message: UiText.t(context, 'Lihat seluruh jalur'),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _fit(force: true),
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Center(
                                  child: ExcludeSemantics(
                                    child: FilledButton(
                                      onPressed: () => _fit(force: true),
                                      child: const Icon(FluentIcons.view),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 10,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                SideVehicleIcon(
                                  type: vehicleType,
                                  size: 22,
                                  color: scheme.onSurface,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.driverName,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if ('${widget.order['created_at'] ?? ''}'
                                          .isNotEmpty)
                                        Text(
                                          '${UiText.t(context, 'Waktu order')}: '
                                          '${formatWhen(widget.order['created_at'])}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: FluentTheme.of(context)
                                                .resources
                                                .textFillColorSecondary,
                                          ),
                                        ),
                                      if (phaseVisible)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (activePhase) ...[
                                            PulseBuilder(
                                              enabled: ModalRoute.of(context)
                                                      ?.isCurrent ??
                                                  true,
                                              reverse: false,
                                              duration: const Duration(
                                                  milliseconds: 1500),
                                              builder: (context, t) {
                                                final edge = t < 0.15
                                                    ? t / 0.15
                                                    : (t > 0.85
                                                        ? (1 - t) / 0.15
                                                        : 1.0);
                                                return Opacity(
                                                  opacity: 0.35 + 0.65 * edge,
                                                  child: Transform.translate(
                                                    offset: Offset(-4 + 8 * t, 0),
                                                    child: SideVehicleIcon(
                                                      type: vehicleType,
                                                      size: 17,
                                                      color: phaseColor,
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          Text(
                                            _phaseLabel(context),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: phaseColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (_driver != null)
                                  Builder(builder: (context) {
                                    final toPickup = _start == null
                                        ? 0
                                        : _distance
                                            .as(LengthUnit.Meter, _driver!,
                                                _start!)
                                            .round();
                                    final target =
                                        toPickup > 60 ? _start : _end;
                                    if (target == null) {
                                      return const SizedBox.shrink();
                                    }
                                    final meters = _distance
                                        .as(LengthUnit.Meter, _driver!, target)
                                        .round();
                                    final eta = _etaLabelFor(target);
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$meters m',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: toPickup > 60
                                                ? blueText
                                                : scheme.primary,
                                          ),
                                        ),
                                        if (eta != null)
                                          Text(
                                            '${UiText.t(context, 'Perkiraan tiba')}: $eta',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    );
                                  }),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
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
