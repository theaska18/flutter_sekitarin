import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';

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

class _OrderTrackScreenState extends State<OrderTrackScreen> {
  final MapController _map = MapController();
  final Distance _distance = const Distance();
  LatLng? _driver;
  List<LatLng> _route = const [];
  List<LatLng> _toPickup = const [];
  List<LatLng> _toDrop = const [];
  Timer? _poll;
  bool _loading = true;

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
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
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
      if (location is Map) {
        final next = LatLng(
          (location['lat'] as num).toDouble(),
          (location['lng'] as num).toDouble(),
        );
        final moved = _driver == null ||
            _distance.as(LengthUnit.Meter, _driver!, next) > 40;
        if (moved) {
          _driver = next;
          await _loadRoute();
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  bool _mapReady = false;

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

  void _fit() {
    if (!_mapReady || _route.isEmpty) return;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted) apply();
    });
  }

  IconData get _vehicleIcon {
    switch ('${widget.order['vehicle'] ?? ''}') {
      case 'motor':
        return Icons.two_wheeler;
      case 'mobil':
        return Icons.directions_car;
      case 'kurir':
        return Icons.delivery_dining;
      default:
        return Icons.local_taxi;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Lacak order'))),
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
                        color: const Color(0xFF2563EB),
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
                      width: 40,
                      height: 40,
                      child: Icon(_vehicleIcon,
                          color: const Color(0xFF2563EB), size: 34),
                    ),
                  if (_start != null)
                    Marker(
                      point: _start!,
                      width: 34,
                      height: 34,
                      child: const Icon(Icons.trip_origin,
                          color: Color(0xFF2563EB), size: 28),
                    ),
                  if (_end != null)
                    Marker(
                      point: _end!,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on,
                          color: Color(0xFFE11D48), size: 40),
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
              child: Center(child: CircularProgressIndicator()),
            ),
          Positioned(
            right: 12,
            bottom: 88,
            child: FloatingActionButton.small(
              heroTag: 'track-fit',
              tooltip: UiText.t(context, 'Lihat seluruh jalur'),
              onPressed: _fit,
              child: const Icon(Icons.zoom_out_map),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(_vehicleIcon, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.driverName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if ('${widget.order['created_at'] ?? ''}'.isNotEmpty)
                            Text(
                              '${UiText.t(context, 'Waktu order')}: '
                              '${formatWhen(widget.order['created_at'])}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontSize: 11),
                            ),
                          Builder(builder: (context) {
                            final pickupFirst = _driver != null &&
                                _start != null &&
                                _distance.as(
                                        LengthUnit.Meter, _driver!, _start!) >
                                    60;
                            return Text(
                              UiText.t(
                                context,
                                pickupFirst
                                    ? 'Menuju titik jemput'
                                    : 'Mengantar ke tujuan',
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: pickupFirst
                                    ? const Color(0xFF2563EB)
                                    : scheme.primary,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    if (_driver != null)
                      Builder(builder: (context) {
                        final toPickup = _start == null
                            ? 0
                            : _distance
                                .as(LengthUnit.Meter, _driver!, _start!)
                                .round();
                        final target = toPickup > 60 ? _start : _end;
                        if (target == null) return const SizedBox.shrink();
                        final meters = _distance
                            .as(LengthUnit.Meter, _driver!, target)
                            .round();
                        return Text(
                          '$meters m',
                          style: TextStyle(
                            color: toPickup > 60
                                ? const Color(0xFF2563EB)
                                : scheme.primary,
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
