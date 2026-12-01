import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../orders/provider_screen.dart';
import '../widgets/theme_map_tile_layer.dart';
import 'directions_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.active = true});

  final bool active;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  final _mapController = MapController();
  final _searchController = TextEditingController();
  final List<Map<String, dynamic>> _places = [];
  String _query = '';
  String? _typeFilter;
  bool _addressMode = false;
  bool _pickingPoint = false;
  bool _addressLoading = false;
  bool _locating = false;
  bool _addressSearched = false;
  List<Map<String, dynamic>> _addressResults = [];
  Timer? _addressDebounce;
  LatLng? _pickedPoint;
  String? _pickedName;
  String? _pickedAddress;
  static const double _minDataZoom = 14.5;
  LatLng _center = const LatLng(-6.9147, 107.6098);
  LatLng? _userLocation;
  bool _loading = true;
  bool _hasLocation = false;
  bool _tooFar = false;
  bool? _lastConsent;
  double _zoom = 16;
  double _radius = 1000;
  Timer? _poll;
  Timer? _moveDebounce;
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DirectionService.instance.addListener(_onDirectionChanged);
    if (widget.active && !_paused) {
      _refresh();
      _startPoll();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _poll?.cancel();
      _poll = null;
    } else if (state == AppLifecycleState.resumed) {
      _paused = false;
      if (widget.active) {
        _refresh();
        _startPoll();
      }
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (widget.active) {
      _refresh();
      _startPoll();
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _startPoll() {
    if (_paused) return;
    _poll ??= Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadPlaces(showLoading: false),
    );
  }

  void _onDirectionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchController.dispose();
    _addressDebounce?.cancel();
    DirectionService.instance.removeListener(_onDirectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _moveDebounce?.cancel();
    super.dispose();
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    _center = camera.center;
    _zoom = camera.zoom;
    _moveDebounce?.cancel();
    _moveDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      if (_zoom < _minDataZoom) {
        setState(() {
          _tooFar = true;
          _loading = false;
          _places.clear();
        });
        return;
      }
      _tooFar = false;
      _radius = _radiusForCamera(camera);
      _loadPlaces(showLoading: false);
    });
  }

  double _radiusForCamera(MapCamera camera) {
    final distance = const Distance().as(
      LengthUnit.Meter,
      camera.center,
      camera.visibleBounds.northEast,
    );
    return distance.clamp(150, 5000).toDouble();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final position = await LocationService.current();
    if (position != null) {
      if (mounted) {
        setState(() {
          _center = position;
          _userLocation = position;
          _hasLocation = true;
          _zoom = 16.5;
          _radius = 1000;
        });
      }
      try {
        _mapController.move(position, 16.5);
      } catch (_) {
        // The map may not be attached on the first frame.
      }
    }
    await _loadPlaces(showLoading: false);
  }

  Future<void> _loadPlaces({bool showLoading = true}) async {
    if (_zoom < _minDataZoom) {
      if (mounted) {
        setState(() {
          _tooFar = true;
          _loading = false;
          _places.clear();
        });
      }
      return;
    }
    if (showLoading) setState(() => _loading = true);
    final api = context.read<AuthStore>().api;
    try {
      final data = await api.get(
        'nearby',
        query: {
          'lat': '${_center.latitude}',
          'lng': '${_center.longitude}',
          'radius': '${_radius.round()}',
          'limit': '100',
        },
      );
      if (!mounted) return;
      setState(() {
        _places
          ..clear()
          ..addAll(
            data is Map && data['data'] is List
                ? (data['data'] as List).whereType<Map>().map(
                      (item) => Map<String, dynamic>.from(item),
                    )
                : const <Map<String, dynamic>>[],
          );
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    if (!_addressMode) return;
    _addressDebounce?.cancel();
    if (value.trim().length < 3) {
      setState(() {
        _addressResults = [];
        _addressSearched = false;
      });
      return;
    }
    _addressDebounce = Timer(const Duration(milliseconds: 400), _searchAddress);
  }

  Future<void> _searchAddress() async {
    final query = _query.trim();
    if (query.length < 3) return;
    setState(() => _addressLoading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/search',
        query: {
          'q': query,
          if (_userLocation != null) 'lat': '${_userLocation!.latitude}',
          if (_userLocation != null) 'lng': '${_userLocation!.longitude}',
          if (_deviceCountry != null) 'country': _deviceCountry!,
        },
      );
      if (!mounted || query != _query.trim()) return;
      _addressSearched = true;
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() => _addressResults = rows);
    } catch (_) {
      if (mounted) {
        setState(() {
          _addressResults = [];
          _addressSearched = true;
        });
      }
    } finally {
      if (mounted) setState(() => _addressLoading = false);
    }
  }

  Future<void> _pickAddress(Map<String, dynamic> result) async {
    final lat = result['lat'];
    final lng = result['lng'];
    if (lat is! num || lng is! num) return;
    final point = LatLng(lat.toDouble(), lng.toDouble());
    _searchController.clear();
    setState(() {
      _pickedPoint = point;
      _pickedName = '${result['name'] ?? result['address'] ?? ''}';
      _pickedAddress = '${result['address'] ?? ''}';
      _addressResults = [];
      _addressSearched = false;
      _query = '';
      _pickingPoint = false;
    });
    FocusScope.of(context).unfocus();
    _mapController.move(point, 17);
    await _showPickedPointSheet();
  }

  Future<void> _pickCenterPoint() async {
    if (_locating) return;
    final point = _mapController.camera.center;
    setState(() {
      _pickedPoint = point;
      _pickedName = '';
      _pickedAddress = '';
      _pickingPoint = false;
      _locating = true;
    });
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/reverse',
        query: {'lat': '${point.latitude}', 'lng': '${point.longitude}'},
      );
      final item = data is Map ? data['data'] : null;
      if (mounted && item is Map) {
        setState(() {
          _pickedName = '${item['name'] ?? ''}';
          _pickedAddress = '${item['address'] ?? ''}';
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _locating = false);
    }
    if (mounted) await _showPickedPointSheet();
  }

  Future<void> _onMapLongPress(LatLng point) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _pickingPoint = false;
      _pickedPoint = point;
      _pickedName = '';
      _pickedAddress = '';
    });
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/reverse',
        query: {'lat': '${point.latitude}', 'lng': '${point.longitude}'},
      );
      final item = data is Map ? data['data'] : null;
      if (mounted && item is Map) {
        setState(() {
          _pickedName = '${item['name'] ?? ''}';
          _pickedAddress = '${item['address'] ?? ''}';
        });
      }
    } catch (_) {}
    if (mounted) await _showPickedPointSheet();
  }

  Future<void> _showPickedPointSheet() async {
    final point = _pickedPoint;
    if (point == null) return;
    final name = (_pickedName ?? '').trim();
    final address = (_pickedAddress ?? '').trim();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name.isNotEmpty ? name : UiText.t(sheetContext, 'Tujuan'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(address,
                    style: Theme.of(sheetContext).textTheme.bodySmall),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${point.latitude.toStringAsFixed(6)}, '
                '${point.longitude.toStringAsFixed(6)}',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop('route'),
              icon: const Icon(Icons.directions),
              label: Text(UiText.t(sheetContext, 'Rute ke sini')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop('save'),
              icon: const Icon(Icons.bookmark_border),
              label: Text(UiText.t(sheetContext, 'Simpan favorit')),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop('clear'),
              icon: const Icon(Icons.delete_outline),
              label: Text(UiText.t(sheetContext, 'Hapus titik')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'route') {
      await _startDirection({
        'account_id': null,
        'display_name': name.isNotEmpty ? name : address,
        'lat': point.latitude,
        'lng': point.longitude,
      });
    } else if (action == 'save') {
      await _saveFavorite(point, name, address);
    } else if (action == 'clear') {
      setState(() {
        _pickedPoint = null;
        _pickedName = null;
        _pickedAddress = null;
      });
    }
  }

  Future<void> _saveFavorite(LatLng point, String name, String address) async {
    final controller = TextEditingController(
      text: name.isEmpty ? UiText.t(context, 'Titik favorit') : name,
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Simpan favorit')),
        content: TextField(
          controller: controller,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: UiText.t(dialogContext, 'Nama favorit'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    if (save != true) {
      controller.dispose();
      return;
    }
    final label = controller.text.trim();
    controller.dispose();
    if (label.isEmpty) return;
    try {
      await context.read<AuthStore>().api.post('me/favorite-places', {
        'name': label,
        'address': address,
        'lat': point.latitude,
        'lng': point.longitude,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Simpan favorit'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _showFavorites() async {
    List<Map<String, dynamic>> favorites = [];
    try {
      final data =
          await context.read<AuthStore>().api.get('me/favorite-places');
      favorites = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : [];
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text(UiText.t(sheetContext, 'Titik favorit'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (favorites.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(UiText.t(sheetContext, 'Belum ada favorit')),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: favorites.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final item = favorites[index];
                      return ListTile(
                        leading: const Icon(Icons.bookmark),
                        title: Text('${item['name'] ?? ''}'),
                        subtitle: item['address'] == null
                            ? null
                            : Text('${item['address']}'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _startDirection({
                            'account_id': null,
                            'display_name': item['name'],
                            'lat': item['lat'],
                            'lng': item['lng'],
                          });
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            try {
                              await context.read<AuthStore>().api.delete(
                                  'me/favorite-places/${item['favorite_id']}');
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              _showFavorites();
                            } catch (_) {}
                          },
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredPlaces {
    final query = _query.trim().toLowerCase();
    return _places.where((place) {
      if (_typeFilter != null && place['type_code'] != _typeFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      final haystack = '${place['display_name'] ?? ''} '
              '${place['handle'] ?? ''} '
              '${place['bio'] ?? ''} '
              '${place['type_code'] ?? ''}'
          .toLowerCase();
      return haystack.contains(query);
    }).toList()
      ..sort((a, b) => _distanceTo(a).compareTo(_distanceTo(b)));
  }

  Future<void> _showPlaceList() async {
    final places = _filteredPlaces;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  UiText.t(sheetContext, 'Daftar usaha'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: places.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          UiText.t(sheetContext, 'Tidak ada usaha yang cocok.'),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: places.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final place = places[index];
                          final type = place['type_code'] as String?;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  typeColor(type).withValues(alpha: 0.15),
                              child: Icon(
                                typeIcon(type),
                                color: typeColor(type),
                              ),
                            ),
                            title: Text(
                              '${place['display_name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${businessTypeName(sheetContext, type, '${place['type_label'] ?? ''}')}'
                              ' • ${_distanceLabel(_distanceTo(place))}',
                            ),
                            trailing: place['verified'] == true
                                ? const Icon(
                                    Icons.verified,
                                    size: 16,
                                    color: Color(0xFF16A34A),
                                  )
                                : null,
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _openPlace(place);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _distanceTo(Map<String, dynamic> place) {
    final from = _userLocation ?? _center;
    final point = LatLng(
      (place['lat'] as num).toDouble(),
      (place['lng'] as num).toDouble(),
    );
    return const Distance().as(LengthUnit.Meter, from, point).round();
  }

  /// Icons shrink as the map zooms out so they do not cover the map or pile up
  /// on top of each other.
  double get _markerScale => (0.5 + (_zoom - 14.5) * 0.16).clamp(0.5, 1.0);

  /// Google-Maps style POI: the original type glyph (no circular chip) with a
  /// soft white halo so it stays readable on any tile.
  Widget _placeMarkerIcon(Map<String, dynamic> place, double scale) {
    final type = place['type_code'] as String?;
    // Blue glyph for other businesses; grey when it is your own account or the
    // business is inactive.
    final isOwn = place['is_own'] == true;
    final verified = place['verified'] == true;
    final color = verified
        ? const Color(0xFF16A34A)
        : (isOwn || place['is_active'] == false)
            ? const Color(0xFF6B7280)
            : const Color(0xFF2563EB);
    return Icon(
      typeIcon(type),
      size: (20.4 * scale).clamp(12, 20.4),
      color: color,
      shadows: const [
        Shadow(color: Colors.white, blurRadius: 3),
        Shadow(color: Colors.white, blurRadius: 1.5),
        Shadow(color: Colors.black38, blurRadius: 4),
      ],
    );
  }

  Marker _placeMarker(Map<String, dynamic> place) {
    final scale = _markerScale;
    final showLabel = _zoom >= 15.5;
    final iconSize = (20.4 * scale).clamp(12, 20.4).toDouble();
    final name = '${place['display_name'] ?? ''}'.trim();
    final labelWidth = (110 * scale).clamp(64, 110).toDouble();
    // Labels go on the side with room: markers on the left half keep the name
    // to the right, markers on the right half put it to the left.
    final labelRight = (place['lng'] as num).toDouble() <= _center.longitude;
    final hasLabel = showLabel && name.isNotEmpty;
    final width = hasLabel ? iconSize + 4 + labelWidth : iconSize;
    final height = iconSize + 6;
    final iconCenter = hasLabel
        ? (labelRight ? iconSize / 2 : width - iconSize / 2)
        : width / 2;
    // flutter_map places the point at 0.5*W*(1 - alignment.x) inside the
    // marker, so this keeps the icon centre exactly on the coordinate.
    final alignX = 1 - 2 * iconCenter / width;
    final label = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: labelRight ? TextAlign.left : TextAlign.right,
      style: TextStyle(
        fontSize: (10 * scale).clamp(8, 10),
        fontWeight: FontWeight.w600,
        color: const Color(0xFF202124),
        height: 1.1,
        shadows: const [
          Shadow(color: Colors.white, blurRadius: 4),
          Shadow(color: Colors.white, blurRadius: 2),
          Shadow(color: Colors.black26, blurRadius: 5),
        ],
      ),
    );
    return Marker(
      point: LatLng(
        (place['lat'] as num).toDouble(),
        (place['lng'] as num).toDouble(),
      ),
      width: width,
      height: height,
      alignment: Alignment(alignX, 0),
      child: GestureDetector(
        onTap: () => _openPlace(place),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasLabel && !labelRight) ...[
              Expanded(child: label),
              const SizedBox(width: 4),
            ],
            Stack(
              clipBehavior: Clip.none,
              children: [_placeMarkerIcon(place, scale)],
            ),
            if (hasLabel && labelRight) ...[
              const SizedBox(width: 4),
              Expanded(child: label),
            ],
          ],
        ),
      ),
    );
  }

  String _distanceLabel(int meters) {
    return meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(1)} km'
        : '$meters m';
  }

  Future<void> _openPlace(Map<String, dynamic> place) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final type = place['type_code'] as String?;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: typeColor(type).withValues(alpha: 0.15),
                    child: Icon(typeIcon(type), color: typeColor(type)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${place['display_name'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${businessTypeName(sheetContext, type, '${place['type_label'] ?? ''}')} • ${_distanceLabel(_distanceTo(place))}',
                                style:
                                    Theme.of(sheetContext).textTheme.bodySmall,
                              ),
                            ),
                            if (place['is_own'] == true) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  UiText.t(sheetContext, 'Akunmu'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (place['verified'] == true) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16A34A),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  UiText.t(sheetContext, 'Terverifikasi'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (place['is_active'] == false) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blueGrey,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  UiText.t(sheetContext, 'Tutup'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (place['bio'] != null) ...[
                const SizedBox(height: 12),
                Text('${place['bio']}'),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (place['is_own'] != true) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(sheetContext).pop('chat'),
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: Text(UiText.t(sheetContext, 'Chat')),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(sheetContext).pop('view'),
                      icon: const Icon(Icons.storefront_outlined),
                      label: Text(
                        place['is_own'] == true
                            ? UiText.t(sheetContext, 'Lihat akun')
                            : UiText.t(sheetContext, 'Lihat & pesan'),
                      ),
                    ),
                  ),
                ],
              ),
              if (place['is_own'] != true) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop('route'),
                    icon: const Icon(Icons.directions),
                    label: Text(UiText.t(sheetContext, 'Rute ke sini')),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (result == 'route' && mounted) {
      await _startDirection(place);
      return;
    }
    if (result == 'view' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProviderScreen(
            accountId: place['account_id'] as int,
            initialName: place['display_name'] as String?,
          ),
        ),
      );
      return;
    }
    if (result != 'chat' || !mounted) return;
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': place['account_id'],
      });
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _startDirection(Map<String, dynamic> place) async {
    final lat = place['lat'];
    final lng = place['lng'];
    if (lat is! num || lng is! num) {
      showErrorSnack(
        context,
        UiText.t(context, 'Lokasi akun ini belum tersedia.'),
      );
      return;
    }
    final target = DirectionTarget(
      accountId: place['account_id'] is int ? place['account_id'] as int : null,
      name: '${place['display_name'] ?? UiText.t(context, 'Tujuan')}',
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
    final previous = DirectionService.instance.active;
    if (previous != null && previous.accountId != target.accountId) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
    if (mounted) setState(() {});
  }

  /// Country of the device (system locale), independent from the in-app
  /// language so Indonesian users searching in English still get local
  /// results first.
  String? get _deviceCountry {
    for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
      final code = locale.countryCode;
      if (code != null && code.length == 2) return code.toUpperCase();
    }
    return null;
  }

  bool get _resultsVisible =>
      _addressMode && (_addressResults.isNotEmpty || _addressLoading);

  Widget _modeChip(BuildContext context, bool address, String label) {
    final selected = _addressMode == address;
    return FilterChip(
      selected: selected,
      label: Text(label, style: const TextStyle(fontSize: 11)),
      onSelected: (_) {
        setState(() {
          _addressMode = address;
          _addressResults = [];
          _addressSearched = false;
          if (address) _query = _searchController.text;
        });
        if (address && _query.trim().length >= 3) _searchAddress();
      },
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _typeChip(BuildContext context, String? type, String label) {
    final selected = _typeFilter == type;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        selected: selected,
        label: Text(label, style: const TextStyle(fontSize: 11)),
        onSelected: (_) => setState(() => _typeFilter = selected ? null : type),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final consent = context.watch<AuthStore>().locationConsent;
    final selfMarkerSize = (42 * _markerScale).clamp(24, 42).toDouble();
    if (_lastConsent != consent) {
      _lastConsent = consent;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadPlaces(showLoading: false);
      });
    }
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: 16,
            minZoom: 12,
            maxZoom: 19,
            onPositionChanged: _onPositionChanged,
            onTap: (_, __) => FocusScope.of(context).unfocus(),
            onLongPress: (_, point) => _onMapLongPress(point),
          ),
          children: [
            const ThemeMapTileLayer(),
            // Counter-rotate markers so icons/labels stay upright when the
            // map is rotated (heading-up navigation).
            MarkerLayer(
              rotate: true,
              markers: [
                if (consent && _userLocation != null)
                  Marker(
                    point: _userLocation!,
                    width: selfMarkerSize,
                    height: selfMarkerSize,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.location_on,
                      size: selfMarkerSize,
                      color: const Color(0xFF1D4ED8),
                      shadows: const [
                        Shadow(color: Colors.white, blurRadius: 3),
                        Shadow(color: Colors.black38, blurRadius: 6),
                      ],
                    ),
                  ),
                if (_pickedPoint != null && !_pickingPoint)
                  Marker(
                    point: _pickedPoint!,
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
                if (!_pickingPoint)
                  for (final place in _filteredPlaces) _placeMarker(place),
              ],
            ),
          ],
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 10,
          child: Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _tooFar
                        ? Icons.zoom_in
                        : !consent
                            ? Icons.location_off
                            : (_hasLocation
                                ? Icons.near_me
                                : Icons.location_searching),
                    size: 18,
                    color: _tooFar
                        ? const Color(0xFFB45309)
                        : !consent
                            ? const Color(0xFFB45309)
                            : Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tooFar
                          ? UiText.t(
                              context,
                              'Perbesar peta untuk memuat akun di sekitar.',
                            )
                          : !consent
                              ? UiText.t(
                                  context,
                                  'Mode freeze. Aktifkan “Bagikan lokasi” di Setelan untuk melihat akun realtime.',
                                )
                              : _hasLocation
                                  ? UiText.t(context, '{0} akun · {1} m', [
                                      '${_filteredPlaces.length}',
                                      '${_radius.round()}',
                                    ])
                                  : UiText.t(
                                      context,
                                      'Aktifkan GPS untuk melihat sekitar',
                                    ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  InkResponse(
                    onTap: _showFavorites,
                    radius: 20,
                    child: Tooltip(
                      message: UiText.t(context, 'Titik favorit'),
                      child: Icon(
                        Icons.bookmark_border,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkResponse(
                    onTap: _showPlaceList,
                    radius: 20,
                    child: Tooltip(
                      message: UiText.t(context, 'Daftar usaha'),
                      child: Icon(
                        Icons.list_alt,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 76,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Material(
                elevation: 2,
                borderRadius: BorderRadius.circular(14),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: _onQueryChanged,
                  decoration: InputDecoration(
                    hintText: UiText.t(
                      context,
                      _addressMode ? 'Cari alamat…' : 'Cari usaha atau tempat',
                    ),
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: UiText.t(context, 'Bersihkan'),
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _query = '';
                                _addressResults = [];
                              });
                            },
                          ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _modeChip(context, false, UiText.t(context, 'Bisnis')),
                  const SizedBox(width: 6),
                  _modeChip(context, true, UiText.t(context, 'Alamat')),
                  if (_addressLoading) ...[
                    const Spacer(),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              if (!_addressMode) ...[
                const SizedBox(height: 6),
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _typeChip(context, null, UiText.t(context, 'Semua')),
                      for (final type in {
                        for (final place in _places)
                          if (place['type_code'] != null)
                            '${place['type_code']}'
                      })
                        _typeChip(
                          context,
                          type,
                          businessTypeName(context, type, type),
                        ),
                    ],
                  ),
                ),
              ] else if (_addressResults.isNotEmpty) ...[
                const SizedBox(height: 6),
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _addressResults.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final result = _addressResults[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.place_outlined, size: 20),
                          title: Text(
                            '${result['name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${result['address'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _pickAddress(result),
                        );
                      },
                    ),
                  ),
                ),
              ] else if (_addressSearched &&
                  _query.trim().length >= 3 &&
                  !_addressLoading) ...[
                const SizedBox(height: 6),
                Text(
                  UiText.t(context, 'Alamat tidak ditemukan'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (!_pickingPoint && !_resultsVisible)
          Positioned(
            right: 14,
            bottom: 72,
            child: FloatingActionButton.small(
              heroTag: 'pick-destination',
              onPressed: () => setState(() => _pickingPoint = true),
              tooltip: UiText.t(context, 'Pilih tujuan'),
              child: const Icon(Icons.add_location_alt_outlined),
            ),
          ),
        if (_pickingPoint) ...[
          // Red pin whose tip sits exactly on the map centre.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 44),
                child: Icon(
                  Icons.location_on,
                  size: 44,
                  color: Color(0xFFE11D48),
                  shadows: [
                    Shadow(color: Colors.white, blurRadius: 4),
                    Shadow(color: Colors.black38, blurRadius: 6),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 90,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      UiText.t(context, 'Geser peta untuk memilih titik'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                setState(() => _pickingPoint = false),
                            child: Text(UiText.t(context, 'Batal')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: _locating ? null : _pickCenterPoint,
                            child: _locating
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(UiText.t(context, 'Rute ke sini')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (!_pickingPoint && !_resultsVisible)
          Positioned(
            right: 14,
            bottom: 18,
            child: FloatingActionButton.small(
              onPressed: _refresh,
              tooltip: UiText.t(context, 'Muat ulang sekitar'),
              child: const Icon(Icons.refresh),
            ),
          ),
        Positioned(
          left: 12,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            color: Colors.white70,
            child: const Text(
              '© OpenStreetMap contributors',
              style: TextStyle(fontSize: 10),
            ),
          ),
        ),
      ],
    );
  }
}
