import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../state/last_location.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../theme.dart';

/// Pick the pickup point and destination for a chat order. Points can be set by
/// tapping the map, searching an address, or using the current location.
class ChatOrderScreen extends StatefulWidget {
  const ChatOrderScreen({
    super.key,
    this.conversationId = 0,
    this.driverAccountId = 0,
    this.driverName = '',
    this.broadcast = false,
    this.vehicle = 'motor',
  });

  final int conversationId;
  final int driverAccountId;
  final String driverName;

  /// Publishes a fixed-price job to nearby drivers instead of sending a chat
  /// order to one driver.
  final bool broadcast;

  /// 'motor' or 'mobil' for automatic driver search.
  final String vehicle;

  @override
  State<ChatOrderScreen> createState() => _ChatOrderScreenState();
}

class _ChatOrderScreenState extends State<ChatOrderScreen> {
  final MapController _map = MapController();
  final Distance _distance = const Distance();
  final _price = TextEditingController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = const [];
  List<Map<String, dynamic>> _suggestions = const [];
  bool _searching = false;
  LatLng? _start;
  LatLng? _end;
  String _startLabel = '';
  String _endLabel = '';
  bool _pickStart = false;
  bool _review = false;
  bool _routing = false;
  bool _locating = false;
  bool _sending = false;
  bool _estimating = false;
  bool _searchFocused = false;
  String _autoPrice = '';
  double _meters = 0;
  double _seconds = 0;
  List<LatLng> _routePoints = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) setState(() => _searchFocused = _searchFocus.hasFocus);
    });
    _locate();
    _loadSuggestions();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _price.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final fresh = await LocationService.quick() ??
        await LocationService.lastKnown();
    final point = fresh?.point ?? LastLocation.cached;
    if (!mounted) return;
    if (point == null) {
      setState(() => _locating = false);
      showErrorSnack(context, UiText.t(context, 'Lokasi tidak aktif'));
      return;
    }
    if (fresh != null) LastLocation.save(point);
    setState(() {
      _locating = false;
      _start = point;
      _startLabel = UiText.t(context, 'Lokasi saya');
      _pickStart = false;
    });
    try {
      _map.move(_start!, 16);
    } catch (_) {}
    await _route();
    _reverseLabel(_start!, isStart: true);
  }

  Future<void> _route() async {
    final start = _start;
    final end = _end;
    if (start == null || end == null) return;
    setState(() {
      _routing = true;
      _error = null;
    });
    var points = <LatLng>[];
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};${end.longitude},${end.latitude}'
        '?overview=full&geometries=geojson',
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
          _seconds = realisticRouteSeconds(
            _meters,
            (route['duration'] as num? ?? 0).toDouble(),
          );
          final geometry = route['geometry'];
          final coords = geometry is Map ? geometry['coordinates'] : null;
          if (coords is List) {
            points = coords
                .whereType<List>()
                .where((c) => c.length >= 2)
                .map((c) => LatLng(
                      (c[1] as num).toDouble(),
                      (c[0] as num).toDouble(),
                    ))
                .toList();
          }
        }
      }
    } catch (_) {
      _meters = _distance.as(LengthUnit.Meter, start, end);
      _seconds = realisticRouteSeconds(_meters, _meters / 8);
    }
    if (!mounted) return;
    setState(() {
      _routing = false;
      _routePoints =
          _review ? (points.isNotEmpty ? points : [start, end]) : const [];
      _error = _meters > 0 ? null : UiText.t(context, 'Rute tidak ditemukan.');
    });
    if (_review) _fitRoute();
  }

  void _fitRoute() {
    final points = _routePoints;
    if (points.length < 2) return;
    void apply() {
      try {
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.fromLTRB(28, 170, 28, 250),
          ),
        );
      } catch (_) {}
    }

    apply();
    WidgetsBinding.instance.addPostFrameCallback((_) => apply());
  }

  Future<void> _loadSuggestions() async {
    try {
      final api = context.read<AuthStore>().api;
      final favoriteResponse = await api.get('me/favorite-places');
      final historyResponse = await api.get(
        'me/chat-orders',
        query: {'role': 'requester', 'limit': '10'},
      );
      final items = <Map<String, dynamic>>[];
      final seen = <String>{};
      void addItem(Map<String, dynamic> item, String type) {
        final lat = (item['lat'] as num?)?.toDouble();
        final lng = (item['lng'] as num?)?.toDouble();
        if (lat == null || lng == null) return;
        final key = '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
        if (!seen.add(key)) return;
        items.add({
          'name': '${item['name'] ?? item['label'] ?? ''}'.trim(),
          'address': '${item['address'] ?? ''}'.trim(),
          'lat': lat,
          'lng': lng,
          'type': type,
        });
      }

      final favorites = favoriteResponse['data'];
      if (favorites is List) {
        for (final row in favorites.whereType<Map>()) {
          addItem(Map<String, dynamic>.from(row), 'favorite');
        }
      }
      final history = historyResponse['data'];
      if (history is List) {
        for (final row in history.whereType<Map>()) {
          final order = Map<String, dynamic>.from(row);
          final end = order['end'];
          if (end is Map) {
            addItem(Map<String, dynamic>.from(end), 'history');
          }
        }
      }
      if (!mounted) return;
      setState(() => _suggestions = items.take(8).toList());
    } catch (_) {}
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.length < 3) {
      if (_results.isNotEmpty) setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searching = true);
      try {
        final origin = _pickStart ? (_end ?? _start) : _start;
        final data = await context.read<AuthStore>().api.get(
          'geocode/search',
          query: {
            'q': query,
            'lat': '${origin?.latitude ?? ''}',
            'lng': '${origin?.longitude ?? ''}',
            if (_deviceCountry != null) 'country': _deviceCountry!,
          },
        );
        if (!mounted) return;
        setState(() {
          _results = data is Map && data['data'] is List
              ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
              : const [];
        });
      } catch (_) {
        if (mounted) setState(() => _results = const []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  String? get _deviceCountry {
    for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
      final code = locale.countryCode;
      if (code != null && code.length == 2) return code.toUpperCase();
    }
    return null;
  }

  Future<void> _reverseLabel(LatLng point, {required bool isStart}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/reverse',
        query: {
          'lat': '${point.latitude}',
          'lng': '${point.longitude}',
        },
      );
      final first = data is Map && data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : null;
      final street = '${first?['street'] ?? ''}'.trim();
      final name = '${first?['name'] ?? ''}'.trim();
      final address = '${first?['address'] ?? ''}'.trim();
      final label = street.isNotEmpty
          ? street
          : (name.isNotEmpty
              ? name
              : (address.isNotEmpty ? address.split(',').first.trim() : ''));
      if (!mounted || label.isEmpty) return;
      setState(() {
        if (isStart) {
          _startLabel = label;
        } else {
          _endLabel = label;
        }
      });
    } catch (_) {}
  }

  void _selectResult(Map<String, dynamic> item) {
    final lat = (item['lat'] as num?)?.toDouble();
    final lng = (item['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final point = LatLng(lat, lng);
    final label = '${item['name'] ?? item['address'] ?? ''}'.trim();
    final setStart = _pickStart || _start == null;
    setState(() {
      if (setStart) {
        _start = point;
        _startLabel = label;
        _pickStart = false;
      } else {
        _end = point;
        _endLabel = label;
      }
      _routePoints = const [];
      _review = false;
      _search.clear();
      _results = const [];
    });
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      _map.move(point, 16);
    } catch (_) {}
    _route();
  }

  void _onMapTap(LatLng point) {
    final setStart = _pickStart || _start == null;
    setState(() {
      _routePoints = const [];
      _review = false;
      if (setStart) {
        _start = point;
        _startLabel = UiText.t(context, 'Titik peta');
        _pickStart = false;
      } else {
        _end = point;
        _endLabel = UiText.t(context, 'Titik peta');
      }
    });
    _reverseLabel(point, isStart: setStart);
    _route();
  }

  Future<void> _useMyLocation() async {
    final position = await LocationService.current();
    if (!mounted || position == null) return;
    setState(() {
      _start = position;
      _startLabel = UiText.t(context, 'Lokasi saya');
      _pickStart = false;
    });
    try {
      _map.move(position, 16);
    } catch (_) {}
    await _route();
    _reverseLabel(position, isStart: true);
  }

  Future<void> _estimatePrice({bool force = false}) async {
    final current = _price.text.trim();
    final isAuto = current.isNotEmpty && current == _autoPrice;
    if (current.isNotEmpty && !(force && isAuto)) return;
    if (force && isAuto) {
      _autoPrice = '';
      _price.text = '';
    }
    final start = _start;
    final end = _end;
    if (start == null || end == null) return;
    setState(() => _estimating = true);
    try {
      final response = await context.read<AuthStore>().api.post(
        'chat-orders/estimate',
        {
          'driver_account_id': widget.driverAccountId,
          'vehicle': widget.vehicle,
          'start_lat': start.latitude,
          'start_lng': start.longitude,
          'end_lat': end.latitude,
          'end_lng': end.longitude,
          'distance_m': _meters.round(),
          'duration_s': _seconds.round(),
        },
      );
      final estimate = response['estimate'];
      if (estimate is Map && estimate['enabled'] == true) {
        final price = (estimate['price'] as num?)?.round() ?? 0;
        if (price > 0 && mounted && _price.text.trim().isEmpty) {
          setState(() {
            _autoPrice = '$price';
            _price.text = _autoPrice;
          });
        }
      }
    } catch (_) {
      // Price is optional: leave the field empty when estimation fails.
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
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
      final order = widget.broadcast
          ? await context.read<AuthStore>().api.post(
                'broadcast',
                {
                  'kind': 'ride',
                  'vehicle': widget.vehicle,
                  'pickup_lat': start.latitude,
                  'pickup_lng': start.longitude,
                  'drop_lat': end.latitude,
                  'drop_lng': end.longitude,
                  'distance_m': _meters.round(),
                  'duration_s': _seconds.round(),
                  if (_startLabel.isNotEmpty) 'pickup_label': _startLabel,
                  if (_endLabel.isNotEmpty) 'drop_label': _endLabel,
                  if (priceText.isNotEmpty) 'price': int.parse(priceText),
                },
              )
          : await context.read<AuthStore>().api.post(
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
                  if (_startLabel.isNotEmpty) 'start_label': _startLabel,
                  if (_endLabel.isNotEmpty) 'end_label': _endLabel,
                  if (priceText.isNotEmpty) 'requester_price': int.parse(priceText),
                },
              );
      if (mounted) {
        Navigator.of(context).pop(
          widget.broadcast ? order['job'] : order['order'],
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _orderMapFab(
    BuildContext context, {
    required String heroTag,
    required String tooltip,
    required VoidCallback? onPressed,
    required Widget child,
  }) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: ExcludeSemantics(
                child: FloatingActionButton.small(
                  heroTag: heroTag,
                  onPressed: onPressed,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _zoomBy(double delta) {
    try {
      final camera = _map.camera;
      _map.move(camera.center, (camera.zoom + delta).clamp(4.0, 19.0));
    } catch (_) {}
  }

  void _swapPoints() {
    final start = _start;
    final startLabel = _startLabel;
    setState(() {
      _start = _end;
      _startLabel = _endLabel;
      _end = start;
      _endLabel = startLabel;
      _routePoints = const [];
      _review = false;
    });
    if (_start != null && _end != null) _route();
  }

  String get _distanceText {
    if (_start == null || _end == null) {
      return UiText.t(context, 'Pilih titik awal dan tujuan');
    }
    if (_routing) return UiText.t(context, 'Menghitung rute…');
    return '${(_meters / 1000).toStringAsFixed(1)} km · '
        '${(_seconds / 60).round()} ${UiText.t(context, 'mnt')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_review,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _review) {
          setState(() {
            _review = false;
            _routePoints = const [];
          });
          _map.move(_end ?? _start!, 16);
        }
      },
      child: Scaffold(
        // Keep the bottom panel anchored when the keyboard opens so it does
        // not cover the address search results.
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          automaticallyImplyLeading: !_searchFocused,
          toolbarHeight: 60,
          titleSpacing: _review ? null : 0,
          title: _review
              ? Text(
                  UiText.t(context, 'Order'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Padding(
                  padding: EdgeInsets.only(
                    left: _searchFocused ? 4 : 0,
                    right: 8,
                    top: 6,
                    bottom: 6,
                  ),
                  child: SizedBox(
                    height: 44,
                    child: TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      onChanged: _onSearchChanged,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: scheme.surfaceContainerHighest,
                        hintText: _pickStart
                            ? UiText.t(context, 'Cari alamat titik awal…')
                            : UiText.t(context, 'Cari alamat tujuan…'),
                        prefixIcon: _searchFocused
                            ? IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  FocusScope.of(context).unfocus();
                                  _searchFocus.unfocus();
                                },
                                icon: const Icon(Icons.arrow_back, size: 20),
                              )
                            : const Icon(Icons.search, size: 20),
                        prefixIconConstraints: const BoxConstraints(
                            minWidth: 44, minHeight: 44),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : (_search.text.isEmpty
                                ? null
                                : IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      _search.clear();
                                      setState(() => _results = const []);
                                    },
                                    icon: const Icon(Icons.close, size: 18),
                                  )),
                        suffixIconConstraints: const BoxConstraints(
                            minWidth: 44, minHeight: 44),
                        contentPadding: EdgeInsets.only(
                          left: _searchFocused ? 12 : 6,
                          right: 20,
                          top: 8,
                          bottom: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: scheme.primary),
                        ),
                      ),
                    ),
                  ),
                ),
                  ),
                ),
        ),
        body: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter:
                    _start ?? LastLocation.cached ?? const LatLng(-2.5, 118),
                initialZoom: _start != null || LastLocation.cached != null ? 15 : 5,
                minZoom: 4,
                onTap: (_, point) {
                  // Reviewing the route: map taps must not change the points.
                  if (_review) return;
                  _onMapTap(point);
                },
              ),
              children: [
                const ThemeMapTileLayer(),
                if (_review && _routePoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _routePoints,
                        strokeWidth: 5,
                        color: scheme.primary,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_start != null)
                      Marker(
                        point: _start!,
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: Icon(Icons.location_on,
                            color: context.sekitar.info, size: 38),
                      ),
                    if (_end != null)
                      Marker(
                        point: _end!,
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: Icon(Icons.location_on,
                            color: context.sekitar.accent, size: 40),
                      ),
                  ],
                ),
              ],
            ),
            if (!_review &&
                !_searchFocused &&
                _suggestions.isNotEmpty &&
                _search.text.trim().isEmpty)
              Positioned(
                left: 10,
                right: 10,
                top: 8,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: SizedBox(
                  height: 52,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _suggestions.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final item = _suggestions[index];
                      final isFavorite = item['type'] == 'favorite';
                      return Material(
                        color: scheme.surface,
                        elevation: 2,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _selectResult(item),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isFavorite
                                      ? Icons.star_outline
                                      : Icons.history,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 5),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 160),
                                  child: Text(
                                    '${item['name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                    ),
                  ),
                ),
              ),
            if (!_review &&
                _results.isNotEmpty &&
                _search.text.trim().isNotEmpty)
              Positioned(
                left: 10,
                right: 10,
                top: 8,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(16),
                  color: scheme.surface,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = _results[index];
                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 10),
                          leading: const Icon(Icons.place_outlined, size: 18),
                          title: Text(
                            '${item['name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${item['address'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          onTap: () => _selectResult(item),
                        );
                      },
                    ),
                  ),
                    ),
                  ),
                ),
              ),
            if (!_searchFocused && !_review)
              Positioned(
                left: 12,
                top: 62,
                child: Column(
                  children: [
                    _orderMapFab(
                      context,
                      heroTag: 'order-zoom-in',
                      tooltip: UiText.t(context, 'Perbesar peta'),
                      onPressed: () => _zoomBy(1),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 8),
                    _orderMapFab(
                      context,
                      heroTag: 'order-zoom-out',
                      tooltip: UiText.t(context, 'Perkecil peta'),
                      onPressed: () => _zoomBy(-1),
                      child: const Icon(Icons.remove),
                    ),
                  ],
                ),
              ),
            if (!_searchFocused)
              Positioned(
                right: 10,
                top: 62,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 2),
                    child: Text(
                      '© Google · © OpenStreetMap',
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
            if (!_searchFocused)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!_review)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _orderMapFab(
                            context,
                            heroTag: 'order-my-location',
                            tooltip: UiText.t(context, 'Lokasi saya'),
                            onPressed: _locating ? null : _useMyLocation,
                            child: _locating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location, size: 20),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.surface
                                    .withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 2),
                                child: Text(
                                  UiText.t(context, 'Lokasi saya'),
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(18),
                      color: scheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${UiText.t(context, 'Order ke')} '
                                    '${widget.driverName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _distanceText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            _PointRow(
                              icon: Icons.location_on,
                              color: context.sekitar.info,
                              role: UiText.t(context, 'Titik awal'),
                              label: _startLabel.isEmpty
                                  ? UiText.t(context, 'Belum dipilih')
                                  : _startLabel,
                              selected: _pickStart,
                              editable: !_review,
                              onTap: () => setState(() => _pickStart = true),
                            ),
                            Stack(
                              alignment: Alignment.centerRight,
                              children: [
                                _DottedConnector(color: scheme.outlineVariant),
                                SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: IconButton(
                                    tooltip: UiText.t(context, 'Tukar titik'),
                                    onPressed: _review ? null : _swapPoints,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    iconSize: 20,
                                    icon:
                                        const Icon(Icons.swap_vert, size: 20),
                                  ),
                                ),
                              ],
                            ),
                            _PointRow(
                              icon: Icons.location_on,
                              color: context.sekitar.accent,
                              role: UiText.t(context, 'Tujuan'),
                              label: _endLabel.isEmpty
                                  ? UiText.t(context, 'Belum dipilih')
                                  : _endLabel,
                              selected: !_pickStart,
                              editable: !_review,
                              onTap: () => setState(() => _pickStart = false),
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                      color: scheme.error, fontSize: 12),
                                ),
                              ),
                            const SizedBox(height: 8),
                            if (!_review) ...[
                              Text(
                                UiText.t(context,
                                    'Ketuk peta, cari alamat, atau pakai lokasi saya.'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed:
                                      _start == null || _end == null || _routing
                                          ? null
                                          : () async {
                                              FocusManager.instance.primaryFocus
                                                  ?.unfocus();
                                              setState(() => _review = true);
                                              if (_routePoints.isEmpty) {
                                                await _route();
                                              } else {
                                                _fitRoute();
                                              }
                                              await _estimatePrice(force: true);
                                            },
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(46),
                                  ),
                                  icon:
                                      const Icon(Icons.arrow_forward, size: 18),
                                  label: Text(UiText.t(context, 'Berikutnya')),
                                ),
                              ),
                            ] else ...[
                              Row(
                                children: [
                                  Icon(Icons.route,
                                      size: 15, color: scheme.primary),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      UiText.t(context, 'Review rute'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _review = false),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      minimumSize: const Size(0, 44),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                    ),
                                    child: Text(
                                      UiText.t(context, 'Ubah titik'),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              if (_routing || _estimating)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 6),
                                  child: LinearProgressIndicator(minHeight: 2),
                                ),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _price,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        hintText: UiText.t(
                                            context, 'Harga awal (opsional)'),
                                        prefixIcon: const Icon(
                                            Icons.payments_outlined,
                                            size: 18),
                                        prefixIconConstraints:
                                            const BoxConstraints(
                                                minWidth: 36, minHeight: 36),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 10),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.icon(
                                    onPressed: _sending || _routing || _estimating
                                        ? null
                                        : _submit,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                    ),
                                    icon: _sending
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white),
                                          )
                                        : const Icon(Icons.send, size: 18),
                                    label:
                                        Text(UiText.t(context,
                                            widget.broadcast
                                                ? 'Cari driver'
                                                : 'Pesan driver')),
                                  ),
                                ],
                              ),
                            ],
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
      ),
    );
  }
}

class _DottedConnector extends StatelessWidget {
  const _DottedConnector({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 10,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 15),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(
              3,
              (_) => Container(
                width: 2.5,
                height: 2.5,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PointRow extends StatelessWidget {
  const _PointRow({
    required this.icon,
    required this.color,
    required this.role,
    required this.label,
    required this.selected,
    required this.onTap,
    this.editable = true,
  });

  final IconData icon;
  final Color color;
  final String role;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: editable,
      selected: selected,
      label: '$role: $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: editable ? onTap : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.14) : null,
            borderRadius: BorderRadius.circular(10),
            border: selected
                ? Border.all(color: color.withValues(alpha: 0.55))
                : null,
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      role,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.15,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (editable)
                Icon(Icons.edit_outlined,
                    size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
