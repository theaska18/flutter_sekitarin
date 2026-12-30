import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../l10n/ui_text.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';
import '../widgets/theme_map_tile_layer.dart';

/// Read-only route preview for a broadcast offer: only the pickup -> drop path
/// on a map, with no navigation instructions or Start button.
class OfferRouteScreen extends StatefulWidget {
  const OfferRouteScreen({
    super.key,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropLat,
    required this.dropLng,
    this.pickupLabel,
    this.dropLabel,
  });

  final double pickupLat;
  final double pickupLng;
  final double dropLat;
  final double dropLng;
  final String? pickupLabel;
  final String? dropLabel;

  @override
  State<OfferRouteScreen> createState() => _OfferRouteScreenState();
}

class _OfferRouteScreenState extends State<OfferRouteScreen> {
  final MapController _map = MapController();
  late final LatLng _pickup = LatLng(widget.pickupLat, widget.pickupLng);
  late final LatLng _drop = LatLng(widget.dropLat, widget.dropLng);
  List<LatLng> _route = const [];
  bool _loading = true;
  bool _error = false;
  bool _mapReady = false;
  bool _fitted = false;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    List<LatLng> points = const [];
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${_pickup.longitude},${_pickup.latitude};'
        '${_drop.longitude},${_drop.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final routes = data is Map ? data['routes'] : null;
        if (routes is List && routes.isNotEmpty) {
          final geometry = routes[0]['geometry'];
          final coords = geometry is Map ? geometry['coordinates'] : null;
          if (coords is List) {
            points = coords
                .whereType<List>()
                .map((c) =>
                    LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
                .toList();
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    final failed = points.length < 2;
    setState(() {
      _route = failed ? [_pickup, _drop] : points;
      _loading = false;
      _error = failed;
    });
    _fit();
  }

  List<LatLng> get _boundsPoints => [_pickup, _drop, ..._route];

  void _fit({bool force = false}) {
    if ((_fitted && !force) || !_mapReady || _route.isEmpty) return;
    _fitted = true;
    void apply() {
      try {
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(_boundsPoints),
            padding: const EdgeInsets.fromLTRB(36, 48, 36, 64),
          ),
        );
      } catch (_) {}
    }

    apply();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) apply();
    });
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (mounted) apply();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
          leading: businessBackButton(context),
          title: Text(UiText.t(context, 'Jalur'), maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _pickup,
              initialZoom: 14,
              onMapReady: () {
                _mapReady = true;
                _fit();
              },
            ),
            children: [
              const ThemeMapTileLayer(),
              if (_route.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _route,
                      strokeWidth: 5,
                      color: scheme.primary,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _pickup,
                    width: 34,
                    height: 34,
                    child: Semantics(
                      label: widget.pickupLabel ??
                          UiText.t(context, 'Titik awal'),
                      child: Icon(
                        FluentIcons.location_circle,
                        color: context.sekitar.info,
                        size: 28,
                        shadows: [
                          Shadow(color: Colors.white, blurRadius: 3),
                          Shadow(color: const Color(0x62000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                  Marker(
                    point: _drop,
                    width: 40,
                    height: 40,
                    alignment: Alignment.topCenter,
                    child: Semantics(
                      label:
                          widget.dropLabel ?? UiText.t(context, 'Tujuan'),
                      child: Icon(
                        FluentIcons.location_fill,
                        color: context.sekitar.accent,
                        size: 40,
                        shadows: [
                          Shadow(color: Colors.white, blurRadius: 3),
                          Shadow(color: const Color(0x62000000), blurRadius: 4),
                        ],
                      ),
                    ),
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
          if (_error && !_loading)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: scheme.surface,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      child: Row(
                        children: [
                          Icon(FluentIcons.map_directions,
                              size: 18, color: scheme.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              UiText.t(context, 'Rute belum tersedia'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          Button(
                            onPressed: _loadRoute,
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
            bottom: 10,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  child: Text(
                    '© Google · © OpenStreetMap contributors',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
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
