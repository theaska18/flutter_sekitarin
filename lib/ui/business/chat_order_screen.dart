import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';

/// Pick start/end points on a map and send a chat order to a driver account.
class ChatOrderScreen extends StatefulWidget {
  const ChatOrderScreen({
    super.key,
    required this.conversationId,
    required this.driverAccountId,
    required this.driverName,
  });

  final int conversationId;
  final int driverAccountId;
  final String driverName;

  @override
  State<ChatOrderScreen> createState() => _ChatOrderScreenState();
}

class _ChatOrderScreenState extends State<ChatOrderScreen> {
  final MapController _map = MapController();
  final Distance _distance = const Distance();
  final _price = TextEditingController();
  LatLng? _start;
  LatLng? _end;
  bool _pickStart = false;
  bool _routing = false;
  bool _sending = false;
  double _meters = 0;
  double _seconds = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final position = await LocationService.current();
    if (!mounted) return;
    setState(() {
      _start = position ?? const LatLng(-6.9147, 107.6098);
    });
    try {
      _map.move(_start!, 16);
    } catch (_) {}
    await _route();
  }

  Future<void> _route() async {
    final start = _start;
    final end = _end;
    if (start == null || end == null) return;
    setState(() {
      _routing = true;
      _error = null;
    });
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};${end.longitude},${end.latitude}'
        '?overview=false',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final route =
            data is Map && data['routes'] is List && data['routes'].isNotEmpty
                ? data['routes'][0]
                : null;
        if (route is Map) {
          _meters = (route['distance'] as num? ?? 0).toDouble();
          _seconds = (route['duration'] as num? ?? 0).toDouble();
        }
      }
    } catch (_) {
      _meters = _distance.as(LengthUnit.Meter, start, end);
      _seconds = _meters / 8;
    }
    if (!mounted) return;
    setState(() {
      _routing = false;
      _error = _meters > 0 ? null : UiText.t(context, 'Rute tidak ditemukan.');
    });
  }

  Future<void> _submit() async {
    final start = _start;
    final end = _end;
    if (start == null || end == null) {
      setState(
          () => _error = UiText.t(context, 'Tentukan titik awal dan tujuan.'));
      return;
    }
    setState(() => _sending = true);
    try {
      final priceText = _price.text.replaceAll(RegExp(r'[^0-9]'), '');
      final order = await context.read<AuthStore>().api.post(
        'conversations/${widget.conversationId}/chat-orders',
        {
          'driver_account_id': widget.driverAccountId,
          'start_lat': start.latitude,
          'start_lng': start.longitude,
          'start_mode': 'picked',
          'end_lat': end.latitude,
          'end_lng': end.longitude,
          'distance_m': _meters.round(),
          'duration_s': _seconds.round(),
          if (priceText.isNotEmpty) 'requester_price': int.parse(priceText),
        },
      );
      if (mounted) Navigator.of(context).pop(order['order']);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Order'))),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _start ?? const LatLng(-6.9147, 107.6098),
              initialZoom: 15,
              onTap: (_, point) {
                setState(() {
                  if (_pickStart || _start == null) {
                    _start = point;
                    _pickStart = false;
                  } else {
                    _end = point;
                  }
                });
                _route();
              },
            ),
            children: [
              const ThemeMapTileLayer(),
              MarkerLayer(
                markers: [
                  if (_start != null)
                    Marker(
                      point: _start!,
                      width: 34,
                      height: 34,
                      child: const Icon(Icons.trip_origin,
                          color: Color(0xFF2563EB), size: 30),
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
          Positioned(
            left: 12,
            right: 12,
            top: 10,
            child: Material(
              elevation: 3,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _pickStart
                            ? UiText.t(context, 'Ketuk peta untuk titik awal')
                            : UiText.t(
                                context, 'Ketuk peta untuk titik tujuan'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _pickStart = !_pickStart),
                      child: Text(
                        _pickStart
                            ? UiText.t(context, 'Tujuan')
                            : UiText.t(context, 'Titik awal'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(18),
              color: scheme.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.driverName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.route, size: 16, color: scheme.primary),
                        const SizedBox(width: 6),
                        Text(
                          _start == null || _end == null
                              ? UiText.t(context, 'Pilih titik awal dan tujuan')
                              : _routing
                                  ? UiText.t(context, 'Menghitung rute…')
                                  : '${(_meters / 1000).toStringAsFixed(1)} km · '
                                      '${(_seconds / 60).round()} mnt',
                        ),
                      ],
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _error!,
                          style: TextStyle(color: scheme.error, fontSize: 12),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: UiText.t(context, 'Harga awal (opsional)'),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _sending || _routing ? null : _submit,
                        icon: const Icon(Icons.send),
                        label: Text(UiText.t(context, 'Pesan driver')),
                      ),
                    ),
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
