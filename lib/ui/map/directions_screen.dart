import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../widgets/theme_map_tile_layer.dart';

/// In-app route to a business: current position, destination, OSRM route line,
/// distance and estimated time. Only one route can be active at a time.
class DirectionsScreen extends StatefulWidget {
  const DirectionsScreen({super.key, required this.target});

  final DirectionTarget target;

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  final MapController _map = MapController();
  final Distance _distance = const Distance();

  LatLng? _user;
  List<LatLng> _route = const [];
  double _meters = 0;
  double _seconds = 0;
  bool _loading = true;
  bool _routing = false;
  String? _error;
  Timer? _poll;
  bool _fitted = false;

  LatLng get _target => LatLng(widget.target.lat, widget.target.lng);

  @override
  void initState() {
    super.initState();
    _refreshPosition();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      _refreshPosition();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refreshPosition() async {
    final position = await LocationService.current();
    if (!mounted) return;
    if (position == null) {
      setState(() {
        _loading = false;
        _error ??=
            'Lokasi Anda belum tersedia. Aktifkan GPS dan bagikan lokasi.';
      });
      return;
    }
    final moved =
        _user == null || _distance.as(LengthUnit.Meter, _user!, position) > 25;
    setState(() {
      _user = position;
      _loading = false;
    });
    if (moved || _route.isEmpty) {
      await _fetchRoute(position);
    }
  }

  Future<void> _fetchRoute(LatLng from) async {
    if (_routing) return;
    _routing = true;
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};${_target.longitude},${_target.latitude}'
        '?overview=full&geometries=geojson',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) throw Exception('route');
      final data = jsonDecode(response.body);
      if (data is! Map) throw Exception('route');
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) throw Exception('route');
      final first = routes.first;
      if (first is! Map) throw Exception('route');
      final geometry = first['geometry'];
      final coordinates = geometry is Map ? geometry['coordinates'] : null;
      if (coordinates is! List || coordinates.isEmpty) throw Exception('route');
      final points = <LatLng>[
        for (final item in coordinates)
          if (item is List && item.length >= 2)
            LatLng(
              (item[1] as num).toDouble(),
              (item[0] as num).toDouble(),
            ),
      ];
      if (points.isEmpty) throw Exception('route');
      if (!mounted) return;
      setState(() {
        _route = points;
        _meters = (first['distance'] as num?)?.toDouble() ?? 0;
        _seconds = (first['duration'] as num?)?.toDouble() ?? 0;
        _error = null;
      });
      _fitRoute();
    } catch (_) {
      if (!mounted) return;
      // Fallback: straight line so the destination is still reachable.
      setState(() {
        _route = [from, _target];
        _meters = _distance.as(LengthUnit.Meter, from, _target);
        _seconds = 0;
        _error = null;
      });
      _fitRoute();
    } finally {
      _routing = false;
    }
  }

  void _fitRoute() {
    if (_fitted || _route.isEmpty || !mounted) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(_route),
            padding: const EdgeInsets.fromLTRB(40, 130, 40, 170),
          ),
        );
      } catch (_) {}
    });
  }

  String get _distanceLabel {
    if (_meters >= 1000) return '${(_meters / 1000).toStringAsFixed(1)} km';
    return '${_meters.round()} m';
  }

  String get _etaLabel {
    if (_seconds <= 0) return '—';
    final minutes = (_seconds / 60).round();
    if (minutes < 60) return '$minutes mnt';
    final hours = minutes ~/ 60;
    return '$hours jam ${minutes % 60} mnt';
  }

  void _recenter() {
    if (_route.isEmpty) {
      _map.move(_target, 16);
      return;
    }
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(_route),
        padding: const EdgeInsets.fromLTRB(40, 130, 40, 170),
      ),
    );
  }

  void _stop() {
    DirectionService.instance.stop();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _user ?? _target,
              initialZoom: 15,
              minZoom: 10,
              maxZoom: 19,
            ),
            children: [
              const ThemeMapTileLayer(),
              if (_route.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _route,
                      strokeWidth: 6,
                      color: scheme.primary,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_user != null)
                    Marker(
                      point: _user!,
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.my_location,
                        size: 30,
                        color: scheme.primary,
                        shadows: const [
                          Shadow(color: Colors.white, blurRadius: 4)
                        ],
                      ),
                    ),
                  Marker(
                    point: _target,
                    width: 46,
                    height: 46,
                    alignment: Alignment.topCenter,
                    child: const Icon(
                      Icons.location_on,
                      size: 46,
                      color: Color(0xFFE11D48),
                      shadows: [
                        Shadow(color: Colors.white, blurRadius: 3),
                        Shadow(color: Colors.black38, blurRadius: 6),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: 12,
            right: 12,
            top: MediaQuery.of(context).padding.top + 8,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(16),
              color: scheme.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Kembali',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.target.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                'Rute aktif',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Fokus rute',
                          onPressed: _recenter,
                          icon: const Icon(Icons.center_focus_strong),
                        ),
                        IconButton(
                          tooltip: 'Akhiri rute',
                          onPressed: _stop,
                          color: scheme.error,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _metric('Jarak', _distanceLabel, scheme.primary),
                        const SizedBox(width: 18),
                        _metric('Perkiraan', _etaLabel, scheme.primary),
                        const Spacer(),
                        if (_loading || _routing)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _error!,
                        style: TextStyle(fontSize: 11, color: scheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 18,
            child: FloatingActionButton.small(
              heroTag: 'directions-recenter',
              onPressed: _recenter,
              tooltip: 'Fokus rute',
              child: const Icon(Icons.my_location),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        Text(
          value,
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}
