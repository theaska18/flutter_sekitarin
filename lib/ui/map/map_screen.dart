import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../../services/offline_tile_cache.dart';
import '../../state/auth_store.dart';
import '../../state/search_focus.dart';
import '../business/chat_order_screen.dart';
import '../chat/chat_room_screen.dart';
import '../../l10n/generated/app_localizations.dart';
import '../common.dart';
import '../orders/business_catalog_screen.dart';
import '../orders/provider_screen.dart';
import '../../state/last_location.dart';
import '../../state/order_navigation.dart';
import '../profile/account_profile_route.dart';
import '../../config.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/block_account_action.dart';
import '../widgets/report_account_dialog.dart';
import '../widgets/app_search_field.dart';
import '../widgets/theme_map_tile_layer.dart';
import 'area_business_sheet.dart';
import 'directions_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/type_glyph.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/route_icon.dart';
import '../widgets/fluent/app_messenger.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.active = true});

  final bool active;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  final _mapController = MapController();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final List<Map<String, dynamic>> _places = [];
  final List<Map<String, dynamic>> _areas = [];
  String _query = '';
  String? _typeFilter;
  bool _pickingPoint = false;
  bool _addressLoading = false;
  bool _locating = false;
  List<Map<String, dynamic>> _searchPlaces = const [];
  Timer? _businessDebounce;
  bool _businessSearching = false;
  List<Map<String, dynamic>> _addressResults = [];
  Timer? _addressDebounce;
  LatLng? _pickedPoint;
  Timer? _pickAddressTimer;
  bool _pickResolving = false;
  String? _pickedName;
  String? _pickedAddress;
  static const double _minDataZoom = 14.5;
  LatLng _center = LastLocation.cached ?? const LatLng(-2.5, 118);
  LatLng? _userLocation;
  bool? _lastConsent;
  double _zoom = LastLocation.cached == null ? 5 : 16;
  bool _userMovedMap = false;
  bool _locatingMe = false;
  bool _locationFailed = false;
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
      const Duration(seconds: 20),
      (_) => _loadPlaces(showLoading: false),
    );
  }

  void _onDirectionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pickAddressTimer?.cancel();
    searchFocusMode.value = false;
    _searchFocus.dispose();
    _searchController.dispose();
    _addressDebounce?.cancel();
    _businessDebounce?.cancel();
    DirectionService.instance.removeListener(_onDirectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _moveDebounce?.cancel();
    super.dispose();
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture) _userMovedMap = true;
    _center = camera.center;
    if (_pickingPoint) _schedulePickResolve();
    _zoom = camera.zoom;
    _moveDebounce?.cancel();
    _moveDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      if (_zoom < _minDataZoom) {
        setState(() => _places.clear());
        return;
      }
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

  /// Manual "focus" action: re-centre on the GPS point even if the user has
  /// panned the map before.
  Future<void> _focusLocation() async {
    _userMovedMap = false;
    await _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _locatingMe = _userLocation == null;
      _locationFailed = false;
    });
    // Last known position first (instant), then a fresh coarse fix.
    final known = await LocationService.lastKnown();
    if (!mounted) return;
    if (known != null) _applyLocation(known.point, persist: false);
    final fresh = await LocationService.quick();
    if (!mounted) return;
    if (fresh != null) {
      _applyLocation(fresh.point, persist: true);
    } else {
      setState(() {
        _locatingMe = false;
        _locationFailed = _userLocation == null;
      });
    }
    await _loadPlaces(showLoading: false);
  }

  void _applyLocation(LatLng point, {required bool persist}) {
    if (!mounted) return;
    setState(() {
      _userLocation = point;
      _locatingMe = false;
      _locationFailed = false;
      if (!_userMovedMap) {
        _center = point;
        _zoom = 16.5;
        _radius = 1000;
      }
    });
    if (persist) LastLocation.save(point);
    if (!_userMovedMap) {
      try {
        _mapController.move(point, 16.5);
      } catch (_) {
        // The map may not be attached on the first frame.
      }
    }
  }

  Future<void> _loadPlaces({bool showLoading = true}) async {
    if (_zoom < _minDataZoom) {
      if (mounted) {
        setState(() {
          _places.clear();
          _areas.clear();
        });
      }
      return;
    }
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
    }
    try {
      final areaData = await api.get(
        'areas',
        query: {
          'lat': '${_center.latitude}',
          'lng': '${_center.longitude}',
          'radius': '${_radius.round()}',
        },
      );
      if (!mounted) return;
      setState(() {
        _areas
          ..clear()
          ..addAll(
            areaData is Map && areaData['data'] is List
                ? (areaData['data'] as List).whereType<Map>().map(
                      (item) => Map<String, dynamic>.from(item),
                    )
                : const <Map<String, dynamic>>[],
          );
      });
    } catch (_) {
      // Areas are optional; the map still works when the endpoint is missing.
    }
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _businessDebounce?.cancel();
    _addressDebounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _searchPlaces = const [];
        _addressResults = [];
        _businessSearching = false;
        _addressLoading = false;
      });
      return;
    }
    // Businesses and addresses are searched together; each section appears
    // when it has results.
    _businessDebounce =
        Timer(const Duration(milliseconds: 300), _searchBusinesses);
    if (query.length >= 3) {
      _addressDebounce =
          Timer(const Duration(milliseconds: 350), _searchAddress);
    } else {
      setState(() {
        _addressResults = [];
      });
    }
  }

  Future<void> _searchBusinesses() async {
    final query = _query.trim();
    if (query.length < 2) return;
    final from = _userLocation ?? _center;
    setState(() => _businessSearching = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'nearby',
        query: {
          'lat': '${from.latitude}',
          'lng': '${from.longitude}',
          'radius': '50000',
          'limit': '40',
          'q': query,
        },
      );
      if (!mounted || query != _query.trim()) return;
      setState(() {
        _searchPlaces = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : const [];
      });
    } catch (_) {
      if (mounted) setState(() => _searchPlaces = const []);
    } finally {
      if (mounted) setState(() => _businessSearching = false);
    }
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
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      // Server order is a hint; guarantee nearest-first for the list.
      rows.sort((a, b) {
        final latA = a['lat'];
        final lngA = a['lng'];
        final latB = b['lat'];
        final lngB = b['lng'];
        final da = latA is num && lngA is num ? _distanceTo(a) : 1 << 30;
        final db = latB is num && lngB is num ? _distanceTo(b) : 1 << 30;
        return da.compareTo(db);
      });
      setState(() => _addressResults = rows);
    } catch (_) {
      if (mounted) {
        setState(() {
          _addressResults = [];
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
    final knownName = _pickedName ?? '';
    final knownAddress = _pickedAddress ?? '';
    setState(() {
      _pickedPoint = point;
      _pickedName = knownName;
      _pickedAddress = knownAddress;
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

  void _schedulePickResolve() {
    _pickAddressTimer?.cancel();
    if (mounted) setState(() => _pickResolving = true);
    _pickAddressTimer = Timer(const Duration(milliseconds: 650), () async {
      if (!mounted || !_pickingPoint) return;
      final point = _center;
      try {
        final data = await context.read<AuthStore>().api.get(
          'geocode/reverse',
          query: {'lat': '${point.latitude}', 'lng': '${point.longitude}'},
        );
        final item = data is Map ? data['data'] : null;
        if (!mounted || !_pickingPoint) return;
        if (item is Map) {
          setState(() {
            _pickedName = '${item['name'] ?? ''}';
            _pickedAddress = '${item['address'] ?? ''}';
          });
        }
      } catch (_) {
      } finally {
        if (mounted) setState(() => _pickResolving = false);
      }
    });
  }

  Future<void> _pickMyLocation() async {
    final point = _userLocation ?? await LocationService.current();
    if (point == null || !mounted) return;
    setState(() {
      _pickedPoint = point;
      _pickedName = '';
      _pickedAddress = '';
      _pickingPoint = false;
    });
    try {
      _mapController.move(point, 17);
    } catch (_) {}
    if (mounted) await _showPickedPointSheet();
  }

  Future<void> _showPickedPointSheet() async {
    final point = _pickedPoint;
    if (point == null) return;
    final name = (_pickedName ?? '').trim();
    final address = (_pickedAddress ?? '').trim();
    final action = await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = _schemeOf(sheetContext);
        final media = MediaQuery.sizeOf(sheetContext);
        final wide = media.width >= 700 || media.height < 500;
        final title = name.isNotEmpty
            ? name
            : UiText.t(sheetContext, 'Tujuan');
        final coords = '${point.latitude.toStringAsFixed(6)}, '
            '${point.longitude.toStringAsFixed(6)}';
        final info = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (address.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                address,
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              coords,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        final badge = Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(FluentIcons.location, size: 17, color: scheme.primary),
        );
        final routeButton = SizedBox(
          height: 44,
          child: FilledButton(
            onPressed: () => Navigator.of(sheetContext).pop('route'),
            child: _btnChild(
              const Icon(FluentIcons.map_directions, size: 17),
              Text(UiText.t(sheetContext, 'Rute ke sini')),
            ),
          ),
        );
        final saveButton = SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: () => Navigator.of(sheetContext).pop('save'),
            child: _btnChild(
              const Icon(FluentIcons.single_bookmark, size: 16),
              Text(UiText.t(sheetContext, 'Simpan favorit')),
            ),
          ),
        );
        final copyButton = SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: () => Navigator.of(sheetContext).pop('copy'),
            child: _btnChild(
              const Icon(FluentIcons.copy, size: 16),
              Text(UiText.t(sheetContext, 'Salin koordinat')),
            ),
          ),
        );
        final deleteButton = SizedBox(
          height: 44,
          child: Button(
            onPressed: () => Navigator.of(sheetContext).pop('clear'),
            style: _buttonStyle(foregroundColor: scheme.error),
            child: _btnChild(
              const Icon(FluentIcons.delete, size: 16),
              Text(UiText.t(sheetContext, 'Hapus titik')),
            ),
          ),
        );
        Widget circleAction({
          required IconData icon,
          required String tooltip,
          required VoidCallback onPressed,
          Color? color,
        }) {
          return SizedBox(
            width: 44,
            height: 44,
            child: Tooltip(
              message: tooltip,
              child: Button(
                onPressed: onPressed,
                style: _buttonStyle(
                  backgroundColor: Colors.transparent,
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  side: BorderSide(
                    color: scheme.outlineVariant,
                  ),
                  foregroundColor: color ?? scheme.onSurfaceVariant,
                ),
                child: Icon(icon, size: 18),
              ),
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: double.infinity,
                height: 34,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              if (wide)
                Row(
                  children: [
                    badge,
                    const SizedBox(width: 10),
                    Expanded(child: info),
                    const SizedBox(width: 10),
                    routeButton,
                    const SizedBox(width: 6),
                    circleAction(
                      icon: FluentIcons.single_bookmark,
                      tooltip: UiText.t(sheetContext, 'Simpan favorit'),
                      onPressed: () => Navigator.of(sheetContext).pop('save'),
                    ),
                    const SizedBox(width: 6),
                    circleAction(
                      icon: FluentIcons.copy,
                      tooltip: UiText.t(sheetContext, 'Salin koordinat'),
                      onPressed: () => Navigator.of(sheetContext).pop('copy'),
                    ),
                    const SizedBox(width: 6),
                    circleAction(
                      icon: FluentIcons.delete,
                      tooltip: UiText.t(sheetContext, 'Hapus titik'),
                      color: scheme.error,
                      onPressed: () => Navigator.of(sheetContext).pop('clear'),
                    ),
                  ],
                )
              else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    badge,
                    const SizedBox(width: 10),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 12),
                routeButton,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: saveButton),
                    const SizedBox(width: 8),
                    Expanded(child: copyButton),
                  ],
                ),
                const SizedBox(height: 6),
                deleteButton,
              ],
            ],
          ),
        );
      },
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
    } else if (action == 'copy') {
      await Clipboard.setData(ClipboardData(
        text: '${point.latitude.toStringAsFixed(6)}, '
            '${point.longitude.toStringAsFixed(6)}',
      ));
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Koordinat disalin.'));
      }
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
    final save = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Simpan favorit')),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(dialogContext, 'Nama favorit'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: controller, maxLength: 80)]),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ));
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
        showAppToast(context, UiText.t(context, 'Simpan favorit'));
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
    final landscape =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      maxWidth: landscape ? 760 : 620,
      builder: (sheetContext) => _FavoritesSheet(
        favorites: favorites,
        onPick: (item) {
          Navigator.of(sheetContext).pop();
          _startDirection({
            'account_id': null,
            'display_name': item['name'],
            'lat': item['lat'],
            'lng': item['lng'],
          });
        },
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

  List<Map<String, dynamic>> get _businessResults {
    final source = _query.trim().length >= 2 ? _searchPlaces : _filteredPlaces;
    final rows = _typeFilter == null
        ? List<Map<String, dynamic>>.from(source)
        : source
            .where((place) => place['type_code'] == _typeFilter)
            .toList();
    rows.sort((a, b) => _distanceTo(a).compareTo(_distanceTo(b)));
    return rows.take(20).toList();
  }

  /// Jump the map to a business picked from the search result list.
  Future<void> _focusBusiness(Map<String, dynamic> place) async {
    final lat = place['lat'];
    final lng = place['lng'];
    if (lat is! num || lng is! num) return;
    FocusScope.of(context).unfocus();
    _searchController.clear();
    setState(() {
      _query = '';
    });
    _mapController.move(LatLng(lat.toDouble(), lng.toDouble()), 17.5);
    await _openPlace(place);
  }

  Map<String, dynamic>? _areaById(Object? id) {
    if (id is! num) return null;
    for (final area in _areas) {
      if (area['area_id'] == id.toInt()) return area;
    }
    return null;
  }

  static bool _isAreaEligiblePlace(Map<String, dynamic> place) {
    final type = place['type_code'] as String?;
    if (type != null && (type.startsWith('driver_') || type == 'courier')) {
      return false;
    }
    final mode = '${place['location_mode'] ?? 'fixed'}';
    return mode == 'fixed';
  }

  Map<int, int> get _areaVisibleCounts {
    final counts = <int, int>{};
    for (final place in _filteredPlaces) {
      if (!_isAreaEligiblePlace(place)) continue;
      final id = place['area_id'];
      if (id is num) {
        counts[id.toInt()] = (counts[id.toInt()] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Zoom from which a zone ("wilayah") expands into individual businesses.
  /// Buildings keep the single grouped icon because their tenants share a pin.
  static const double _zoneExpandZoom = 18;

  bool _areaExpanded(Map<String, dynamic> area) {
    return area['type'] == 'area' && _zoom >= _zoneExpandZoom;
  }

  List<Map<String, dynamic>> get _visibleAreaMarkers {
    final result = <Map<String, dynamic>>[];
    for (final area in _areas) {
      final anchor = area['anchor'];
      if (anchor is! Map) continue;
      if (anchor['lat'] is! num || anchor['lng'] is! num) continue;
      if (_areaExpanded(area)) continue;
      result.add(area);
    }
    return result;
  }

  List<Map<String, dynamic>> get _placesOutsideAreas {
    return _filteredPlaces.where((place) {
      if (!_isAreaEligiblePlace(place)) return true;
      final id = place['area_id'];
      if (id is! num) return true;
      final area = _areaById(id);
      // Members of an expanded zone are drawn as individual markers again.
      return area != null && _areaExpanded(area);
    }).toList();
  }

  static LatLng? _areaLatLng(Map<String, dynamic> area) {
    final anchor = area['anchor'];
    if (anchor is! Map) return null;
    final lat = anchor['lat'];
    final lng = anchor['lng'];
    if (lat is! num || lng is! num) return null;
    return LatLng(lat.toDouble(), lng.toDouble());
  }

  List<LatLng> _areaPolygon(Map<String, dynamic> area) {
    final polygon = area['polygon'];
    if (polygon is! List) return const [];
    return polygon
        .whereType<Map>()
        .map((point) {
          final lat = point['lat'];
          final lng = point['lng'];
          if (lat is! num || lng is! num) return null;
          return LatLng(lat.toDouble(), lng.toDouble());
        })
        .whereType<LatLng>()
        .toList();
  }

  Color _areaColor(Map<String, dynamic> area) {
    return area['type'] == 'area'
        ? context.sekitar.success
        : context.sekitar.info;
  }

  /// Jump to an area and open the list of businesses inside it.
  Future<void> _focusArea(Map<String, dynamic> area, {int? highlightId}) async {
    FocusScope.of(context).unfocus();
    if (_query.isNotEmpty) {
      _searchController.clear();
      setState(() {
        _query = '';
        _addressResults = [];
      });
    }
    final points = _areaPolygon(area);
    try {
      if (points.length >= 3) {
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.fromLTRB(48, 140, 48, 220),
            maxZoom: 18,
          ),
        );
      } else {
        final anchor = _areaLatLng(area);
        if (anchor != null) _mapController.move(anchor, 17.5);
      }
    } catch (_) {}
    if (!mounted) return;
    final selected = await showAppSheet(context: context, isScrollControlled: true, builder: (_) => AreaBusinessSheet(
        area: area,
        from: _userLocation ?? _center,
        highlightAccountId: highlightId,
      ));
    if (selected != null && mounted) {
      await _openPlace(selected);
    }
  }

  /// Tapping a search result focuses its area when the business belongs to one.
  Future<void> _focusPlace(Map<String, dynamic> place) async {
    final area = _areaById(place['area_id']);
    if (area != null) {
      await _focusArea(area, highlightId: place['account_id'] as int?);
      return;
    }
    await _focusBusiness(place);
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
    final verified = place['verified'] == true;
    final busy = place['order_busy'] == true;
    // Blue is the default for every business; only a business that passed
    // business verification turns green, and a busy driver turns red.
    final color = busy
        ? context.sekitar.danger
        : verified
            ? context.sekitar.success
            : place['is_active'] == false
                ? context.sekitar.muted
                : context.sekitar.info;
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final isDriver =
        type != null && (type.startsWith('driver_') || type == 'courier');
    if (isDriver) {
      final size = (34 * scale).clamp(24, 34).toDouble();
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 2.4),
          boxShadow: const [
            BoxShadow(
              color: const Color(0x42000000),
              blurRadius: 5,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: TypeGlyph(
          type: type,
          size: size * 0.56,
          color: color,
        ),
      );
    }
    return TypeGlyph(
      type: type,
      size: (20.4 * scale).clamp(12, 20.4),
      color: color,
      shadows: dark
          ? null
          : const [
              Shadow(color: Colors.white, blurRadius: 3),
              Shadow(color: Colors.white, blurRadius: 1.5),
              Shadow(color: const Color(0x61000000), blurRadius: 4),
            ],
    );
  }

  Widget _areaMarkerIcon(
    Map<String, dynamic> area,
    int count,
    double scale,
  ) {
    final color = _areaColor(area);
    final size = (36 * scale).clamp(24, 36).toDouble();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(size * 0.3),
            border: Border.all(color: color, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 7,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            area['type'] == 'area' ? FluentIcons.city_next : FluentIcons.city_next,
            size: size * 0.56,
            color: color,
          ),
        ),
        if (count > 0)
          Positioned(
            right: -9,
            top: -9,
            child: Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: Colors.white, width: 1.8),
                boxShadow: const [
                  BoxShadow(color: const Color(0x42000000), blurRadius: 5),
                ],
              ),
              child: Center(
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Marker _areaMarker(Map<String, dynamic> area, int count) {
    final scale = _markerScale;
    final point = _areaLatLng(area)!;
    final showLabel = _zoom >= 15.5;
    final name = '${area['name'] ?? ''}'.trim();
    final iconSize = (34 * scale).clamp(22, 34).toDouble();
    final labelWidth = (140 * scale).clamp(82, 140).toDouble();
    final labelRight = point.longitude <= _center.longitude;
    final hasLabel = showLabel && name.isNotEmpty;
    final width = hasLabel
        ? iconSize + 4 + labelWidth + (count > 1 ? 8 : 0)
        : iconSize + 8;
    final height = iconSize + 8;
    final iconCenter = hasLabel
        ? (labelRight ? iconSize / 2 + 4 : width - iconSize / 2 - 4)
        : width / 2;
    final alignX = 1 - 2 * iconCenter / width;
    final label = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: labelRight ? TextAlign.left : TextAlign.right,
      style: TextStyle(
        fontSize: (11 * scale).clamp(10.5, 11.5),
        fontWeight: FontWeight.w700,
        color: FluentTheme.of(context).brightness == Brightness.dark
            ? Colors.white
            : _areaColor(area),
        height: 1.1,
        shadows: FluentTheme.of(context).brightness == Brightness.dark
            ? const [
                Shadow(color: const Color(0xDD000000), blurRadius: 5),
                Shadow(color: const Color(0x8A000000), blurRadius: 2),
              ]
            : const [
                Shadow(color: Colors.white, blurRadius: 4),
                Shadow(color: Colors.white, blurRadius: 2),
                Shadow(color: const Color(0x42000000), blurRadius: 5),
              ],
      ),
    );
    return Marker(
      point: point,
      width: width,
      height: height,
      alignment: Alignment(alignX, 0),
      child: GestureDetector(
        onTap: () => _focusArea(area),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasLabel && !labelRight) ...[
              Expanded(child: label),
              const SizedBox(width: 4),
            ],
            _areaMarkerIcon(area, count, scale),
            if (hasLabel && labelRight) ...[
              const SizedBox(width: 4),
              Expanded(child: label),
            ],
          ],
        ),
      ),
    );
  }

  Marker _placeMarker(Map<String, dynamic> place) {
    final scale = _markerScale;
    final driverType = place['type_code'] as String?;
    final isDriver = driverType != null &&
        (driverType.startsWith('driver_') || driverType == 'courier');
    // Driver pins stay clean: no name label, and a bigger circular badge.
    final showLabel = _zoom >= 15.5 && !isDriver;
    final iconSize = isDriver
        ? (34 * scale).clamp(24, 34).toDouble()
        : (20.4 * scale).clamp(12, 20.4).toDouble();
    final name = '${place['display_name'] ?? ''}'.trim();
    final labelWidth = (120 * scale).clamp(76, 120).toDouble();
    // Labels go on the side with room: markers on the left half keep the name
    // to the right, markers on the right half put it to the left.
    final labelRight = (place['lng'] as num).toDouble() <= _center.longitude;
    final hasLabel = showLabel && name.isNotEmpty;
    final width = hasLabel ? iconSize + 4 + labelWidth : iconSize;
    final height = iconSize + (isDriver ? 2 : 6);
    final iconCenter = hasLabel
        ? (labelRight ? iconSize / 2 : width - iconSize / 2)
        : width / 2;
    // flutter_map places the point at 0.5*W*(1 - alignment.x) inside the
    // marker, so this keeps the icon centre exactly on the coordinate.
    final alignX = 1 - 2 * iconCenter / width;
    final labelDark = FluentTheme.of(context).brightness == Brightness.dark;
    final label = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: labelRight ? TextAlign.left : TextAlign.right,
      style: TextStyle(
        fontSize: (11 * scale).clamp(10.5, 11.5),
        fontWeight: FontWeight.w600,
        color: labelDark ? Colors.white : const Color(0xFF202124),
        height: 1.1,
        // In dark mode a dark halo keeps white tags readable; never a white
        // glow, which looked like a blurry outline on the dark map.
        shadows: labelDark
            ? const [
                Shadow(color: const Color(0xDD000000), blurRadius: 5),
                Shadow(color: const Color(0x8A000000), blurRadius: 2),
              ]
            : const [
                Shadow(color: Colors.white, blurRadius: 4),
                Shadow(color: Colors.white, blurRadius: 2),
                Shadow(color: const Color(0x42000000), blurRadius: 5),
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

  /// Splits [text] into spans, bolding every case-insensitive match of [query].
  static List<InlineSpan> _highlightSpans(
      String text, String query, TextStyle highlight) {
    final needle = query.trim();
    if (needle.isEmpty) return [TextSpan(text: text)];
    final lowerText = text.toLowerCase();
    final lowerNeedle = needle.toLowerCase();
    final spans = <InlineSpan>[];
    var index = 0;
    while (index < text.length) {
      final found = lowerText.indexOf(lowerNeedle, index);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        spans.add(TextSpan(text: text.substring(index, found)));
      }
      spans.add(TextSpan(
        text: text.substring(found, found + needle.length),
        style: highlight,
      ));
      index = found + needle.length;
    }
    return spans.isEmpty ? [TextSpan(text: text)] : spans;
  }

  /// A short window around the first match so it is visible in the list.
  static String _matchSnippet(String text, String query, {int before = 32, int after = 60}) {
    final needle = query.trim();
    if (needle.isEmpty) return text;
    final at = text.toLowerCase().indexOf(needle.toLowerCase());
    if (at < 0) return text;
    final start = at - before < 0 ? 0 : at - before;
    final end = at + needle.length + after;
    final cut = text.substring(start, end > text.length ? text.length : end);
    return '${start > 0 ? '…' : ''}$cut${end < text.length ? '…' : ''}';
  }

  String _distanceLabel(int meters) {
    return meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(1)} km'
        : '$meters m';
  }

  String _placeEtaLabel(BuildContext context, int meters) {
    if (meters <= 0) return '';
    if (meters < 2000) {
      final mins = (meters / 75).ceil().clamp(1, 60);
      return UiText.t(context, '±{0} mnt jalan kaki', ['$mins']);
    }
    final mins = (meters / 500).ceil().clamp(1, 600);
    return UiText.t(context, '±{0} mnt berkendara', ['$mins']);
  }

  Future<void> _savePlaceFavorite(Map<String, dynamic> place) async {
    final lat = place['lat'];
    final lng = place['lng'];
    if (lat is! num || lng is! num) return;
    try {
      await context.read<AuthStore>().api.post('me/favorite-places', {
        'name': '${place['display_name'] ?? ''}',
        'address': '${place['bio'] ?? ''}',
        'lat': lat.toDouble(),
        'lng': lng.toDouble(),
      });
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Disimpan ke favorit.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sharePlace(Map<String, dynamic> place) async {
    final lat = place['lat'];
    final lng = place['lng'];
    final type = '${place['type_code'] ?? ''}';
    final parts = <String>[
      '${place['display_name'] ?? ''}',
      businessTypeName(context, type, '${place['type_label'] ?? ''}'),
      if (place['handle'] != null && '${place['handle']}'.isNotEmpty)
        '@${place['handle']}',
      _distanceLabel(_distanceTo(place)),
      if (lat is num && lng is num)
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    ];
    await Share.share(parts.join(' · '));
  }

  Future<void> _showReviewsSheet(
    BuildContext sheetContext,
    Map<String, dynamic> place,
    dynamic data,
  ) async {
    final summary = data is Map && data['summary'] is Map
        ? data['summary'] as Map
        : const {};
    final list = data is Map && data['data'] is List
        ? (data['data'] as List).whereType<Map>().toList()
        : const <Map>[];
    final count = summary['count'] is num ? (summary['count'] as num).toInt() : 0;
    final average =
        summary['average'] is num ? (summary['average'] as num).toDouble() : 0.0;
    final token = context.read<AuthStore>().api.accessToken;
    await showAppSheet(context: context, isScrollControlled: true, builder: (reviewContext) {
        final scheme = _schemeOf(reviewContext);
        return SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(reviewContext).height * 0.7,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${UiText.t(reviewContext, 'Ulasan')} ($count)',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (count > 0) ...[
                        Icon(FluentIcons.favorite_star,
                            size: 16, color: reviewContext.sekitar.warningBright),
                        const SizedBox(width: 4),
                        Text(
                          average.toStringAsFixed(1),
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(size: 1),
                Expanded(
                  child: list.isEmpty
                      ? Center(
                          child: Text(
                              UiText.t(reviewContext, 'Belum ada ulasan.')),
                        )
                      : ListView.separated(
                          itemCount: list.length,
                          separatorBuilder: (_, __) =>
                              const Divider(size: 1),
                          itemBuilder: (context, index) {
                            final review = list[index];
                            final avatarId =
                                review['reviewer_avatar_media_id'];
                            final rating = review['rating'] is num
                                ? (review['rating'] as num).toInt()
                                : 0;
                            final reply = '${review['reply_body'] ?? ''}'.trim();
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  16, 10, 16, 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipOval(
                                    child: SizedBox(
                                      width: 34,
                                      height: 34,
                                      child: avatarId is int && avatarId > 0
                                          ? AppNetworkImage(
                                              url: AppConfig.absoluteUrl(
                                                  '/api/v1/media/$avatarId'),
                                              headers: token == null ||
                                                      token.isEmpty
                                                  ? null
                                                  : {
                                                      'Authorization':
                                                          'Bearer $token'
                                                    },
                                              lowQuality: true,
                                              thumbnailWidth: 70,
                                            )
                                          : Container(
                                              color: scheme.primaryContainer,
                                              child: Icon(FluentIcons.contact,
                                                  size: 18,
                                                  color: scheme
                                                      .onPrimaryContainer),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${review['display_name'] ?? ''}',
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              timeAgoShort(
                                                  review['created_at']),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            for (var i = 1; i <= 5; i++)
                                              Icon(
                                                i <= rating
                                                    ? FluentIcons.favorite_star
                                                    : FluentIcons.favorite_star,
                                                size: 13,
                                                color: reviewContext.sekitar.warningBright,
                                              ),
                                          ],
                                        ),
                                        if ('${review['body'] ?? ''}'
                                            .trim()
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            '${review['body']}',
                                            style: const TextStyle(
                                                fontSize: 12.5, height: 1.3),
                                          ),
                                        ],
                                        if (reply.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color:
                                                  scheme.surfaceContainerHigh,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  place['display_name'] != null
                                                      ? '${place['display_name']}'
                                                      : '',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.primary,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  reply,
                                                  style: const TextStyle(
                                                      fontSize: 12),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      });
  }

  Widget _sheetStatusBadge(
    BuildContext context,
    String label,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Future<void> _openPlace(Map<String, dynamic> place) async {
    final api = context.read<AuthStore>().api;
    final ratingFuture = api.get('accounts/${place['account_id']}/reviews');
    final screenSize = MediaQuery.sizeOf(context);
    final result = await showAppSheet(
      context: context,
      isScrollControlled: true,
      maxWidth: screenSize.width > screenSize.height ? 720 : 620,
      builder: (sheetContext) {
        final sheetScheme = _schemeOf(sheetContext);
        final type = place['type_code'] as String?;
        final isDriver =
            type != null &&
            (type.startsWith('driver_') || type == 'courier');
        final isOwn = place['is_own'] == true;
        final media = MediaQuery.sizeOf(sheetContext);
        final landscape = media.width > media.height;
        final info = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: UiText.t(sheetContext, 'Lihat akun'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(sheetContext).pop('profile'),
                child: Row(
                  children: [
                    AccountTypeAvatar(
                      account: place,
                      radius: 22,
                      token: api.accessToken,
                      showStatusDot: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${place['display_name'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              if (place['verified'] == true) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  FluentIcons.completed,
                                  size: 16,
                                  color: sheetContext.sekitar.success,
                                ),
                              ],
                              const SizedBox(width: 2),
                              Icon(
                                FluentIcons.chevron_right,
                                size: 17,
                                color: sheetScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                          if (place['handle'] != null &&
                              '${place['handle']}'.isNotEmpty)
                            Text(
                              '@${place['handle']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FluentTheme.of(sheetContext)
                                  .typography
                                  .caption
                                  ?.copyWith(
                                    fontSize: 11.5,
                                    color: _schemeOf(sheetContext)
                                        .onSurfaceVariant,
                                  ),
                            ),
                          const SizedBox(height: 1),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${businessTypeName(sheetContext, type, '${place['type_label'] ?? ''}')} · ${_distanceLabel(_distanceTo(place))} · ${_placeEtaLabel(sheetContext, _distanceTo(place))}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: FluentTheme.of(sheetContext)
                                      .typography
                                      .caption
                                      ?.copyWith(fontSize: 11.5),
                                ),
                              ),
                              if (place['is_own'] == true) ...[
                                const SizedBox(width: 6),
                                _sheetStatusBadge(
                                  sheetContext,
                                  UiText.t(sheetContext, 'Kamu'),
                                  sheetScheme.primary,
                                ),
                              ],
                              if (place['is_active'] == false) ...[
                                const SizedBox(width: 6),
                                _sheetStatusBadge(
                                  sheetContext,
                                  UiText.t(sheetContext, 'Tutup'),
                                  sheetContext.sekitar.muted,
                                ),
                              ] else if (type != null &&
                                  type != 'personal') ...[
                                const SizedBox(width: 6),
                                _sheetStatusBadge(
                                  sheetContext,
                                  UiText.t(sheetContext, 'Buka'),
                                  sheetContext.sekitar.successText,
                                ),
                              ],
                              if (place['order_busy'] == true) ...[
                                const SizedBox(width: 6),
                                _sheetStatusBadge(
                                  sheetContext,
                                  UiText.t(sheetContext, 'Sibuk'),
                                  sheetContext.sekitar.warning,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (type != 'personal')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FutureBuilder<dynamic>(
                  future: ratingFuture,
                  builder: (ratingContext, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 26,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: ProgressRing(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    final data = snapshot.data;
                    final summary = data is Map && data['summary'] is Map
                        ? data['summary'] as Map
                        : null;
                    final count = summary != null && summary['count'] is num
                        ? (summary['count'] as num).toInt()
                        : 0;
                    final average =
                        summary != null && summary['average'] is num
                            ? (summary['average'] as num).toDouble()
                            : 0.0;
                    if (count <= 0) {
                      return SizedBox(
                        height: 20,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            UiText.t(ratingContext, 'Belum ada rating'),
                            style: FluentTheme.of(ratingContext)
                                .typography
                                .caption
                                ?.copyWith(fontSize: 11.5),
                          ),
                        ),
                      );
                    }
                    return Semantics(
                      button: true,
                      excludeSemantics: true,
                      label:
                          '${UiText.t(ratingContext, 'Rating')} ${average.toStringAsFixed(1)} ($count) · ${UiText.t(ratingContext, 'Lihat ulasan')}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            _showReviewsSheet(sheetContext, place, data),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 30),
                          child: Row(
                            children: [
                              for (var i = 1; i <= 5; i++)
                                Icon(
                                  i <= average.round()
                                      ? FluentIcons.favorite_star_fill
                                      : FluentIcons.favorite_star,
                                  size: 15,
                                  color: sheetContext
                                      .sekitar.warningBright,
                                ),
                              const SizedBox(width: 5),
                              Text(
                                average.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '($count)',
                                style: FluentTheme.of(ratingContext)
                                    .typography
                                    .caption
                                    ?.copyWith(fontSize: 11.5),
                              ),
                              const Spacer(),
                              Text(
                                UiText.t(ratingContext, 'Lihat ulasan'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _schemeOf(ratingContext).primary,
                                ),
                              ),
                              Icon(
                                FluentIcons.chevron_right,
                                size: 14,
                                color: _schemeOf(ratingContext).primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (place['bio'] != null &&
                '${place['bio']}'.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${place['bio']}',
                style: const TextStyle(fontSize: 12.5, height: 1.3),
              ),
            ],
          ],
        );

        final actions = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (!isOwn) ...[
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.of(sheetContext).pop('chat'),
                        child: _btnChild(
                          const Icon(FluentIcons.chat, size: 16),
                          Text(UiText.t(sheetContext, 'Chat')),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: FilledButton(
                      onPressed: () => Navigator.of(sheetContext)
                          .pop(isDriver && !isOwn ? 'order' : 'view'),
                      child: _btnChild(
                        isOwn
                            ? const Icon(FluentIcons.shop, size: 16)
                            : TypeGlyph.usesMotorbike(type)
                                ? TypeGlyph(
                                    type: type,
                                    size: 16,
                                    color: sheetScheme.onPrimary,
                                  )
                                : Icon(
                                    isDriver
                                        ? FluentIcons.taxi
                                        : FluentIcons.shop,
                                    size: 16,
                                  ),
                        Text(
                          isOwn
                              ? UiText.t(sheetContext, 'Lihat akun')
                              : isDriver
                                  ? UiText.t(sheetContext, 'Order')
                                  : UiText.t(sheetContext, 'Lihat & pesan'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (!isOwn) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.of(sheetContext).pop('route'),
                        child: _btnChild(
                          const Icon(FluentIcons.map_directions, size: 16),
                          Text(UiText.t(sheetContext, 'Rute ke sini')),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: UiText.t(sheetContext, 'Simpan favorit'),
                    child: SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.of(sheetContext).pop('favorite'),
                        child: _btnChild(
                          const Icon(FluentIcons.add_bookmark, size: 15),
                          Text(
                            UiText.t(sheetContext, 'Simpan'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: sheetScheme.outlineVariant
                            .withValues(alpha: 0.8),
                      ),
                    ),
                    child: _SheetMenuButton(
                      tooltip: UiText.t(sheetContext, 'Lainnya'),
                      onSelected: (value) =>
                          Navigator.of(sheetContext).pop(value),
                      items: [
                        ('share', UiText.t(sheetContext, 'Bagikan')),
                        ('report', UiText.t(sheetContext, 'Laporkan')),
                        ('block', UiText.t(sheetContext, 'Blokir')),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        );

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.height * 0.9),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, landscape ? 10 : 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 26,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: sheetScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (landscape)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: info),
                        const SizedBox(width: 16),
                        SizedBox(width: 292, child: actions),
                      ],
                    )
                  else ...[
                    info,
                    const SizedBox(height: 8),
                    actions,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    if (result == 'route' && mounted) {
      await _startDirection(place);
      return;
    }
    if (result == 'view' && mounted) {
      final isDriverPlace = '${place['type_code'] ?? ''}'.startsWith('driver_') ||
          '${place['type_code'] ?? ''}' == 'courier' ||
          '${place['type_code'] ?? ''}' == 'kurir_makanan';
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => isDriverPlace
              ? ProviderScreen(
                  accountId: place['account_id'] as int,
                  initialName: place['display_name'] as String?,
                )
              : BusinessCatalogScreen(
                  accountId: place['account_id'] as int,
                  initialName: place['display_name'] as String?,
                ),
        ),
      );
      return;
    }
    if (result == 'order' && mounted) {
      await _openOrderFor(place);
      return;
    }
    if (result == 'favorite' && mounted) {
      await _savePlaceFavorite(place);
      return;
    }
    if (result == 'share' && mounted) {
      await _sharePlace(place);
      return;
    }
    if (result == 'report' && mounted) {
      final accountId = place['account_id'];
      if (accountId is int) {
        await showReportAccountDialog(
          context,
          accountId: accountId,
          accountName: '${place['display_name'] ?? ''}',
        );
      }
      return;
    }
    if (result == 'block' && mounted) {
      final accountId = place['account_id'];
      if (accountId is int) {
        await blockAccountWithConfirmation(
          context,
          accountId,
          name: '${place['display_name'] ?? ''}',
        );
      }
      return;
    }
    if (result == 'profile' && mounted) {
      await openAccountProfile(
        context,
        place['account_id'] as int,
        initialName: place['display_name'] as String?,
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
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  /// Broadcast does not target a driver: the requester publishes a fixed-price
  /// job and any nearby driver can hold/take it.
  Widget _vehicleOption(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final scheme = _schemeOf(context);
    return _Surface(color: scheme.surfaceContainerHighest.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(14), child: GestureDetector(onTap: onTap, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.primary.withValues(alpha: 0.14),
                ),
                child: Icon(icon, size: 21, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(FluentIcons.chevron_right, size: 20, color: scheme.outline),
            ],
          ),
        )));
  }

  Future<void> _openBroadcast() async {
    final vehicle = await showAppSheet(context: context, isScrollControlled: true, builder: (sheetContext) => SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    UiText.t(sheetContext, 'Cari driver otomatis'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    UiText.t(sheetContext, 'Pilih kendaraan, harga diisi AI.'),
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          _schemeOf(sheetContext).onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _vehicleOption(
                    sheetContext,
                    icon: FluentIcons.cycling,
                    title: UiText.t(sheetContext, 'Order motor'),
                    subtitle: UiText.t(sheetContext,
                        'Cepat dan hemat untuk 1 penumpang atau paket kecil'),
                    onTap: () => Navigator.of(sheetContext).pop('motor'),
                  ),
                  const SizedBox(height: 8),
                  _vehicleOption(
                    sheetContext,
                    icon: FluentIcons.car,
                    title: UiText.t(sheetContext, 'Order mobil'),
                    subtitle: UiText.t(sheetContext,
                        'Muat lebih banyak untuk keluarga atau barang besar'),
                    onTap: () => Navigator.of(sheetContext).pop('mobil'),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Button(
                      style: _buttonStyle(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: Text(UiText.t(sheetContext, 'Batal')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ));
    if (vehicle == null || !mounted) return;
    final created = await Navigator.of(context).push<Map<String, dynamic>>(
      FluentPageRoute(
        builder: (_) => ChatOrderScreen(
          broadcast: true,
          vehicle: vehicle,
        ),
      ),
    );
    if (!mounted || created == null) return;
    showAppToast(context, AppLocalizations.of(context).broadcastSent);
  }

  /// Creates (or reuses) the direct conversation and opens the chat-order
  /// screen, matching the chat room's business menu "Order" action.
  Future<void> _openOrderFor(Map<String, dynamic> place) async {
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.post('conversations', {
        'type': 'direct',
        'account_id': place['account_id'],
      });
      final rawConversation = data['conversation'];
      final conversation = rawConversation is Map
          ? Map<String, dynamic>.from(rawConversation)
          : null;
      if (!mounted || conversation == null) return;
      final conversationId =
          conversation['conversation_id'] ?? conversation['id'];
      if (conversationId is! int) return;
      final created = await Navigator.of(context).push<Map<String, dynamic>>(
        FluentPageRoute(
          builder: (_) => ChatOrderScreen(
            conversationId: conversationId,
            driverAccountId: place['account_id'] as int,
            driverName: '${place['display_name'] ?? ''}',
          ),
        ),
      );
      if (!mounted || created == null) return;
      // The order lives in the chat with the driver: land there so the card
      // and its actions are visible instead of dropping the user on the map.
      openConversationRequest.value = conversation;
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
      final replace = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ));
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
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

  bool get _resultsVisible => _query.trim().length >= 2;

  Widget _resultSection(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: _schemeOf(context).onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _businessResultTile(BuildContext context, Map<String, dynamic> place) {
    final type = '${place['type_code'] ?? ''}';
    final query = _query.trim();
    final name = '${place['display_name'] ?? ''}';
    final bio = '${place['bio'] ?? ''}'.trim();
    final bioMatch = query.isNotEmpty &&
        bio.toLowerCase().contains(query.toLowerCase());
    final highlight = TextStyle(
      fontWeight: FontWeight.w800,
      color: _schemeOf(context).primary,
    );
    final meta = Text(
      [
        businessTypeName(context, type, type),
        if (('${place['unit_label'] ?? ''}').trim().isNotEmpty)
          '${place['unit_label']}',
      ].join(' • '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: FluentTheme.of(context).typography.caption,
    );
    final isOwn = place['is_own'] == true;
    return ListTile(leading: _CircleAvatar(radius: 14, backgroundColor: typeColor(context, type).withValues(alpha: 0.15), child: TypeGlyph(
          type: type,
          size: 16,
          color: typeColor(context, type),
        )), title: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: _highlightSpans(name, query, highlight)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isOwn) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: _schemeOf(context).primary.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                UiText.t(context, 'Kamu'),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: _schemeOf(context).primary,
                ),
              ),
            ),
          ],
        ],
      ), subtitle: bioMatch
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                meta,
                Text.rich(
                  TextSpan(children: _highlightSpans(
                    _matchSnippet(bio, query),
                    query,
                    highlight,
                  )),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FluentTheme.of(context).typography.caption?.copyWith(
                        color: _schemeOf(context).onSurfaceVariant,
                      ),
                ),
              ],
            )
          : meta, trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (place['verified'] == true) ...[
            Icon(
              FluentIcons.completed,
              size: 16,
              color: context.sekitar.success,
            ),
            const SizedBox(width: 6),
          ],
          Text(
            _distanceLabel(_distanceTo(place)),
            style: FluentTheme.of(context).typography.caption
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ), onPressed: () => _focusPlace(place));
  }

  Widget _addressResultTile(BuildContext context, Map<String, dynamic> result) {
    final highlight = TextStyle(
      fontWeight: FontWeight.w800,
      color: _schemeOf(context).primary,
    );
    return ListTile(leading: const Icon(FluentIcons.location, size: 20), title: Text.rich(
        TextSpan(
          children: _highlightSpans(
            '${result['name'] ?? ''}',
            _query.trim(),
            highlight,
          ),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ), subtitle: Text.rich(
        TextSpan(
          children: _highlightSpans(
            '${result['address'] ?? ''}',
            _query.trim(),
            highlight,
          ),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: FluentTheme.of(context).typography.caption,
      ), trailing: result['lat'] is num && result['lng'] is num
          ? Text(
              _distanceLabel(_distanceTo(result)),
              style: FluentTheme.of(context).typography.caption
                  ?.copyWith(fontWeight: FontWeight.w600),
            )
          : null, onPressed: () => _pickAddress(result));
  }

  Widget _typeChip(BuildContext context, String? type, String label) {
    final selected = _typeFilter == type;
    final standard = ToggleButtonThemeData.standard(FluentTheme.of(context));
    final compact = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 9, vertical: 0),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: SizedBox(
        height: 32,
        child: ToggleButton(
          checked: selected,
          onChanged: (_) =>
              setState(() => _typeFilter = selected ? null : type),
          style: ToggleButtonThemeData(
            checkedButtonStyle: standard.checkedButtonStyle?.merge(compact),
            uncheckedButtonStyle: compact,
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, height: 1.1),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchActionButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    int? badge,
  }) {
    final scheme = _schemeOf(context);
    final iconWidget = Icon(icon, size: 20, color: scheme.onSurfaceVariant);
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: _Surface(
          elevation: 2,
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: HoverButton(
            onPressed: onPressed,
            builder: (context, states) {
              final hovered = states.isHovered || states.isFocused;
              return Container(
                width: 44,
                height: 44,
                color: hovered
                    ? FluentTheme.of(context)
                        .resources
                        .subtleFillColorSecondary
                        .withValues(alpha: 0.5)
                    : Colors.transparent,
                alignment: Alignment.center,
                child: _AppBadge(
                  visible: badge != null && badge > 0,
                  label: Text(
                    '$badge',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: iconWidget,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Vertical toolbar on phones; compact 2x2 grid in landscape so the map
  /// keeps as much vertical space as possible.
  Widget _mapToolbarLayout(
    BuildContext context, {
    required bool landscape,
    required List<Widget> buttons,
  }) {
    if (!landscape) {
      return Column(mainAxisSize: MainAxisSize.min, children: buttons);
    }
    return SizedBox(
      width: 64,
      child: Wrap(
        children: buttons,
      ),
    );
  }

  Widget _mapToolButton(
    BuildContext context, {
    required String tooltip,
    required VoidCallback? onPressed,
    IconData? icon,
    Widget? iconWidget,
    Color? color,
    double size = 44,
    double iconSize = 20,
  }) {
    final scheme = _schemeOf(context);
    final theme = FluentTheme.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: ExcludeSemantics(
        child: Tooltip(
          message: tooltip,
          child: HoverButton(
            onPressed: onPressed,
            builder: (context, states) {
              final hovered = states.isHovered || states.isFocused;
              final pressed = states.isPressed;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: pressed
                      ? scheme.primary.withValues(alpha: 0.14)
                      : (hovered
                          ? theme.resources.subtleFillColorSecondary
                              .withValues(alpha: 0.6)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(size <= 38 ? 9 : 10),
                ),
                child: iconWidget ??
                    Icon(
                      icon,
                      size: iconSize,
                      color: color ?? scheme.onSurfaceVariant,
                    ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final consent = context.watch<AuthStore>().locationConsent;
    final scheme = _schemeOf(context);
    // Floating pill navigation overlays the map on phones only; tablets use
    // the side rail instead of a bottom bar.
    final mediaSize = MediaQuery.sizeOf(context);
    final landscape = mediaSize.width > mediaSize.height;
    final navInset = MediaQuery.viewPaddingOf(context).bottom;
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
            initialZoom: _zoom,
            minZoom: 4,
            maxZoom: 19,
            onPositionChanged: _onPositionChanged,
            onTap: (_, __) => FocusScope.of(context).unfocus(),
            onLongPress: (_, point) => _onMapLongPress(point),
          ),
          children: [
            const ThemeMapTileLayer(),
            // Area polygons are intentionally not drawn in the app map: the
            // building/zone marker and its business count are enough.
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
                      FluentIcons.location,
                      size: selfMarkerSize,
                      color: context.sekitar.info,
                      shadows: const [
                        Shadow(color: Colors.white, blurRadius: 3),
                        Shadow(color: const Color(0x61000000), blurRadius: 6),
                      ],
                    ),
                  ),
                if (_pickedPoint != null && !_pickingPoint)
                  Marker(
                    point: _pickedPoint!,
                    width: 46,
                    height: 46,
                    alignment: Alignment.topCenter,
                    child: Icon(
                      FluentIcons.location,
                      size: 46,
                      color: context.sekitar.accent,
                      shadows: [
                        Shadow(color: Colors.white, blurRadius: 3),
                        Shadow(color: const Color(0x61000000), blurRadius: 6),
                      ],
                    ),
                  ),
                if (!_pickingPoint) ...[
                  for (final area in _visibleAreaMarkers)
                    _areaMarker(
                      area,
                      _areaVisibleCounts[area['area_id'] as int] ?? 0,
                    ),
                  for (final place in _placesOutsideAreas) _placeMarker(place),
                ],
              ],
            ),
          ],
        ),
        Positioned(
          left: 12,
          top: _pickingPoint ? 64 : null,
          bottom: _pickingPoint ? null : 6 + navInset,
          child: Builder(
            builder: (context) {
              final dark = FluentTheme.of(context).brightness == Brightness.dark;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: dark ? const Color(0x8A000000) : const Color(0xB3FFFFFF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '© Google · © OpenStreetMap contributors',
                  style: TextStyle(
                    fontSize: 11,
                    color: dark ? Colors.white : const Color(0xDD000000),
                  ),
                ),
              );
            },
          ),
        ),
        if (_userLocation == null && (_locatingMe || _locationFailed))
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Card(child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_locatingMe)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: ProgressRing(strokeWidth: 2),
                          )
                        else
                          Icon(
                            FluentIcons.focus,
                            size: 18,
                            color: _schemeOf(context).error,
                          ),
                        const SizedBox(width: 8),
                        Text(
                          UiText.t(
                            context,
                            _locatingMe
                                ? 'Mencari lokasi…'
                                : 'Lokasi tidak aktif',
                          ),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        if (!_locatingMe && _locationFailed) ...[
                          const SizedBox(width: 6),
                          Button(
                            onPressed: _focusLocation,
                            style: _buttonStyle(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 44),
                            ),
                            child: Text(UiText.t(context, 'Coba lagi')),
                          ),
                        ],
                      ],
                    ),
                  )),
              ),
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          top: 10,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    mediaSize.width >= 700 ? 680 : double.infinity,
              ),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Surface(elevation: 2, borderRadius: BorderRadius.circular(22), child: AppSearchField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        hint: UiText.t(context, _pickingPoint ? 'Cari tempat atau alamat' : 'Cari bisnis atau alamat'),
                        onChanged: _onQueryChanged,
                        onFocusChange: (focused) =>
                            searchFocusMode.value = focused,
                        showClear: _query.isNotEmpty,
                        onClear: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                            _addressResults = [];
                            _searchPlaces = const [];
                            _businessSearching = false;
                            _addressLoading = false;
                          });
                        },
                      )),
                  ),
                  if (!_pickingPoint) ...[
                    const SizedBox(width: 6),
                    _searchActionButton(
                      context,
                      icon: FluentIcons.shop,
                      tooltip: UiText.t(context, '{0} bisnis', ['${_places.length}']),
                      badge: _places.length,
                      onPressed: _showNearbyPlaces,
                    ),
                    const SizedBox(width: 6),
                    _searchActionButton(
                      context,
                      icon: FluentIcons.refresh,
                      tooltip: UiText.t(context, 'Cari di area ini'),
                      onPressed: () => _loadPlaces(),
                    ),
                  ],
                ],
              ),
              if (!_pickingPoint) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 32,
                      child: ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0, 0.9, 1],
                        ).createShader(bounds),
                        blendMode: BlendMode.dstIn,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(right: 18),
                          children: [
                            _typeChip(
                                context, null, UiText.t(context, 'Semua')),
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
                    ),
                  ),
                  if (_addressLoading || _businessSearching) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              ],
              if (_query.trim().length >= 2) ...[
                const SizedBox(height: 6),
                if (_businessResults.isEmpty && _addressResults.isEmpty)
                  Text(
                    UiText.t(
                      context,
                      _addressLoading || _businessSearching
                          ? 'Mencari…'
                          : 'Bisnis atau alamat tidak ditemukan',
                    ),
                    style: FluentTheme.of(context).typography.caption,
                  )
                else
                  _Surface(elevation: 3, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias, child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: (mediaSize.height - 150).clamp(140.0, 340.0).toDouble(),
                      ),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          if (_businessResults.isNotEmpty) ...[
                            _resultSection(
                                context, UiText.t(context, 'Bisnis')),
                            for (final place in _businessResults)
                              _businessResultTile(context, place),
                          ],
                          if (_addressResults.isNotEmpty) ...[
                            _resultSection(
                                context, UiText.t(context, 'Alamat')),
                            for (final result in _addressResults)
                              _addressResultTile(context, result),
                          ],
                        ],
                      ),
                    )),
              ],
            ],
              ),
            ),
          ),
        ),
        if (_pickingPoint) ...[
          // Red pin whose tip sits exactly on the map centre.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 44),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: context.sekitar.accent.withValues(alpha: 0.55),
                          width: 2,
                        ),
                      ),
                    ),
                    Icon(
                      FluentIcons.location,
                      size: 44,
                      color: context.sekitar.accent,
                      shadows: [
                        Shadow(color: Colors.white, blurRadius: 4),
                        Shadow(color: const Color(0x61000000), blurRadius: 6),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: (mediaSize.width >= 700 || mediaSize.height < 500) &&
                    _pickingPoint
                ? 60
                : 12,
            right: 12,
            bottom: 12 + navInset,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: mediaSize.width >= 700 || mediaSize.height < 500
                      ? 760
                      : 560,
                ),
                child: Builder(
                  builder: (panelContext) {
                    final scheme = _schemeOf(panelContext);
                    final wide =
                        mediaSize.width >= 700 || mediaSize.height < 500;
                    final name = (_pickedName ?? '').trim();
                    final address = (_pickedAddress ?? '').trim();
                    final resolving = name.isEmpty && address.isEmpty;
                    final dist = _userLocation == null
                        ? null
                        : formatDistance(
                            const Distance().as(
                              LengthUnit.Meter,
                              _userLocation!,
                              _center,
                            ),
                          );

                    final info = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Geser peta untuk memilih titik'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (resolving)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_pickResolving) ...[
                                const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: ProgressRing(strokeWidth: 2),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  _pickResolving
                                      ? UiText.t(context, 'Mencari…')
                                      : '${_center.latitude.toStringAsFixed(6)}, '
                                          '${_center.longitude.toStringAsFixed(6)}',
                                  maxLines: wide ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          if (name.isNotEmpty)
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (address.isNotEmpty)
                            Text(
                              address,
                              maxLines: wide ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.25,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                        if (dist != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            dist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    );

                    final locateButton = SizedBox(
                      width: wide ? 44 : double.infinity,
                      height: 44,
                      child: Button(
                        onPressed: _locating ? null : _pickMyLocation,
                        style: _buttonStyle(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 0 : 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: wide
                            ? Tooltip(
                                message: UiText.t(
                                    context, 'Gunakan lokasi saya'),
                                child: const Icon(FluentIcons.focus,
                                    size: 17),
                              )
                            : _btnChild(
                                const Icon(FluentIcons.focus, size: 16),
                                Text(
                                  UiText.t(context, 'Gunakan lokasi saya'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                      ),
                    );

                    final cancelButton = SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () => setState(() {
                          _pickingPoint = false;
                          _pickResolving = false;
                        }),
                        child: Text(UiText.t(context, 'Batal')),
                      ),
                    );

                    final confirmButton = SizedBox(
                      height: 44,
                      child: FilledButton(
                        onPressed: _locating ? null : _pickCenterPoint,
                        child: _locating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: ProgressRing(
                                  strokeWidth: 2,
                                  activeColor: Colors.white,
                                ),
                              )
                            : _btnChild(
                                const Icon(FluentIcons.map_directions,
                                    size: 16),
                                Text(UiText.t(context, 'Rute ke sini')),
                              ),
                      ),
                    );

                    final badge = Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        FluentIcons.location,
                        size: 17,
                        color: scheme.primary,
                      ),
                    );

                    return Container(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: scheme.outlineVariant,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: EdgeInsets.fromLTRB(
                        14,
                        wide ? 10 : 14,
                        14,
                        wide ? 10 : 14,
                      ),
                      child: wide
                          ? Row(
                              children: [
                                badge,
                                const SizedBox(width: 10),
                                Expanded(child: info),
                                const SizedBox(width: 10),
                                locateButton,
                                const SizedBox(width: 6),
                                cancelButton,
                                const SizedBox(width: 8),
                                confirmButton,
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    badge,
                                    const SizedBox(width: 10),
                                    Expanded(child: info),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                locateButton,
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(child: cancelButton),
                                    const SizedBox(width: 8),
                                    Expanded(child: confirmButton),
                                  ],
                                ),
                              ],
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
        if (!_pickingPoint && !_resultsVisible)
          Positioned(
            right: 12,
            bottom: 10 + navInset,
            child: _Surface(
              elevation: 2,
              color: scheme.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: scheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: _mapToolbarLayout(
                  context,
                  landscape: landscape,
                  buttons: [
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Cari driver otomatis'),
                      onPressed: _openBroadcast,
                      icon: FluentIcons.taxi,
                      color: scheme.primary,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Titik favorit'),
                      onPressed: _showFavorites,
                      icon: FluentIcons.single_bookmark,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Pilih tujuan'),
                      onPressed: () {
                        setState(() {
                          _pickingPoint = true;
                          _pickedName = '';
                          _pickedAddress = '';
                        });
                        _schedulePickResolve();
                      },
                      iconWidget: RouteArrowIcon(
                        size: 16,
                        color: scheme.primary,
                      ),
                      color: scheme.primary,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Fokus ke lokasi saya'),
                      onPressed: _focusLocation,
                      icon: FluentIcons.location,
                      size: 32,
                      iconSize: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (!_resultsVisible)
          Positioned(
            left: 12,
            top: landscape ? 100 : 118,
            child: _Surface(
              elevation: 2,
              color: scheme.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: scheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: _mapToolbarLayout(
                  context,
                  landscape: landscape,
                  buttons: [
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Perbesar'),
                      onPressed: () => _zoomBy(1),
                      icon: FluentIcons.add,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Perkecil'),
                      onPressed: () => _zoomBy(-1),
                      icon: FluentIcons.remove,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Legenda'),
                      onPressed: _showLegend,
                      icon: FluentIcons.list,
                      size: 32,
                      iconSize: 16,
                    ),
                    _mapToolButton(
                      context,
                      tooltip: UiText.t(context, 'Unduh peta offline'),
                      onPressed: _downloadOfflineMap,
                      icon: FluentIcons.download,
                      size: 32,
                      iconSize: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _downloadOfflineMap() async {
    final center = _userLocation ?? _center;
    final radius = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                UiText.t(sheetContext, 'Simpan area offline'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                UiText.t(
                  sheetContext,
                  'Pilih radius area yang akan diunduh untuk dipakai tanpa internet.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            ListTile(leading: const Icon(FluentIcons.map_layers), title: Text(UiText.t(sheetContext, 'Radius {0} km', ['1'])), onPressed: () => Navigator.of(sheetContext).pop(1.0)),
            ListTile(leading: const Icon(FluentIcons.map_layers), title: Text(UiText.t(sheetContext, 'Radius {0} km', ['3'])), onPressed: () => Navigator.of(sheetContext).pop(3.0)),
            const SizedBox(height: 6),
          ],
        ),
      ));
    if (radius == null || !mounted) return;
    final progress = ValueNotifier<(int, int)>((0, 0));
    final cancelled = ValueNotifier<bool>(false);
    var finished = false;
    BuildContext? dialogContext;
    final dialogFuture = showAppDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dctx) {
        dialogContext = dctx;
        return AppAlertDialog(
          title: Text(UiText.t(dctx, 'Unduh peta offline')),
          content: ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (context, value, _) {
              final total = value.$2;
              final ratio = total > 0 ? value.$1 / total : null;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    total > 0
                        ? UiText.t(context, 'Mengunduh peta… {0}%', [
                            '${(ratio! * 100).round()}',
                          ])
                        : UiText.t(context, 'Menyiapkan peta…'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  ProgressBar(
                    value: ratio == null
                        ? null
                        : (ratio.clamp(0.0, 1.0) * 100),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SizedBox(
                      height: 30,
                      child: Button(
                        onPressed: () {
                          cancelled.value = true;
                          Navigator.of(dctx).pop();
                        },
                        style: ButtonStyle(
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 12),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        child: Text(
                          UiText.t(dctx, 'Batal'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    dialogFuture.whenComplete(() {
      if (!finished) cancelled.value = true;
    });
    var count = 0;
    try {
      count = await OfflineTileCache.prefetchArea(
        lat: center.latitude,
        lng: center.longitude,
        radiusKm: radius,
        onProgress: (done, total) => progress.value = (done, total),
        isCancelled: () => cancelled.value,
      );
    } catch (_) {}
    finished = true;
    final wasCancelled = cancelled.value;
    if (mounted && !wasCancelled && dialogContext != null) {
      try {
        Navigator.of(dialogContext!, rootNavigator: true).pop();
      } catch (_) {}
    }
    // Keep the notifiers alive until the dialog route has finished its
    // closing animation; disposing here caused "used after dispose" crashes.
    if (!mounted || wasCancelled) return;
    showAppToast(context, count > 0
              ? UiText.t(context, 'Peta offline tersimpan ({0} tile).', [
                  '$count',
                ])
              : UiText.t(context, 'Gagal mengunduh peta offline.'),);
  }

  void _zoomBy(double delta) {
    try {
      final camera = _mapController.camera;
      final zoom = (camera.zoom + delta).clamp(4.0, 19.0);
      _mapController.move(camera.center, zoom);
    } catch (_) {}
  }

  void _showLegend() {
    final scheme = _schemeOf(context);
    Widget row(IconData icon, Color color, String label) => ListTile(leading: Icon(icon, color: color, size: 22), title: Text(label, style: const TextStyle(fontSize: 13)));
    showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 0, 6),
                  child: Text(
                    UiText.t(sheetContext, 'Legenda'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              row(FluentIcons.location, sheetContext.sekitar.info,
                  UiText.t(sheetContext, 'Lokasi Anda')),
              row(FluentIcons.shop, sheetContext.sekitar.success,
                  UiText.t(sheetContext, 'Area / bangunan')),
              row(FluentIcons.shop, scheme.primary,
                  UiText.t(sheetContext, 'Bisnis')),
              row(FluentIcons.taxi, sheetContext.sekitar.info,
                  UiText.t(sheetContext, 'Driver')),
            ],
          ),
        ),
      ));
  }

  void _showNearbyPlaces() {
    final places = [..._places]
      ..sort((a, b) => ((a['distance_m'] as num?) ?? double.infinity)
          .compareTo((b['distance_m'] as num?) ?? double.infinity));
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      maxWidth: landscape ? 760 : 620,
      builder: (sheetContext) => _NearbyPlacesSheet(
        places: places,
        token: sheetContext.read<AuthStore>().api.accessToken,
        onPick: (place) {
          Navigator.of(sheetContext).pop();
          _openPlace(place);
        },
      ),
    );
  }
}

class _NearbyPlacesSheet extends StatefulWidget {
  const _NearbyPlacesSheet({
    required this.places,
    required this.token,
    required this.onPick,
  });

  final List<Map<String, dynamic>> places;
  final String? token;
  final ValueChanged<Map<String, dynamic>> onPick;

  @override
  State<_NearbyPlacesSheet> createState() => _NearbyPlacesSheetState();
}

class _NearbyPlacesSheetState extends State<_NearbyPlacesSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.places;
    return widget.places.where((place) {
      final type = '${place['type_code'] ?? ''}';
      final haystack = '${place['display_name'] ?? ''} '
              '${place['handle'] ?? ''} '
              '${place['bio'] ?? ''} '
              '$type '
              '${businessTypeName(context, type, type)}'
          .toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final primary = theme.resources.textFillColorPrimary;
    final secondary = theme.resources.textFillColorSecondary;
    final divider = theme.resources.dividerStrokeColorDefault;
    final maxHeight = media.height * (landscape ? 0.86 : 0.72);
    final rows = _filtered;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 3),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(12, 2, 8, landscape ? 4 : 6),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(FluentIcons.shop, size: 16, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      UiText.t(context, '{0} bisnis', [
                        '${widget.places.length}',
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.places.length > 3)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: AppSearchField(
                  controller: _search,
                  hint: UiText.t(context, 'Cari bisnis atau alamat'),
                  showClear: _query.isNotEmpty,
                  onClear: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            Container(height: 0.6, color: divider.withValues(alpha: 0.6)),
            if (widget.places.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        FluentIcons.shop,
                        size: 22,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      UiText.t(context, 'Tidak ada bisnis di sekitar'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              )
            else if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                child: Text(
                  UiText.t(context, 'Tidak ada bisnis yang cocok'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondary,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => Container(
                    height: 0.6,
                    margin: const EdgeInsetsDirectional.only(
                      start: 56,
                      end: 12,
                    ),
                    color: divider.withValues(alpha: 0.55),
                  ),
                  itemBuilder: (context, index) {
                    final place = rows[index];
                    final type =
                        '${place['type_code'] ?? 'personal'}';
                    final distance = place['distance_m'] != null
                        ? formatDistance(place['distance_m'])
                        : '';
                    final meta = [
                      businessTypeName(context, type, type),
                      if (distance.isNotEmpty) distance,
                    ].where((part) => part.isNotEmpty).join(' · ');
                    return ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(
                        10,
                        2,
                        8,
                        2,
                      ),
                      leading: AccountTypeAvatar(
                        account: place,
                        radius: 19,
                        token: widget.token,
                        showBadge: true,
                        showStatusDot: true,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${place['display_name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                          if (place['is_own'] == true) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                UiText.t(context, 'Kamu'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: secondary,
                        ),
                      ),
                      trailing: Icon(
                        FluentIcons.chevron_right,
                        size: 16,
                        color: secondary,
                      ),
                      onPressed: () => widget.onPick(place),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FavoritesSheet extends StatefulWidget {
  const _FavoritesSheet({required this.favorites, required this.onPick});

  final List<Map<String, dynamic>> favorites;
  final ValueChanged<Map<String, dynamic>> onPick;

  @override
  State<_FavoritesSheet> createState() => _FavoritesSheetState();
}

class _FavoritesSheetState extends State<_FavoritesSheet> {
  late List<Map<String, dynamic>> _items =
      List<Map<String, dynamic>>.from(widget.favorites);
  final Set<String> _busy = <String>{};

  Future<void> _delete(Map<String, dynamic> item) async {
    final rawId = item['favorite_id'];
    if (rawId == null) return;
    final key = '$rawId';
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await context.read<AuthStore>().api.delete(
            'me/favorite-places/$rawId',
          );
      if (!mounted) return;
      setState(() {
        _busy.remove(key);
        _items.removeWhere((row) => '${row['favorite_id']}' == key);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy.remove(key));
      showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final primary = theme.resources.textFillColorPrimary;
    final secondary = theme.resources.textFillColorSecondary;
    final divider = theme.resources.dividerStrokeColorDefault;
    final maxHeight = media.height * (landscape ? 0.86 : 0.68);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 3),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                2,
                8,
                landscape ? 5 : 7,
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.single_bookmark_solid,
                      size: 16,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            UiText.t(context, 'Titik favorit'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${_items.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 0.6, color: divider.withValues(alpha: 0.6)),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        FluentIcons.single_bookmark,
                        size: 22,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      UiText.t(context, 'Belum ada favorit'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      UiText.t(
                        context,
                        'Simpan tempat dari peta agar mudah dibuka lagi.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: secondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => Container(
                    height: 0.6,
                    margin: const EdgeInsetsDirectional.only(
                      start: 52,
                      end: 12,
                    ),
                    color: divider.withValues(alpha: 0.55),
                  ),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    final name = '${item['name'] ?? ''}'.trim();
                    final address = '${item['address'] ?? ''}'.trim();
                    final busy = _busy.contains('${item['favorite_id']}');
                    return ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(
                        10,
                        2,
                        6,
                        2,
                      ),
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          FluentIcons.single_bookmark_solid,
                          size: 17,
                          color: accent,
                        ),
                      ),
                      title: Text(
                        name.isEmpty
                            ? UiText.t(context, 'Titik favorit')
                            : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                      subtitle: address.isEmpty
                          ? null
                          : Text(
                              address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.3,
                                color: secondary,
                              ),
                            ),
                      onPressed: () => widget.onPick(item),
                      trailing: Tooltip(
                        message: UiText.t(context, 'Hapus'),
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: IconButton(
                            iconButtonMode: IconButtonMode.small,
                            style: const ButtonStyle(
                              padding: WidgetStatePropertyAll(EdgeInsets.zero),
                            ),
                            onPressed: busy ? null : () => _delete(item),
                            icon: busy
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: ProgressRing(strokeWidth: 1.8),
                                  )
                                : Icon(
                                    FluentIcons.delete,
                                    size: 16,
                                    color: secondary,
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppBadge extends StatelessWidget {
  const _AppBadge({
    required this.visible,
    required this.label,
    required this.child,
  });
  final bool visible;
  final Widget label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    final palette = context.sekitar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -6,
          end: -8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: palette.danger,
              borderRadius: BorderRadius.circular(9),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: palette.danger.basedOnLuminance(),
              ),
              child: label,
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetMenuButton extends StatefulWidget {
  const _SheetMenuButton({
    required this.tooltip,
    required this.onSelected,
    required this.items,
  });
  final String tooltip;
  final ValueChanged<String> onSelected;
  final List<(String, String)> items;
  @override
  State<_SheetMenuButton> createState() => _SheetMenuButtonState();
}

class _SheetMenuButtonState extends State<_SheetMenuButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: Tooltip(
        message: widget.tooltip,
        child: IconButton(
          icon: const Icon(FluentIcons.more, size: 18),
          onPressed: () {
            _controller.showFlyout<void>(
              builder: (flyoutContext) => appMenuFlyout(
                items: [
                  for (final item in widget.items)
                    MenuFlyoutItem(
                      text: Text(item.$2),
                      onPressed: () {
                        Flyout.of(flyoutContext).close();
                        widget.onSelected(item.$1);
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


ButtonStyle _buttonStyle({
  Color? backgroundColor, Color? foregroundColor, Size? minimumSize, EdgeInsetsGeometry? padding, OutlinedBorder? shape, BorderSide? side, VisualDensity? visualDensity,
}) {
  return ButtonStyle(
    foregroundColor: WidgetStatePropertyAll(foregroundColor),
    backgroundColor: WidgetStatePropertyAll(backgroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    shape: WidgetStatePropertyAll(side != null && shape != null ? shape.copyWith(side: side) : shape),
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}

class _Surface extends StatelessWidget {
  const _Surface({this.borderRadius, this.child, this.clipBehavior = Clip.none, this.color, this.elevation = 0, this.shape});
  final BorderRadiusGeometry? borderRadius;
  final Widget? child;
  final Clip clipBehavior;
  final Color? color;
  final double elevation;
  final ShapeBorder? shape;
  @override
  Widget build(BuildContext context) {
    final bg = color ?? Colors.transparent;
    BoxDecoration dec;
    if (shape is CircleBorder) {
      dec = BoxDecoration(color: bg, shape: BoxShape.circle);
    } else if (shape is RoundedRectangleBorder) {
      final rr = shape as RoundedRectangleBorder;
      dec = BoxDecoration(
        color: bg,
        borderRadius: rr.borderRadius,
        border: rr.side.width > 0 ? Border.fromBorderSide(rr.side) : null,
      );
    } else {
      dec = BoxDecoration(color: bg, borderRadius: borderRadius);
    }
    if (elevation > 0) {
      dec = dec.copyWith(
        boxShadow: [
          BoxShadow(
            color: (Colors.black).withValues(alpha: 0.18),
            blurRadius: elevation * 3,
            offset: Offset(0, elevation / 1.5),
          ),
        ],
      );
    }
    return Container(
      clipBehavior: clipBehavior,
      child: child,
      decoration: dec,
    );
  }
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({this.radius = 20, this.backgroundColor, this.child});
  final double radius;
  final Color? backgroundColor;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: backgroundColor ?? context.sekitar.muted.withValues(alpha: 0.15),
      ),
      child: child,
    );
  }
}
