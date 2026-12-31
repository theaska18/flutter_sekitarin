import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/direction_service.dart';
import '../../services/pip_service.dart';
import '../../services/proximity_service.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

class _RouteStep {
  _RouteStep({
    required this.instruction,
    required this.icon,
    required this.point,
    required this.distance,
    required this.type,
    this.street = '',
    this.modifier = '',
    this.exitNumber,
  });

  final String instruction;
  final IconData icon;
  final LatLng point;
  final double distance;
  final String type;
  final String street;

  /// Raw OSRM maneuver data so the label can be rebuilt in the current
  /// language on every rebuild (the cached `instruction` is only for TTS).
  final String modifier;
  final int? exitNumber;
}

/// In-app route to a business: current position, destination, OSRM route,
/// distance/eta and turn-by-turn guidance once navigation is started.
class DirectionsScreen extends StatefulWidget {
  const DirectionsScreen({
    super.key,
    required this.target,
    this.nextTarget,
    this.onPickupStarted,
    this.onDeliveryStarted,
  });

  final DirectionTarget target;

  /// When set, the route continues to this destination as soon as the first
  /// target is reached (order pickup → drop-off).
  final DirectionTarget? nextTarget;

  /// Called when navigation starts for the pickup leg.
  final Future<void> Function()? onPickupStarted;

  /// Called when the driver switches to the delivery leg.
  final Future<void> Function()? onDeliveryStarted;

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

/// Keeps the last computed route so reopening the page from the app header
/// shows it immediately instead of fetching OSRM again.
class _RouteCache {
  const _RouteCache({
    required this.targetLat,
    required this.targetLng,
    required this.origin,
    required this.points,
    required this.steps,
    required this.stepIndexes,
    required this.meters,
    required this.seconds,
  });

  final double targetLat;
  final double targetLng;
  final LatLng origin;
  final List<LatLng> points;
  final List<_RouteStep> steps;
  final List<int> stepIndexes;
  final double meters;
  final double seconds;
}

_RouteCache? _routeCache;
LatLng? _lastUserPosition;

class _DirectionsScreenState extends State<DirectionsScreen>
    with TickerProviderStateMixin {
  final MapController _map = MapController();
  final Distance _distance = const Distance();

  LatLng? _user;
  List<LatLng> _route = const [];
  List<_RouteStep> _steps = const [];
  List<int> _stepIndexes = const [];
  double _meters = 0;
  double _seconds = 0;
  bool _loading = true;
  bool _routing = false;
  String? _error;
  Timer? _poll;
  bool _fitted = false;

  /// Keeps the whole route between the top card and the bottom button.
  static const EdgeInsets _fitPadding =
      EdgeInsets.fromLTRB(28, 130, 28, 120);
  bool _mapReady = false;
  String? _currentStreet;
  LatLng? _streetAt;
  bool _navigating = false;
  int? _liveTrafficLevel;
  bool _liveTraffic = false;
  bool _follow = true;
  final FlutterTts _tts = FlutterTts();
  String _spokenKey = '';
  int _spokenBucket = 2;
  bool _pip = false;
  bool _voiceOn = true;
  bool _avoidTolls = false;
  bool _refreshing = false;
  bool _fallback = false;
  late final AnimationController _cameraAnim;
  late final AnimationController _motionAnim;
  final ValueNotifier<LatLng?> _markerPos = ValueNotifier<LatLng?>(null);
  StreamSubscription<LocationSample>? _navSub;
  LatLng? _displayUser;
  LatLng? _navTarget;
  double? _sensorHeading;
  double _speedMps = 0;
  DateTime _lastRouteAttempt = DateTime.fromMillisecondsSinceEpoch(0);
  double _smoothedRotation = 0;
  double _smoothedZoom = 18;
  bool _rotationReady = false;
  int? _accuracyM;
  List<Map<String, dynamic>> _routeChoices = const [];
  List<DirectionTarget> _stops = const [];
  int _choiceIndex = 0;
  DateTime _lastMotionAt = DateTime.now();
  LatLng? _animFromCenter;
  LatLng? _animToCenter;
  double _animFromZoom = 18;
  double _animToZoom = 18;
  double _animFromRotation = 0;
  double _animToRotation = 0;

  late DirectionTarget _currentTarget = widget.target;
  LatLng? _routeOrigin;
  bool _switchedToNext = false;
  bool _arrived = false;

  LatLng get _target => LatLng(_currentTarget.lat, _currentTarget.lng);

  @override
  void initState() {
    super.initState();
    _navigating = DirectionService.instance.navigating;
    _follow = _navigating;
    final cache = _routeCache;
    if (cache != null &&
        cache.targetLat == _currentTarget.lat &&
        cache.targetLng == _currentTarget.lng) {
      _route = cache.points;
      _steps = cache.steps;
      _stepIndexes = cache.stepIndexes;
      _meters = cache.meters;
      _seconds = cache.seconds;
      _routeOrigin = cache.origin;
      _loading = false;
    }
    if (_lastUserPosition != null) {
      _user = _lastUserPosition;
      _loading = false;
    }
    _cameraAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onCameraTick);
    _motionAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_onMotionTick);
    if (_lastUserPosition != null) {
      _displayUser = _lastUserPosition;
      _markerPos.value = _lastUserPosition;
    }
    DirectionService.instance.directionsOpen = true;
    // Keep the display awake while the route screen is open, even before the
    // user presses "Mulai".
    ProximityService.setScreenOn(true);
    PipService.ensureListening();
    PipService.inPip.addListener(_onPipChanged);
    _pip = PipService.inPip.value;
    _refreshPosition();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapReady = true;
      if (_navigating && _user != null) {
        _followUser();
      } else if (_route.length >= 2 && !_fitted) {
        _fitRoute();
      }
      _loadTraffic();
    });
    _startPolling();
    if (_navigating) {
      _startNavigationStream();
      _motionAnim.repeat();
    }
  }

  Future<void> _loadTraffic() async {
    try {
      final point = _user ?? _target;
      final data = await context.read<AuthStore>().api.get(
            'traffic',
            query: {
              'lat': '${point.latitude}',
              'lng': '${point.longitude}',
            },
          );
      if (!mounted || data is! Map) return;
      final level = (data['level'] as num?)?.toInt();
      if (level == null) return;
      setState(() {
        _liveTrafficLevel = level.clamp(0, 2);
        _liveTraffic = data['live'] == true;
      });
    } catch (_) {
      // Keep the local time-of-day estimate when the endpoint is unreachable.
    }
  }

  void _startPolling() {
    _poll?.cancel();
    if (_navigating) return; // the live position stream drives navigation
    _poll = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _refreshPosition(),
    );
  }

  void _startNavigationStream() {
    _navSub?.cancel();
    _navSub = LocationService.navigationStream().listen(
      _handleNavigationSample,
      onError: (_) {},
      onDone: () {
        if (mounted && _navigating) _startNavigationPolling();
      },
    );
  }

  void _startNavigationPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refreshPosition(),
    );
  }

  void _stopNavigationUpdates() {
    _navSub?.cancel();
    _navSub = null;
    _poll?.cancel();
    _poll = null;
    _motionAnim.stop();
  }

  void _handleNavigationSample(LocationSample sample) {
    if (!mounted) return;
    final accuracy = sample.accuracyM;
    // Poor fixes made the marker jump sideways. Keep the last good position.
    if (accuracy != null && accuracy > 50 && _navTarget != null) return;
    final position = sample.point;
    _lastUserPosition = position;
    _navTarget = position;
    _displayUser ??= position;
    _speedMps = sample.speedMps ?? _speedMps;
    _accuracyM = accuracy;
    if (sample.heading != null &&
        _speedMps >= 3 &&
        (accuracy == null || accuracy <= 35)) {
      _sensorHeading = sample.heading!.toDouble();
    }
    _markerPos.value = _displayUser;
    setState(() {
      _user = position;
      _loading = false;
    });
    if (_streetAt == null ||
        _distance.as(LengthUnit.Meter, _streetAt!, position) > 80) {
      _streetAt = position;
      _resolveStreet(position);
    }
    _maybeSpeak();
    final origin = _routeOrigin;
    // Reroute only when we are actually off the drawn route (perpendicular
    // distance), not merely because we moved away from where it started.
    final nearest =
        _route.isEmpty ? null : _route[_nearestIndex(_route, position)];
    final offRoute = nearest != null &&
        _distance.as(LengthUnit.Meter, nearest, position) > 30;
    final routeStale = origin != null && (_route.isEmpty || offRoute);
    final canRetry = DateTime.now().difference(_lastRouteAttempt) >
        const Duration(seconds: 8);
    final fallbackRetry = _fallback &&
        DateTime.now().difference(_lastRouteAttempt) >
            const Duration(seconds: 10);
    if ((_route.isEmpty || routeStale || fallbackRetry) && canRetry) {
      _lastRouteAttempt = DateTime.now();
      _fetchRoute(position);
    }
    if (!_motionAnim.isAnimating) _motionAnim.repeat();

    // Arrived: within 20 m of the destination the guidance ends.
    final remaining = _distance.as(
      LengthUnit.Meter,
      position,
      LatLng(_currentTarget.lat, _currentTarget.lng),
    );
    if (_navigating && !_arrived && remaining <= 20) {
      unawaited(_finishNavigation());
    }
  }

  Future<void> _finishNavigation() async {
    if (_arrived) return;
    _arrived = true;
    DirectionService.instance.stop();
    _stopNavigationUpdates();
    try {
      await _tts.stop();
      await _tts.speak(UiText.t(context, 'Anda telah tiba di tujuan'));
    } catch (_) {}
    await PipService.setAutoEnter(false);
    if (!mounted) return;
    if (widget.nextTarget != null && !_switchedToNext) {
      _arrived = false;
      await _switchToNext();
      _startNavigationStream();
      _rotationReady = false;
      _lastMotionAt = DateTime.now();
      if (!_motionAnim.isAnimating) _motionAnim.repeat();
      return;
    }
    if (mounted) {
      showAppToast(context, UiText.t(context, 'Anda telah tiba di tujuan'));
      Navigator.of(context).pop(true);
    }
  }

  LatLng _lerpLatLng(LatLng from, LatLng to, double t) {
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  void _onMotionTick() {
    if (!_navigating || !_follow || !_mapReady) return;
    final target = _navTarget;
    if (target == null) return;
    final now = DateTime.now();
    var dt = now.difference(_lastMotionAt).inMilliseconds / 1000.0;
    _lastMotionAt = now;
    if (dt <= 0 || dt > 0.5) dt = 1 / 60;

    var display = _displayUser ?? target;
    final gap = _distance.as(LengthUnit.Meter, display, target);
    if (gap > 20) {
      display = target;
    } else {
      // Short lag keeps the marker close to the true position while still
      // hiding GPS jumps.
      final f = (1 - math.exp(-dt / 0.2)).clamp(0.0, 1.0);
      display = _lerpLatLng(display, target, f);
    }
    _displayUser = display;
    _markerPos.value = display;

    final ahead = _lookAhead(display);
    final routeBearing =
        ahead != null ? _bearing(display, ahead) : null;
    final onRoute =
        _route.isNotEmpty && _distance.as(LengthUnit.Meter, display,
                _route[_nearestIndex(_route, display)]) <
            35;
    // The route bearing is stable along a segment; the GPS course is noisy
    // and made the map spin. Use it only when we are off-route and moving.
    // _bearing() already returns degrees; mixing radians here made the map
    // spin non-stop.
    double bearingDeg;
    if (onRoute && routeBearing != null) {
      bearingDeg = routeBearing;
    } else if (_speedMps >= 3 && _sensorHeading != null) {
      bearingDeg = _sensorHeading!;
    } else if (routeBearing != null) {
      bearingDeg = routeBearing;
    } else {
      bearingDeg = -_smoothedRotation;
    }
    final targetRotation = _normalizeRotation(-bearingDeg);
    if (!_rotationReady) {
      _smoothedRotation = targetRotation;
      _rotationReady = true;
    } else {
      final rawDelta = _shortestRotation(_smoothedRotation, targetRotation) -
          _smoothedRotation;
      // Ignore tiny corrections: this is what removed the constant wobble.
      if (rawDelta.abs() > 1.2) {
        final f = (1 - math.exp(-dt / 0.7)).clamp(0.0, 1.0);
        _smoothedRotation += rawDelta * f;
      }
    }
    final targetZoom = 18.0 - math.min(1.0, _speedMps / 22) * 1.4;
    _smoothedZoom += (targetZoom - _smoothedZoom) *
        (1 - math.exp(-dt / 0.8)).clamp(0.0, 1.0);
    final center = _userBelowCenterFor(display, ahead, _smoothedRotation);
    try {
      _map.moveAndRotate(center, _smoothedZoom, _smoothedRotation);
    } catch (_) {}
  }

  void _onCameraTick() {
    final from = _animFromCenter;
    final to = _animToCenter;
    if (from == null || to == null) return;
    final t = Curves.easeInOut.transform(_cameraAnim.value);
    final center = LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
    final zoom = _animFromZoom + (_animToZoom - _animFromZoom) * t;
    final rotation =
        _animFromRotation + (_animToRotation - _animFromRotation) * t;
    try {
      _map.moveAndRotate(center, zoom, rotation);
    } catch (_) {}
  }

  double _shortestRotation(double from, double to) {
    var delta = (to - from) % 360;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    return from + delta;
  }

  void _animateCamera(LatLng target, double zoom, double rotation) {
    if (!_mapReady) {
      try {
        _map.move(target, zoom);
        _map.rotate(rotation);
      } catch (_) {}
      return;
    }
    LatLng current;
    double currentZoom;
    double currentRotation;
    try {
      current = _map.camera.center;
      currentZoom = _map.camera.zoom;
      currentRotation = _map.camera.rotation;
    } catch (_) {
      return;
    }
    if (_distance.as(LengthUnit.Meter, current, target) < 1 &&
        (currentZoom - zoom).abs() < 0.05) {
      return;
    }
    _animFromCenter = current;
    _animToCenter = target;
    _animFromZoom = currentZoom;
    _animToZoom = zoom;
    _animFromRotation = currentRotation;
    _animToRotation = _shortestRotation(currentRotation, rotation);
    _cameraAnim.forward(from: 0);
  }

  String? _ttsLocaleCode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Follow the app language so directions are spoken in the language the
    // instructions are written in; unsupported voices fall back to English.
    final code = Localizations.localeOf(context).toLanguageTag();
    if (_ttsLocaleCode != code) {
      _ttsLocaleCode = code;
      _configureTts(code);
    }
  }

  Future<void> _configureTts(String tag) async {
    try {
      var language = tag;
      try {
        final available = await _tts.isLanguageAvailable(tag);
        if (available != true) language = 'en-US';
      } catch (_) {
        language = 'en-US';
      }
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
    } catch (_) {}
  }

  /// Speaks the next maneuver when it changes and again near 200 m / 80 m /
  /// 30 m, like a navigation voice prompt.
  void _maybeSpeak() {
    if (!_voiceOn || !_navigating || _steps.isEmpty) return;
    final step = _nextStep;
    if (step == null) return;
    // The first "depart" step is only a start marker; after moving it must
    // never be announced again (reroutes recreate it from the current spot).
    if (step.type == 'depart') return;
    final remaining = _stepDistance(step);
    final isArrive = step.type == 'arrive';
    final closeAt = isArrive ? 40.0 : 60.0;
    final bucket = remaining <= closeAt ? 1 : 2;
    final key = '${step.type}|${step.instruction}|'
        '${step.point.latitude.toStringAsFixed(3)},'
        '${step.point.longitude.toStringAsFixed(3)}';
    final newStep = key != _spokenKey;
    // Only two moments per maneuver: when it becomes the next instruction and
    // when it is close. No periodic chatter.
    if (!newStep && bucket >= _spokenBucket) return;
    _spokenKey = key;
    _spokenBucket = bucket;
    final String text;
    if (isArrive) {
      text = step.instruction;
    } else if (bucket == 2) {
      text = 'Dalam ${_shortDistance(remaining)}, ${step.instruction}';
    } else {
      text = step.instruction;
    }
    _tts.stop();
    _tts.speak(text);
  }

  void _onPipChanged() {
    if (!mounted) return;
    final pip = PipService.inPip.value;
    setState(() {
      _pip = pip;
      if (pip && _navigating) _follow = true;
    });
    if (pip && _navigating) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _followUser());
    }
  }

  @override
  void dispose() {
    DirectionService.instance.directionsOpen = false;
    ProximityService.setScreenOn(false);
    PipService.inPip.removeListener(_onPipChanged);
    _tts.stop();
    _navSub?.cancel();
    _poll?.cancel();
    _motionAnim.dispose();
    _markerPos.dispose();
    _cameraAnim.dispose();
    if (!DirectionService.instance.navigating) {
      PipService.setAutoEnter(false);
    }
    super.dispose();
  }

  Future<void> _refreshPosition() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
    LatLng? position;
    if (_navigating) {
      final sample = await LocationService.navigation();
      position = sample?.point;
      if (sample != null) {
        _speedMps = sample.speedMps ?? _speedMps;
        _sensorHeading = sample.heading?.toDouble() ?? _sensorHeading;
      }
    } else {
      position = await LocationService.current();
    }
    if (!mounted) return;
    if (position == null) {
      setState(() {
        _loading = false;
        _error ??= UiText.t(
          context,
          'Lokasi Anda belum tersedia. Aktifkan GPS dan bagikan lokasi.',
        );
      });
      return;
    }
    _lastUserPosition = position;
    if (_navigating) {
      _navTarget = position;
      final remaining = _distance.as(
        LengthUnit.Meter,
        position,
        LatLng(_currentTarget.lat, _currentTarget.lng),
      );
      if (!_arrived && remaining <= 20) {
        unawaited(_finishNavigation());
      }
    } else {
      _displayUser = position;
    }
    _displayUser ??= position;
    _markerPos.value = _displayUser;
    setState(() {
      _user = position;
      _loading = false;
    });
    if (_streetAt == null ||
        _distance.as(LengthUnit.Meter, _streetAt!, position) > 80) {
      _streetAt = position;
      _resolveStreet(position);
    }
    if (_navigating) {
      _maybeSpeak();
    }
    final origin = _routeOrigin;
    final nearest =
        _route.isEmpty ? null : _route[_nearestIndex(_route, position)];
    final offRoute = nearest != null &&
        _distance.as(LengthUnit.Meter, nearest, position) > 30;
    final routeStale = origin != null && (_route.isEmpty || offRoute);
    final canRetry = DateTime.now().difference(_lastRouteAttempt) >
        const Duration(seconds: 8);
    final fallbackRetry = _fallback &&
        DateTime.now().difference(_lastRouteAttempt) >
            const Duration(seconds: 10);
    if (_route.isEmpty ||
        (_navigating && routeStale && canRetry) ||
        (fallbackRetry && canRetry)) {
      _lastRouteAttempt = DateTime.now();
      await _fetchRoute(position);
    }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _resolveStreet(LatLng point) async {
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
      setState(() => _currentStreet = label);
    } catch (_) {}
  }

  String _displayInstruction(_RouteStep step) {
    if (step.type == 'depart' && step.street.isEmpty) {
      final street = _currentStreet;
      if (street == null || street.isEmpty) {
        return UiText.t(context, 'Mulai dari lokasi Anda');
      }
      return UiText.t(context, 'Mulai dari {0}', [street]);
    }
    return _capitalize(
      _stepText(step.type, step.modifier, step.street, step.exitNumber),
    );
  }

  Future<void> _switchToNext() async {
    final next = widget.nextTarget;
    final user = _user;
    if (next == null || _switchedToNext) return;
    _switchedToNext = true;
    setState(() {
      _currentTarget = next;
      _loadTraffic();
      _route = const [];
      _steps = const [];
      _stepIndexes = const [];
      _fitted = false;
    });
    _routeCache = null;
    DirectionService.instance.start(_currentTarget);
    unawaited(widget.onDeliveryStarted?.call() ?? Future<void>.value());
    if (user != null) {
      await _fetchRoute(user);
      if (mounted) _fitRoute();
    }
  }

  /// OSRM's public server has no live traffic, so prefer routes that use
  /// numbered/main roads (ref or common main-road names) and only fall back to
  /// smaller streets when the main-road option is clearly slower.
  static const List<String> _majorRoadHints = [
    'raya',
    'tol',
    'bypass',
    'by pass',
    'nasional',
    'arteri',
    'protokol',
  ];

  Map _preferredRoute(List routes) {
    final maps = routes.whereType<Map>().toList();
    if (maps.isEmpty) return routes.first;

    double durationOf(Map route) =>
        (route['duration'] as num?)?.toDouble() ?? 0;
    double distanceOf(Map route) =>
        (route['distance'] as num?)?.toDouble() ?? 0;

    // Share of the distance that runs on numbered roads, common main-road
    // names, or segments fast enough to be an arterial (>= 35 km/h).
    double majorRatio(Map route) {
      final total = distanceOf(route);
      if (total <= 0) return 0;
      var major = 0.0;
      final legs = route['legs'];
      if (legs is List) {
        for (final leg in legs) {
          if (leg is! Map) continue;
          final steps = leg['steps'];
          if (steps is! List) continue;
          for (final step in steps) {
            if (step is! Map) continue;
            final distance = (step['distance'] as num?)?.toDouble() ?? 0;
            final duration = (step['duration'] as num?)?.toDouble() ?? 0;
            final ref = '${step['ref'] ?? ''}'.trim();
            final name = '${step['name'] ?? ''}'.toLowerCase();
            final speedKmh =
                duration > 0 ? distance / duration * 3.6 : 0.0;
            final isMajor = ref.isNotEmpty ||
                _majorRoadHints.any((hint) => name.contains(hint)) ||
                speedKmh >= 35;
            if (isMajor) major += distance;
          }
        }
      }
      return (major / total).clamp(0.0, 1.0);
    }

    final fastest = maps
        .map(durationOf)
        .reduce((a, b) => a < b ? a : b);
    final fastestRoute =
        maps.firstWhere((route) => durationOf(route) == fastest);
    final fastestDistance = distanceOf(fastestRoute);
    // Only compare sensible routes: at most 10% slower and 30% longer than
    // the fastest one. Anything else is a detour, not a preference.
    final candidates = maps
        .where((route) =>
            durationOf(route) <= fastest * 1.10 &&
            (fastestDistance <= 0 ||
                distanceOf(route) <= fastestDistance * 1.30))
        .toList();
    if (candidates.isEmpty) return fastestRoute;
    candidates.sort((a, b) {
      final byMajor = majorRatio(b).compareTo(majorRatio(a));
      if (byMajor != 0) return byMajor;
      final byDuration = durationOf(a).compareTo(durationOf(b));
      if (byDuration != 0) return byDuration;
      return distanceOf(a).compareTo(distanceOf(b));
    });
    return candidates.first;
  }

  void _applyRouteMap(Map first, LatLng from) {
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
    final steps = _parseSteps(first);
    _routeOrigin = from;
    setState(() {
      _route = points;
      _steps = steps;
      _stepIndexes = [
        for (final step in steps) _nearestIndex(points, step.point),
      ];
      _meters = (first['distance'] as num?)?.toDouble() ?? 0;
      _seconds = realisticRouteSeconds(
        _meters,
        (first['duration'] as num?)?.toDouble() ?? 0,
      );
      _error = null;
    });
    _rememberRoute();
    _fitted = false;
    if (!_navigating) _fitRoute();
  }

  /// Switches to another OSRM alternative (kept for the route picker).
  void _selectChoice(int index) {
    if (index < 0 || index >= _routeChoices.length) return;
    final from = _routeOrigin ?? _user ?? _route.first;
    try {
      _applyRouteMap(_routeChoices[index], from);
      setState(() => _choiceIndex = index);
    } catch (_) {}
  }

  String _choiceLabel(Map<String, dynamic> route) {
    final legs = route['legs'];
    if (legs is List) {
      for (final leg in legs) {
        if (leg is! Map) continue;
        final steps = leg['steps'];
        if (steps is! List) continue;
        for (final step in steps) {
          if (step is! Map) continue;
          final name = '${step['name'] ?? ''}'.trim();
          final ref = '${step['ref'] ?? ''}'.trim();
          if (name.isNotEmpty || ref.isNotEmpty) {
            return name.isNotEmpty && ref.isNotEmpty
                ? '$name ($ref)'
                : (name.isNotEmpty ? name : ref);
          }
        }
      }
    }
    return UiText.t(context, 'Rute alternatif');
  }

  Future<void> _showRouteChoices() async {
    if (_routeChoices.length < 2) return;
    final selected = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (var i = 0; i < _routeChoices.length; i++)
              ListTile(leading: Icon(
                  i == _choiceIndex
                      ? FluentIcons.radio_btn_on
                      : FluentIcons.radio_btn_off,
                  color: i == _choiceIndex
                      ? _schemeOf(sheetContext).primary
                      : null,
                ), title: Text(
                  _choiceLabel(_routeChoices[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ), subtitle: Text(
                  '${_shortDistance((_routeChoices[i]['distance'] as num?)?.toDouble() ?? 0)}'
                  ' · ${_shortDuration(realisticRouteSeconds((_routeChoices[i]['distance'] as num?)?.toDouble() ?? 0, (_routeChoices[i]['duration'] as num?)?.toDouble() ?? 0))}',
                ), onPressed: () => Navigator.of(sheetContext).pop(i)),
          ],
        ),
      ));
    if (selected is int && mounted) _selectChoice(selected);
  }

  static const List<String> _routingProviders = [
    'https://router.project-osrm.org/route/v1/driving',
    'https://routing.openstreetmap.de/routed-car/route/v1/driving',
  ];

  Future<Map<String, dynamic>?> _tryProvider(
    String provider,
    LatLng from,
  ) async {
    final coords = [
      '${from.longitude},${from.latitude}',
      for (final stop in _stops) '${stop.lng},${stop.lat}',
      '${_target.longitude},${_target.latitude}',
    ].join(';');
    try {
      final uri = Uri.parse(
        '$provider/$coords'
        '?overview=full&geometries=geojson&steps=true&alternatives=3',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is! Map) return null;
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return null;
      return Map<String, dynamic>.from(_preferredRoute(routes));
    } catch (_) {
      return null;
    }
  }

  static List<LatLng> _decodePolyline6(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;
    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int byte;
      do {
        if (index >= encoded.length) break;
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      shift = 0;
      result = 0;
      do {
        if (index >= encoded.length) break;
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      points.add(LatLng(lat / 1e6, lng / 1e6));
    }
    return points;
  }

  /// Converts a Valhalla maneuver type to the OSRM `type`/`modifier` pair used
  /// by the in-app instruction templates.
  static (String, String) _valhallaManeuver(int type) {
    switch (type) {
      case 1:
      case 2:
      case 3:
        return ('depart', '');
      case 4:
      case 5:
      case 6:
        return ('arrive', '');
      case 7:
        return ('new name', '');
      case 8:
      case 15:
      case 23:
        return ('continue', 'straight');
      case 9:
        return ('turn', 'slight right');
      case 10:
        return ('turn', 'slight left');
      case 11:
        return ('turn', 'sharp right');
      case 12:
        return ('turn', 'sharp left');
      case 13:
        return ('turn', 'right');
      case 14:
        return ('turn', 'left');
      case 16:
      case 17:
        return ('roundabout', '');
      case 18:
        return ('on ramp', 'straight');
      case 19:
        return ('on ramp', 'right');
      case 20:
        return ('on ramp', 'left');
      case 21:
        return ('off ramp', 'right');
      case 22:
        return ('off ramp', 'left');
      case 24:
        return ('continue', 'slight right');
      case 25:
        return ('continue', 'slight left');
      case 26:
        return ('merge', '');
      default:
        return ('turn', '');
    }
  }

  /// Toll-free route from the public Valhalla demo (OSRM's public demo does
  /// not support excluding tolls). Returns an OSRM-shaped route map.
  Future<Map<String, dynamic>?> _tryValhallaTollFree(LatLng from) async {
    try {
      final locations = <Map<String, double>>[
        {'lat': from.latitude, 'lon': from.longitude},
        for (final stop in _stops) {'lat': stop.lat, 'lon': stop.lng},
        {'lat': _target.latitude, 'lon': _target.longitude},
      ];
      final body = jsonEncode({
        'locations': locations,
        'costing': 'auto',
        'costing_options': {
          'auto': {'use_tolls': 0},
        },
        'directions_options': {'units': 'kilometers'},
      });
      final uri = Uri.https(
        'valhalla1.openstreetmap.de',
        '/route',
        {'json': body},
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final trip = decoded is Map ? decoded['trip'] : null;
      if (trip is! Map) return null;
      final summary = trip['summary'];
      final legs = trip['legs'];
      if (summary is! Map || legs is! List || legs.isEmpty) return null;
      final allPoints = <LatLng>[];
      final osrmLegs = <Map<String, dynamic>>[];
      for (final leg in legs) {
        if (leg is! Map) continue;
        final shape = leg['shape'];
        if (shape is! String) continue;
        final points = _decodePolyline6(shape);
        final offset = allPoints.length;
        allPoints.addAll(points);
        final rsteps = <Map<String, dynamic>>[];
        final maneuvers = leg['maneuvers'];
        if (maneuvers is List) {
          for (final item in maneuvers) {
            if (item is! Map) continue;
            final rawType = item['type'];
            final type = rawType is num ? rawType.toInt() : 15;
            final mapped = _valhallaManeuver(type);
            final begin = item['begin_shape_index'];
            final idx = ((begin is num ? begin.toInt() : 0)).clamp(
              0,
              points.isEmpty ? 0 : points.length - 1,
            );
            final point = points.isNotEmpty
                ? points[idx]
                : LatLng(_target.latitude, _target.longitude);
            final length = item['length'];
            rsteps.add({
              'name': '',
              'ref': '',
              'distance': (length is num ? length : 0) * 1000,
              'maneuver': {
                'type': mapped.$1,
                'modifier': mapped.$2,
                'location': [point.longitude, point.latitude],
              },
            });
          }
        }
        osrmLegs.add({'steps': rsteps, 'distance': 0, 'duration': 0});
        // Keep the offset used (silence unused warning).
        if (offset < 0) return null;
      }
      if (allPoints.isEmpty) return null;
      final lengthKm = summary['length'];
      final timeS = summary['time'];
      return {
        'distance': (lengthKm is num ? lengthKm : 0) * 1000,
        'duration': timeS is num ? timeS : 0,
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            for (final point in allPoints) [point.longitude, point.latitude],
          ],
        },
        'legs': osrmLegs,
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _requestRoute(LatLng from) async {
    if (_avoidTolls) {
      final tollFree = await _tryValhallaTollFree(from);
      if (tollFree != null) return tollFree;
    }
    // Query both public OSRM endpoints in parallel: whichever responds first
    // with a valid route wins, so a blocked/slow host does not force the
    // straight-line fallback.
    final results = await Future.wait(
      _routingProviders.map((provider) => _tryProvider(provider, from)),
    );
    for (final result in results) {
      if (result != null) return result;
    }
    throw Exception('route');
  }

  Future<void> _fetchRoute(LatLng from) async {
    if (_routing) return;
    _routing = true;
    try {
      final first = await _requestRoute(from);
      if (!mounted) return;
      setState(() => _fallback = false);
      _applyRouteMap(first, from);
    } catch (error) {
      if (!mounted) return;
      _routeOrigin = from;
      setState(() {
        _route = [from, for (final stop in _stops) LatLng(stop.lat, stop.lng), _target];
        _steps = const [];
        _stepIndexes = const [];
        _meters = _distance.as(LengthUnit.Meter, from, _target);
        _seconds = 0;
        _error = null;
        _fallback = true;
        _routeChoices = const [];
        _choiceIndex = 0;
      });
      // A straight line is only a temporary estimate: never cache it, so the
      // next open retries the real routing service.
      _routeCache = null;
      if (!_navigating) _fitRoute();
    } finally {
      _routing = false;
    }
  }

  void _rememberRoute() {
    if (_steps.isEmpty || _seconds <= 0) return;
    if (_stops.isNotEmpty || _avoidTolls) {
      _routeCache = null;
    } else {
    _routeCache = _RouteCache(
      targetLat: _currentTarget.lat,
      targetLng: _currentTarget.lng,
      origin: _routeOrigin ?? _route.first,
      points: _route,
      steps: _steps,
      stepIndexes: _stepIndexes,
      meters: _meters,
      seconds: _seconds,
    );
    }
  }

  /// Re-fetches the current route after adding or removing a stop.
  Future<void> _refetchRoute() async {
    if (_route.isEmpty) return;
    final from = _user ?? _routeOrigin ?? _route.first;
    if (mounted) {
      setState(() {
        _fitted = false;
        _routeChoices = const [];
      });
    }
    await _fetchRoute(from);
  }

  List<_RouteStep> _parseSteps(Map route) {
    final legs = route['legs'];
    if (legs is! List || legs.isEmpty) return const [];
    final steps = <_RouteStep>[];
    for (var legIndex = 0; legIndex < legs.length; legIndex++) {
      final leg = legs[legIndex];
      final rawSteps = leg is Map ? leg['steps'] : null;
      if (rawSteps is! List) continue;
      for (final item in rawSteps) {
      if (item is! Map) continue;
      final maneuver = item['maneuver'];
      final location = maneuver is Map ? maneuver['location'] : null;
      if (location is! List || location.length < 2) continue;
      final type = maneuver is Map ? '${maneuver['type'] ?? ''}' : '';
      final modifier = maneuver is Map ? '${maneuver['modifier'] ?? ''}' : '';
      var name = '${item['name'] ?? ''}'.trim();
      if (name.isEmpty) name = '${item['ref'] ?? ''}'.trim();
      if (name.isEmpty && maneuver is Map) {
        final destinations = maneuver['destinations'];
        if (destinations is String) name = destinations.trim();
      }
      final exit = maneuver is Map ? maneuver['exit'] : null;
      // A stop is not a destination: hide the artificial arrival/depart pair.
      if (legIndex < legs.length - 1 && type == 'arrive') continue;
      if (legIndex > 0 && type == 'depart') continue;
      steps.add(
        _RouteStep(
          street: name,
          instruction: _stepText(type, modifier, name, exit),
          icon: _stepIcon(type, modifier),
          point: LatLng(
            (location[1] as num).toDouble(),
            (location[0] as num).toDouble(),
          ),
          distance: (item['distance'] as num?)?.toDouble() ?? 0,
          type: type,
          modifier: modifier,
          exitNumber: exit is num ? exit.toInt() : null,
        ),
      );
      }
    }
    return steps;
  }

  String _stepText(String type, String modifier, String name, dynamic exit) {
    final hasStreet = name.isNotEmpty;
    switch (type) {
      case 'depart':
        if (!hasStreet) {
          return UiText.t(context, 'Mulai dari lokasi Anda');
        }
        return UiText.t(context, 'Mulai dari {0}', [name]);
      case 'arrive':
        return UiText.t(context, 'Anda tiba di tujuan');
      case 'roundabout':
      case 'rotary':
        final number = exit is num ? exit.toInt() : null;
        if (number != null) {
          return hasStreet
              ? UiText.t(
                  context,
                  'Masuk bundaran, ambil jalan keluar {0} ke {1}',
                  ['$number', name],
                )
              : UiText.t(
                  context,
                  'Masuk bundaran, ambil jalan keluar {0}',
                  ['$number'],
                );
        }
        return hasStreet
            ? UiText.t(context, 'Masuk bundaran ke {0}', [name])
            : UiText.t(context, 'Masuk bundaran');
      case 'merge':
        return hasStreet
            ? UiText.t(context, 'Gabung ke {0}', [name])
            : UiText.t(context, 'Gabung ke jalan utama');
      case 'fork':
        return hasStreet
            ? UiText.t(
                context,
                'Ambil cabang {0} ke {1}',
                [_modifierText(modifier), name],
              )
            : UiText.t(
                context,
                'Ambil cabang {0}',
                [_modifierText(modifier)],
              );
      case 'on ramp':
        return hasStreet
            ? UiText.t(
                context,
                'Masuk jalan {0} ke {1}',
                [_modifierText(modifier), name],
              )
            : UiText.t(
                context,
                'Ambil jalur masuk {0}',
                [_modifierText(modifier)],
              );
      case 'off ramp':
        return hasStreet
            ? UiText.t(
                context,
                'Keluar {0} ke {1}',
                [_modifierText(modifier), name],
              )
            : UiText.t(
                context,
                'Ambil jalur keluar {0}',
                [_modifierText(modifier)],
              );
      case 'end of road':
        return hasStreet
            ? UiText.t(
                context,
                'Di ujung jalan, {0} ke {1}',
                [_modifierText(modifier), name],
              )
            : UiText.t(
                context,
                'Di ujung jalan, {0}',
                [_modifierText(modifier)],
              );
      case 'continue':
      case 'new name':
        return hasStreet
            ? UiText.t(context, 'Lanjutkan ke {0}', [name])
            : UiText.t(context, 'Lanjutkan lurus');
      default:
        if (modifier.isEmpty || modifier == 'straight') {
          return hasStreet
              ? UiText.t(context, 'Lurus terus ke {0}', [name])
              : UiText.t(context, 'Lurus terus');
        }
        return hasStreet
            ? UiText.t(
                context,
                '{0} ke {1}',
                [_modifierText(modifier), name],
              )
            : _capitalize(_modifierText(modifier));
    }
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  String _modifierText(String modifier) {
    switch (modifier) {
      case 'left':
        return UiText.t(context, 'belok kiri');
      case 'right':
        return UiText.t(context, 'belok kanan');
      case 'slight left':
        return UiText.t(context, 'agak ke kiri');
      case 'slight right':
        return UiText.t(context, 'agak ke kanan');
      case 'sharp left':
        return UiText.t(context, 'tajam ke kiri');
      case 'sharp right':
        return UiText.t(context, 'tajam ke kanan');
      case 'uturn':
        return UiText.t(context, 'putar balik');
      case 'straight':
        return UiText.t(context, 'lurus');
      default:
        return UiText.t(context, 'lurus');
    }
  }

  IconData _stepIcon(String type, String modifier) {
    if (type == 'arrive') return FluentIcons.flag;
    // The depart modifier is only the road bearing, never a turn: showing a
    // turn arrow at the start was misleading.
    if (type == 'depart') return FluentIcons.navigation_flipper;
    if (type == 'continue' || type == 'new name') return FluentIcons.up;
    if (type == 'roundabout' || type == 'rotary') {
      return FluentIcons.rotate90_counter_clockwise;
    }
    if (modifier.contains('left')) return FluentIcons.chevron_left;
    if (modifier.contains('right')) return FluentIcons.chevron_right;
    if (modifier.contains('uturn')) return FluentIcons.undo;
    return FluentIcons.up;
  }

  int _nearestIndex(List<LatLng> points, LatLng point) {
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = _distance.as(LengthUnit.Meter, points[i], point);
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    return best;
  }

  int get _routeIndex {
    final user = _user;
    if (user == null || _route.isEmpty) return 0;
    return _nearestIndex(_route, user);
  }

  /// Turn angle at a route vertex, in degrees. Positive = clockwise = right.
  double _turnAngleAt(int index) {
    if (index <= 0 || index >= _route.length - 1) return 0;
    var before = index - 1;
    while (before > 0 &&
        _distance.as(LengthUnit.Meter, _route[before], _route[index]) < 20) {
      before--;
    }
    var after = index + 1;
    while (after < _route.length - 1 &&
        _distance.as(LengthUnit.Meter, _route[after], _route[index]) < 20) {
      after++;
    }
    final incoming = _bearing(_route[before], _route[index]);
    final outgoing = _bearing(_route[index], _route[after]);
    var delta = outgoing - incoming;
    while (delta > 180) {
      delta -= 360;
    }
    while (delta < -180) {
      delta += 360;
    }
    return delta;
  }

  /// When OSRM supplies no steps (estimated route), derive the next turn from
  /// the drawn polyline so the card still says left/right and speaks it.
  _RouteStep? get _geometryStep {
    if (_route.length < 4) return null;
    final user = _user;
    if (user == null) return null;
    final start = _routeIndex;
    final limit = math.min(_route.length - 2, start + 600);
    for (var i = start + 2; i < limit; i++) {
      final angle = _turnAngleAt(i);
      if (angle.abs() < 35) continue;
      final meters = _distance.as(LengthUnit.Meter, user, _route[i]);
      if (meters < 8) continue;
      final modifier = angle > 0 ? 'right' : 'left';
      return _RouteStep(
        street: '',
        instruction: _modifierText(modifier),
        icon: _stepIcon('turn', modifier),
        point: _route[i],
        distance: meters,
        type: 'turn',
        modifier: modifier,
      );
    }
    return null;
  }

  _RouteStep? get _nextStep {
    if (_steps.isEmpty) return _geometryStep;
    if (_steps.isEmpty) return null;
    final index = _routeIndex;
    for (var i = 0; i < _steps.length; i++) {
      if (i < _stepIndexes.length && _stepIndexes[i] >= index - 1) {
        return _steps[i];
      }
    }
    return _steps.last;
  }

  /// Distance still to drive from the current position to the destination.
  double get _remainingMeters {
    if (_route.length < 2) return _meters;
    if (!_navigating) return _meters;
    var sum = 0.0;
    for (var i = _routeIndex; i < _route.length - 1; i++) {
      sum += _distance.as(LengthUnit.Meter, _route[i], _route[i + 1]);
    }
    return sum;
  }

  int get _remainingSeconds {
    if (_meters <= 0) return _seconds.round();
    return (_seconds * (_remainingMeters / _meters)).round();
  }

  /// The maneuver after the one currently shown.
  _RouteStep? get _stepAfterNext {
    final current = _nextStep;
    if (current == null || _steps.length < 2) return null;
    final index = _steps.indexOf(current);
    if (index < 0 || index + 1 >= _steps.length) return null;
    return _steps[index + 1];
  }

  double _stepDistance(_RouteStep step) {
    final user = _user;
    if (user == null) return step.distance;
    return _distance.as(LengthUnit.Meter, user, step.point);
  }

  /// Places to stop on the way: quick categories searched along the route.
  static const List<(String, IconData, List<String>)> _poiCategories = [
    ('SPBU', FluentIcons.location, ['SPBU', 'Pertamina']),
    ('ATM', FluentIcons.money, ['ATM']),
    ('Tempat ibadah', FluentIcons.home, ['masjid', 'mushola', 'gereja']),
    ('Restoran', FluentIcons.eat_drink, ['rumah makan', 'restoran', 'warung']),
    ('Minimarket', FluentIcons.shop, ['minimarket', 'alfamart', 'indomaret']),
    ('Apotek', FluentIcons.pill, ['apotek', 'farmasi']),
  ];

  final Map<String, List<_StopByPlace>> _stopByCache = {};

  double _distanceToRoute(LatLng point) {
    var best = double.infinity;
    for (var i = 0; i < _route.length; i += 2) {
      final meters = _distance.as(LengthUnit.Meter, point, _route[i]);
      if (meters < best) best = meters;
    }
    return best;
  }

  /// Searches points of interest with Photon (OSM, no API key). The route is
  /// split into a few windows and each category tries several local keywords
  /// (stations are named "SPBU" or "Pertamina", minimarkets by brand, …) so
  /// the list is not limited to a handful of matches.
  Future<List<_StopByPlace>> _fetchStopByPlaces(List<String> keywords) async {
    final cacheKey = keywords.join('|');
    final cached = _stopByCache[cacheKey];
    if (cached != null) return cached;
    if (_route.length < 2) return const [];

    final bounds = LatLngBounds.fromPoints(_route);
    final spanLat = bounds.north - bounds.south;
    final spanLng = bounds.east - bounds.west;
    final km = _distance
        .as(LengthUnit.Meter, LatLng(bounds.north, bounds.west),
            LatLng(bounds.south, bounds.east)) /
        1000;
    final windowCount = (km / 45).ceil().clamp(1, 3);
    final windows = <String>[];
    for (var w = 0; w < windowCount; w++) {
      if (windowCount == 1) {
        final halfLat = (spanLat / 2).clamp(0.06, 5.0);
        final halfLng = (spanLng / 2).clamp(0.06, 5.0);
        final centerLat = (bounds.north + bounds.south) / 2;
        final centerLng = (bounds.east + bounds.west) / 2;
        windows.add('${centerLng - halfLng},${centerLat - halfLat},'
            '${centerLng + halfLng},${centerLat + halfLat}');
      } else {
        final f0 = w / windowCount;
        final f1 = (w + 1) / windowCount;
        final north = bounds.north - spanLat * f0;
        final south = bounds.north - spanLat * f1;
        final padLng = (spanLng * 0.12).clamp(0.06, 0.8);
        final west = (bounds.west - padLng).clamp(-179.0, 179.0);
        final east = (bounds.east + padLng).clamp(-179.0, 179.0);
        windows.add('$west,${south - 0.03},$east,${north + 0.03}');
      }
    }

    final places = <_StopByPlace>[];
    final seen = <String>{};
    for (final bbox in windows) {
      for (final keyword in keywords) {
        final uri = Uri.https('photon.komoot.io', '/api', {
          'q': keyword,
          'bbox': bbox,
          'limit': '50',
          'lang': 'en',
        });
        try {
          final response = await http.get(
            uri,
            headers: const {
              'User-Agent': 'Sekitarin/1.0 (support@byderr.com)',
            },
          ).timeout(const Duration(seconds: 12));
          if (response.statusCode != 200) continue;
          final decoded = jsonDecode(response.body);
          final features = decoded is Map && decoded['features'] is List
              ? decoded['features'] as List
              : const [];
          for (final feature in features) {
            if (feature is! Map) continue;
            final properties = feature['properties'];
            final geometry = feature['geometry'];
            if (properties is! Map || geometry is! Map) continue;
            final coords = geometry['coordinates'];
            if (coords is! List || coords.length < 2) continue;
            final lng = (coords[0] as num?)?.toDouble();
            final lat = (coords[1] as num?)?.toDouble();
            if (lat == null || lng == null) continue;
            final name = '${properties['name'] ?? ''}'.trim();
            if (name.isEmpty) continue;
            final key = '${name.toLowerCase()}|'
                '${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}';
            if (!seen.add(key)) continue;
            final point = LatLng(lat, lng);
            final distance = _distanceToRoute(point);
            if (distance > 10000) continue;
            final area = '${properties['street'] ?? properties['district'] ?? properties['city'] ?? ''}'
                .trim();
            places.add(_StopByPlace(
              name: name,
              point: point,
              distanceMeters: distance,
              area: area,
            ));
          }
        } catch (_) {
          // Try the next window/keyword; partial results are still useful.
        }
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
    places.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    final result = places.length > 60 ? places.sublist(0, 60) : places;
    if (result.isNotEmpty) _stopByCache[cacheKey] = result;
    return result;
  }

  Future<void> _openStopBy(
      String label, IconData icon, List<String> keywords) async {
    await showAppSheet(context: context, isScrollControlled: true, builder: (sheetContext) => _StopBySheet(
        label: label,
        icon: icon,
        load: () => _fetchStopByPlaces(keywords),
        onPick: (place) async {
          Navigator.of(sheetContext).pop();
          await _stopByActions(place);
        },
      ));
  }

  Future<void> _stopByActions(_StopByPlace place) async {
    final action = await showAppSheet(context: context, builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(FluentIcons.location), title: Text(
                place.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ), subtitle: Text(
                '${formatDistance(place.distanceMeters.round())} '
                '${UiText.t(sheetContext, 'dari rute')}',
              )),
            const Divider(size: 1),
            ListTile(leading: Icon(FluentIcons.map_directions,
                  color: _schemeOf(sheetContext).primary), title: Text(UiText.t(sheetContext, 'Tambah perhentian')), subtitle: Text(UiText.t(
                  sheetContext, 'Lewat tempat ini lalu lanjut ke tujuan.')), onPressed: () => Navigator.of(sheetContext).pop('stop')),
            ListTile(leading: const Icon(FluentIcons.flag), title: Text(UiText.t(sheetContext, 'Jadikan tujuan')), onPressed: () => Navigator.of(sheetContext).pop('destination')),
            ListTile(leading: const Icon(FluentIcons.cancel), title: Text(UiText.t(sheetContext, 'Batal')), onPressed: () => Navigator.of(sheetContext).pop()),
          ],
        ),
      ));
    if (!mounted) return;
    if (action == 'stop') {
      await _addStop(place);
    } else if (action == 'destination') {
      await _confirmReplaceTarget(place);
    }
  }

  Future<void> _addStop(_StopByPlace place) async {
    setState(() {
      _stops = [
        ..._stops,
        DirectionTarget(
          name: place.name,
          lat: place.point.latitude,
          lng: place.point.longitude,
        ),
      ];
      _routeCache = null;
      _fitted = false;
    });
    await _refetchRoute();
  }

  Future<void> _removeStop(int index) async {
    if (index < 0 || index >= _stops.length) return;
    setState(() {
      final next = [..._stops]..removeAt(index);
      _stops = next;
      _routeCache = null;
      _fitted = false;
    });
    await _refetchRoute();
  }

  Future<void> _confirmReplaceTarget(_StopByPlace place) async {
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Ganti tujuan?')),
        content: Text(UiText.t(
          dialogContext,
          'Rute aktif akan diganti ke {0}.',
          [place.name],
        )),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ganti')),
          ),
        ],
      ));
    if (confirmed != true || !mounted) return;
    final target = DirectionTarget(
      name: place.name,
      lat: place.point.latitude,
      lng: place.point.longitude,
    );
    DirectionService.instance.start(target);
    Navigator.of(context).pushReplacement(
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  /// Fits the whole route between the top card and the bottom button.
  /// `move` is used instead of `fitCamera`: the fitted camera sometimes only
  /// repainted after the next gesture, leaving the route half off-screen.
  void _fitWholeRoute() {
    if (_route.length < 2) return;
    final bounds = LatLngBounds.fromPoints(_route);
    try {
      final fitted = CameraFit.bounds(bounds: bounds, padding: _fitPadding)
          .fit(_map.camera);
      _map.move(fitted.center, fitted.zoom);
    } catch (_) {}
  }

  void _fitRoute() {
    if (_fitted || _route.isEmpty || !mounted) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fitWholeRoute();
    });
  }

  Future<void> _startNavigation() async {
    setState(() {
      _navigating = true;
      _follow = true;
    });
    DirectionService.instance.start(_currentTarget);
    DirectionService.instance.setNavigating(true);
    _startNavigationStream();
    _displayUser = _user;
    _markerPos.value = _displayUser;
    _lastMotionAt = DateTime.now();
    _rotationReady = false;
    _motionAnim.repeat();
    _startPolling();
    if (!_switchedToNext) {
      unawaited(widget.onPickupStarted?.call() ?? Future<void>.value());
    }
    PipService.setAutoEnter(true, landscape: false);
    // Focus immediately: wait for the first position if the screen just
    // opened, then centre on the user after the map has rebuilt at zoom 18.
    if (_user == null) {
      await _refreshPosition();
    }
    if (_mapReady && _user != null) {
      // Instant visible focus, then the subtle below-centre framing.
      try {
        _map.move(_user!, 18);
      } catch (_) {}
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapReady = true;
      _followUser();
      _maybeSpeak();
    });
  }

  /// Keeps the route ahead on top: centers on the user, zooms in and rotates
  /// the map so the travel direction points up.
  void _followUser() {
    final user = _displayUser ?? _user;
    if (!_mapReady || user == null || !_follow) return;
    // The per-frame motion loop owns the camera while navigation is running.
    if (_navigating && _motionAnim.isAnimating) return;
    final ahead = _lookAhead(user);
    final rotation = ahead != null ? -_bearing(user, ahead) : 0.0;
    _animateCamera(
      _userBelowCenterFor(user, ahead, rotation),
      18,
      _normalizeRotation(rotation),
    );
  }

  /// Keeps the user marker slightly below the centre (a little more room to
  /// see the road ahead) while the map stays centred on the user.
  LatLng _userBelowCenterFor(LatLng user, LatLng? ahead, double rotation) {
    double viewportMeters = 500;
    try {
      final zoom = _map.camera.zoom;
      final screenHeight = MediaQuery.sizeOf(context).height;
      final latRad = user.latitude * math.pi / 180;
      // Web-Mercator metres per logical pixel at this zoom.
      final metersPerPixel =
          156543.03392 * math.cos(latRad) / math.pow(2, zoom);
      final estimate = metersPerPixel * screenHeight;
      if (estimate.isFinite && estimate > 0) viewportMeters = estimate;
    } catch (_) {}
    // Push the user down along the current screen-up direction. Deriving this
    // from the route bearing made the map slide sideways on every GPS fix.
    final bearing = (-rotation) % 360;
    final factor = _pip ? 0.16 : 0.14;
    final distance = viewportMeters * factor;
    if (!distance.isFinite || distance <= 0 || distance > 20000) {
      return user;
    }
    return _distance.offset(user, distance, bearing);
  }

  /// Route polyline trimmed behind the current position so the line never
  /// keeps trailing behind the arrow after a turn or a late reroute.
  LatLng _projectOnSegment(LatLng p, LatLng a, LatLng b) {
    final latRad = p.latitude * math.pi / 180;
    final kx = math.cos(latRad) * 111320.0;
    const ky = 110540.0;
    final ax = (a.longitude - p.longitude) * kx;
    final ay = (a.latitude - p.latitude) * ky;
    final bx = (b.longitude - p.longitude) * kx;
    final by = (b.latitude - p.latitude) * ky;
    final dx = bx - ax;
    final dy = by - ay;
    final length2 = dx * dx + dy * dy;
    if (length2 == 0) return a;
    var t = -(ax * dx + ay * dy) / length2;
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    return LatLng(
      p.latitude + (ay + dy * t) / ky,
      p.longitude + (ax + dx * t) / kx,
    );
  }

  /// Route polyline from the user's exact (smoothed) position onwards, so the
  /// line always touches the arrow and never keeps old segments behind it.
  List<LatLng> get _displayRoute {
    if (_route.length < 2) return _route;
    // Use the same animated position as the arrow so the line and marker agree.
    final user = _markerPos.value ?? _displayUser ?? _user;
    if (user == null) return _route;
    if (_fallback) return [user, _target];
    var bestIndex = 0;
    var bestPoint = _route.first;
    var bestDist = double.infinity;
    for (var i = 0; i < _route.length - 1; i++) {
      final projected = _projectOnSegment(user, _route[i], _route[i + 1]);
      final d = _distance.as(LengthUnit.Meter, user, projected);
      if (d < bestDist) {
        bestDist = d;
        bestIndex = i;
        bestPoint = projected;
      }
    }
    // Far off the line: keep the full route until the reroute lands.
    if (bestDist > 80) return _route;
    final points = <LatLng>[];
    // Only bridge to the arrow when it is essentially on the line. A longer
    // connector used to cut diagonally across buildings at every corner.
    if (bestDist <= 6) points.add(user);
    points.add(bestPoint);
    for (var i = bestIndex + 1; i < _route.length; i++) {
      points.add(_route[i]);
    }
    return points;
  }

  LatLng? _lookAhead(LatLng user) {
    if (_route.isEmpty) return _target;
    var index = _nearestIndex(_route, user);
    for (var i = index + 1; i < _route.length; i++) {
      if (_distance.as(LengthUnit.Meter, user, _route[i]) >= 18) {
        return _route[i];
      }
      index = i;
    }
    return _route.last;
  }

  double _bearing(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final delta = (to.longitude - from.longitude) * math.pi / 180;
    final y = math.sin(delta) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(delta);
    return math.atan2(y, x) * 180 / math.pi;
  }

  double _normalizeRotation(double value) {
    var rotation = value % 360;
    if (rotation > 180) rotation -= 360;
    if (rotation < -180) rotation += 360;
    return rotation;
  }

  String get _distanceLabel {
    final label = formatDistance(_meters.round());
    return label.isEmpty ? '—' : label;
  }

  /// Clock time the driver is expected to arrive ("19:52").
  String get _arrivalLabel {
    if (_seconds <= 0) return '—';
    final arrival = DateTime.now().add(Duration(seconds: _seconds.round()));
    return DateFormat('HH:mm').format(arrival);
  }

  String get _etaLabel {
    if (_seconds <= 0) return '—';
    final minutes = (_seconds / 60).round();
    if (minutes < 60) return UiText.t(context, '{0} mnt', ['$minutes']);
    final hours = minutes ~/ 60;
    return UiText.t(
      context,
      '{0} jam {1} mnt',
      ['$hours', '${minutes % 60}'],
    );
  }

  String _shortDuration(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      return UiText.t(context, '{0} jam {1} mnt', ['$hours', '${minutes % 60}']);
    }
    return UiText.t(context, '{0} mnt', ['${math.max(1, minutes)}']);
  }

  String _shortDistance(double meters) {
    final label = formatDistance(math.max(1, meters.round()));
    return label.isEmpty ? '—' : label;
  }

  void _showStepsSheet() {
    final scheme = _schemeOf(context);
    showAppSheet(
      context: context,
      builder: (sheetContext) {
        final media = MediaQuery.sizeOf(sheetContext);
        final wide = media.width > media.height && media.width >= 520;
        final rowHeight = wide ? 66.0 : 56.0;
        final columns = wide ? 2 : 1;
        final rows = _steps.isEmpty
            ? 1
            : ((_steps.length + columns - 1) ~/ columns);
        final desiredHeight = 58.0 +
            rows * rowHeight +
            (rows > 1 ? (rows - 1) * 6 : 0) +
            14;
        final sheetHeight = desiredHeight.clamp(
          120.0,
          media.height * 0.72,
        );

        return SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        UiText.t(sheetContext, 'Langkah rute'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${_distanceLabel} · ${_etaLabel}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: _iconBtn(
                        tooltip: UiText.t(sheetContext, 'Tutup'),
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(FluentIcons.chrome_close),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _steps.isEmpty
                    ? Center(
                        child: Icon(
                          FluentIcons.list,
                          size: 28,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: _steps.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisExtent: rowHeight,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemBuilder: (context, index) {
                          final step = _steps[index];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: scheme.outlineVariant
                                    .withValues(alpha: 0.55),
                                width: 0.7,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: scheme.primary
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: _ManeuverIcon(
                                    type: step.type,
                                    modifier: step.modifier,
                                    color: scheme.primary,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _displayInstruction(step),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.25,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _shortDistance(_stepDistance(step)),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurfaceVariant,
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
        );
      },
    );
  }

  void _recenter() {
    if (_navigating && _user != null) {
      setState(() => _follow = true);
      if (!_motionAnim.isAnimating) _motionAnim.repeat();
      _followUser();
      return;
    }
    if (_route.isEmpty) {
      _map.move(_target, 16);
      return;
    }
    _fitWholeRoute();
  }

  Future<void> _stop() async {
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hentikan rute aktif?')),
        content: Text(
          UiText.t(
            dialogContext,
            'Rute ke {0}',
            [_currentTarget.name],
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ));
    if (confirmed != true || !mounted) return;
    DirectionService.instance.stop();
    _stopNavigationUpdates();
    await _tts.stop();
    await PipService.setAutoEnter(false);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final step = _nextStep;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final landscape = MediaQuery.sizeOf(context).width >
        MediaQuery.sizeOf(context).height;
    return AppScaffold(backgroundColor: scheme.surface, body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _user ?? _target,
              initialZoom: _navigating ? 18 : 15,
              // Long intercity routes need a lower zoom: with minZoom 10 a
              // 180 km route could not be fitted and the start/end were cut.
              minZoom: 5,
              maxZoom: 19,
              // A manual pan/zoom stops auto-following until the user taps the
              // recenter button (dragging used to snap back after a few seconds).
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _follow && _navigating) {
                  setState(() => _follow = false);
                }
              },
            ),
            children: [
              const ThemeMapTileLayer(),
              if (_user != null && (_accuracyM ?? 0) > 3)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _user!,
                      radius: math.max(6, _accuracyM!.toDouble()),
                      useRadiusInMeter: true,
                      color: context.sekitar.info.withValues(alpha: 0.12),
                      borderColor:
                          context.sekitar.info.withValues(alpha: 0.35),
                      borderStrokeWidth: 1,
                    ),
                  ],
                ),
              if (_route.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _displayRoute,
                      strokeWidth: _fallback ? 7 : 9,
                      color: _fallback ? context.sekitar.warningBright : scheme.primary,
                      borderStrokeWidth: 2.5,
                      borderColor:
                          FluentTheme.of(context).brightness == Brightness.dark
                              ? scheme.surface
                              : Colors.white,
                      strokeJoin: StrokeJoin.round,
                      strokeCap: StrokeCap.round,
                      pattern: _fallback
                          ? StrokePattern.dashed(segments: const [9, 7])
                          : StrokePattern.solid(),
                    ),
                  ],
                ),
              // Keep the destination/user labels upright while the map is
              // rotated for heading-up navigation. The user marker is driven
              // by the smoothed position so it glides between GPS fixes.
              ValueListenableBuilder<LatLng?>(
                valueListenable: _markerPos,
                builder: (context, marker, _) {
                  final user = marker ?? _user;
                  return MarkerLayer(
                    rotate: true,
                    markers: [
                      if (user != null)
                        Marker(
                          point: user,
                          width: _navigating ? 36 : 30,
                          height: _navigating ? 36 : 30,
                          alignment: Alignment.center,
                          child: _navigating
                              ? const _GMapNavigationMarker()
                              : const _GMapOriginMarker(),
                        ),
                      Marker(
                        point: _target,
                        width: 34,
                        height: 44,
                        // flutter_map anchors topCenter markers above the
                        // point, so the pin tip lands exactly on the target.
                        alignment: Alignment.topCenter,
                        child: const _GMapDestinationPin(),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
          if (!_pip)
            Positioned(
              left: 10,
              right: 10,
              top: MediaQuery.of(context).padding.top + 6,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: landscape ? 560 : 560,
                  ),
                  child: _Surface(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: scheme.outlineVariant.withValues(
                          alpha: FluentTheme.of(context).brightness ==
                                  Brightness.dark
                              ? 0.22
                              : 0.7,
                        ),
                        width: 0.8,
                      ),
                    ),
                    color: scheme.surface,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        8,
                        landscape ? 6 : 7,
                        8,
                        landscape ? 6 : 8,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _iconBtn(
                                tooltip: UiText.t(context, 'Kembali'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(
                                    width: 38, height: 38),
                                padding: EdgeInsets.zero,
                                iconSize: 18,
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(FluentIcons.back),
                              ),
                              const SizedBox(width: 2),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _currentTarget.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.5,
                                        height: 1.15,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Row(
                                      children: [
                                        Text(
                                          _navigating
                                              ? UiText.t(
                                                  context, 'Navigasi aktif')
                                              : UiText.t(context, 'Rute siap'),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: _navigating
                                                ? context.sekitar.success
                                                : scheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (!_navigating) ...[
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: _trafficDot(
                                                context, scheme),
                                          ),
                                        ],
                                        if (widget.nextTarget != null &&
                                            !_switchedToNext) ...[
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              UiText.t(
                                                context,
                                                'Lanjut ke {0} setelah tiba',
                                                [widget.nextTarget!.name],
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color:
                                                    scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (_routeChoices.length > 1)
                                _iconBtn(
                                  tooltip:
                                      UiText.t(context, 'Rute alternatif'),
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 38, height: 38),
                                  padding: EdgeInsets.zero,
                                  iconSize: 18,
                                  onPressed: _showRouteChoices,
                                  icon: const Icon(FluentIcons.branch_fork),
                                ),
                              if (_navigating)
                                _iconBtn(
                                  tooltip: UiText.t(context, 'Suara'),
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 38, height: 38),
                                  padding: EdgeInsets.zero,
                                  iconSize: 18,
                                  onPressed: () {
                                    setState(() => _voiceOn = !_voiceOn);
                                    if (!_voiceOn) _tts.stop();
                                  },
                                  icon: Icon(
                                    _voiceOn
                                        ? FluentIcons.volume3
                                        : FluentIcons.volume_disabled,
                                  ),
                                ),
                              if (!_navigating)
                                Tooltip(
                                  message: UiText.t(context, 'Opsi rute'),
                                  child: ToggleButton(
                                    checked: _avoidTolls,
                                    onChanged: (value) async {
                                      setState(() => _avoidTolls = value);
                                      await _refetchRoute();
                                      if (!mounted || !value) return;
                                      final fallbackRoute = _route.length == 2;
                                      if (fallbackRoute) {
                                        setState(() => _avoidTolls = false);
                                        showErrorSnack(
                                          context,
                                          UiText.t(
                                              context,
                                              'Rute tanpa tol tidak tersedia. Memakai rute biasa.'),
                                        );
                                        await _refetchRoute();
                                      }
                                    },
                                    child: const Icon(
                                        FluentIcons.filter_settings,
                                        size: 19),
                                  ),
                                ),
                              if (!_navigating && _steps.isNotEmpty)
                                _iconBtn(
                                  tooltip: UiText.t(context, 'Langkah rute'),
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 38, height: 38),
                                  padding: EdgeInsets.zero,
                                  iconSize: 18,
                                  onPressed: _showStepsSheet,
                                  icon: const Icon(FluentIcons.list),
                                ),
                            ],
                          ),
                          if (_navigating) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${UiText.t(context, 'Sisa')} '
                                    '${formatDistance(_remainingMeters.round())}'
                                    ' · ${_shortDuration(_remainingSeconds.toDouble())}'
                                    ' · ${UiText.t(context, 'Tiba')} $_arrivalLabel',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                _mampirButton(context, scheme),
                              ],
                            ),
                          ] else ...[
                            const SizedBox(height: 4),
                            _legendRow(context, scheme),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _metric(
                                  UiText.t(context, 'Jarak'),
                                  _distanceLabel,
                                  scheme.primary,
                                ),
                                const SizedBox(width: 16),
                                _metric(
                                  UiText.t(context, 'Perkiraan'),
                                  _etaLabel,
                                  scheme.primary,
                                ),
                                const SizedBox(width: 16),
                                _metric(
                                  UiText.t(context, 'Tiba'),
                                  _arrivalLabel,
                                  scheme.primary,
                                ),
                                const Spacer(),
                                if (_loading || _routing)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: ProgressRing(strokeWidth: 2),
                                    ),
                                  ),
                                _mampirButton(context, scheme),
                              ],
                            ),
                          ],
                          if (_stops.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 28,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (var i = 0; i < _stops.length; i++)
                                    Padding(
                                      padding:
                                          const EdgeInsetsDirectional.only(
                                              end: 6),
                                      child: _Surface(
                                        color: context
                                            .sekitar.muted
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(14),
                                        child: Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                  start: 10, end: 2),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '${i + 1}. ${_stops[i].name}',
                                                style: const TextStyle(
                                                    fontSize: 10.5),
                                              ),
                                              _iconBtn(
                                                icon: const Icon(
                                                    FluentIcons.cancel,
                                                    size: 14),
                                                iconSize: 14,
                                                onPressed: () =>
                                                    _removeStop(i),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 5),
                            Text(
                              _error!,
                              style: TextStyle(
                                  fontSize: 11, color: scheme.error),
                            ),
                          ],
                          if (_fallback) ...[
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                Icon(
                                  FluentIcons.warning,
                                  size: 14,
                                  color: context.sekitar.warningStrong,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    UiText.t(
                                      context,
                                      'Rute perkiraan — OSRM tidak tersedia. Mencoba ulang…',
                                    ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: context.sekitar.warningStrong,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!_pip && _navigating && step != null)
            Positioned(
              left: 10,
              right: 10,
              bottom: 16 + bottomPad,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: landscape ? 460 : 560),
                  child: _Surface(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFF15171A),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.24),
                              shape: BoxShape.circle,
                            ),
                            child: _ManeuverIcon(
                              type: step.type,
                              modifier: step.modifier,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      _shortDistance(_stepDistance(step)),
                                      style: TextStyle(
                                        color: context.sekitar.success,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.15,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _displayInstruction(step),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          height: 1.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${UiText.t(context, 'Sisa')} '
                                  '${formatDistance(_remainingMeters.round())}'
                                  ' · ${_shortDuration(_remainingSeconds.toDouble())}'
                                  ' · ${UiText.t(context, 'Tiba')} $_arrivalLabel',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xB3FFFFFF),
                                    fontSize: 10.5,
                                  ),
                                ),
                                if (_stepAfterNext != null)
                                  Text(
                                    '${UiText.t(context, 'Lalu')}: '
                                    '${_displayInstruction(_stepAfterNext!)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0x99FFFFFF),
                                      fontSize: 10.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Tooltip(
                            message: UiText.t(context, 'Hentikan navigasi'),
                            child: _Surface(
                              color: context.sekitar.danger,
                              shape: const CircleBorder(),
                              child: GestureDetector(
                                onTap: _stop,
                                child: const Padding(
                                  padding: EdgeInsets.all(9),
                                  child: Icon(
                                    FluentIcons.stop_solid,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (!_pip)
            Positioned(
              right: 16,
              bottom: 16 + bottomPad,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: SizedBox(
                    width: 200,
                    height: 42,
                    child: FilledButton(
                      onPressed: _loading ? null : _startNavigation,
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _btnChild(
                        const _GMapStartArrow(),
                        Text(
                          UiText.t(context, 'Mulai'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!_pip)
            Positioned(
              left: 14,
              bottom: ((_navigating && step != null) ? 126 : 84) + bottomPad,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Text(
                    '© Google · © OpenStreetMap',
                    style: TextStyle(
                        fontSize: 8.5, color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
          if (!_pip && widget.nextTarget != null && !_switchedToNext)
            Positioned(
              left: 20,
              right: 20,
              bottom: (_navigating ? 150 : 82) + bottomPad,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: landscape ? 360 : 560),
                  child: SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      onPressed: _loading
                          ? null
                          : () async {
                              await _switchToNext();
                              if (!_navigating) await _startNavigation();
                            },
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: _btnChild(
                        const Icon(FluentIcons.flag, size: 17),
                        Text(
                          UiText.t(context, 'Lanjut antar ke tujuan'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!_pip)
            Positioned(
              right: 14,
              bottom: bottomPad +
                  (_navigating
                      ? (step != null ? 126 : 104)
                      : 86) +
                  ((widget.nextTarget != null && !_switchedToNext)
                      ? (_navigating ? 74 : 46)
                      : 0),
              child: Tooltip(
                message: UiText.t(context, 'Fokus rute'),
                child: _Surface(
                  elevation: 2,
                  color: scheme.surface,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: IconButton(
                    icon: const Icon(FluentIcons.location),
                    onPressed: _recenter,
                  ),
                ),
              ),
            ),
        ],
      ));
  }

  Widget _trafficDot(BuildContext context, _Cs scheme) {
    final level = _liveTrafficLevel ?? trafficLevel();
    final label = level == 2
        ? UiText.t(context, 'Padat')
        : level == 1
            ? UiText.t(context, 'Ramai')
            : UiText.t(context, 'Lancar');
    final color = level == 2
        ? context.sekitar.danger
        : level == 1
            ? context.sekitar.warningStrong
            : context.sekitar.success;
    final full = '${UiText.t(context, 'Lalu lintas')}: $label'
        '${_liveTraffic ? ' · ${UiText.t(context, 'live')}' : ''}';
    final sourceLabel = _liveTraffic
        ? UiText.t(context, 'Data lalu lintas live')
        : UiText.t(context, 'Perkiraan jam sibuk');
    return Tooltip(
      message: '$full\n$sourceLabel',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendRow(BuildContext context, _Cs scheme) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(
            color: Color(0xFF1A73E8),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          UiText.t(context, 'Titik awal'),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Icon(
            FluentIcons.chevron_right,
            size: 10,
            color: scheme.onSurfaceVariant,
          ),
        ),
        SizedBox(
          width: 9,
          height: 12,
          child: CustomPaint(
            painter: _GMapDestinationPinPainter(),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            '${UiText.t(context, 'Tujuan')}: ${_currentTarget.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _mampirButton(BuildContext context, _Cs scheme) {
    return Tooltip(
      message: UiText.t(context, 'Mampir'),
      child: Button(
        onPressed: _showStopByCategories,
        style: _buttonStyle(
          backgroundColor: scheme.primary.withValues(alpha: 0.08),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: scheme.primary.withValues(alpha: 0.25)),
          ),
        ),
        child: _btnChild(
          Icon(FluentIcons.flag, size: 13, color: scheme.primary),
          Text(
            UiText.t(context, 'Mampir'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showStopByCategories() async {
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(FluentIcons.flag,
                      size: 17, color: _schemeOf(sheetContext).primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      UiText.t(sheetContext, 'Mampir'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in _poiCategories)
                    Button(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _openStopBy(
                          UiText.t(context, category.$1),
                          category.$2,
                          category.$3,
                        );
                      },
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      child: _btnChild(
                        Icon(category.$2, size: 16),
                        Text(
                          UiText.t(context, category.$1),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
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
            fontSize: 9.5,
            height: 1.15,
            color: _schemeOf(context).onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _StopByPlace {
  const _StopByPlace({
    required this.name,
    required this.point,
    required this.distanceMeters,
    this.area = '',
  });

  final String name;
  final LatLng point;
  final double distanceMeters;

  /// Street / district from OSM so duplicate brand names ("Pertamina") differ.
  final String area;
}

/// Bottom sheet listing places to stop on the way, sorted by how far they are
/// from the active route. Available whenever a route is active.
class _StopBySheet extends StatefulWidget {
  const _StopBySheet({
    required this.label,
    required this.icon,
    required this.load,
    required this.onPick,
  });

  final String label;
  final IconData icon;
  final Future<List<_StopByPlace>> Function() load;
  final ValueChanged<_StopByPlace> onPick;

  @override
  State<_StopBySheet> createState() => _StopBySheetState();
}

class _StopBySheetState extends State<_StopBySheet> {
  late Future<List<_StopByPlace>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.load();
  }

  void _retry() {
    final next = widget.load();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return FutureBuilder<List<_StopByPlace>>(
      future: _future,
      builder: (context, snapshot) {
        final media = MediaQuery.sizeOf(context);
        final wide = media.width > media.height && media.width >= 520;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final failed = snapshot.hasError;
        final places = snapshot.data ?? const <_StopByPlace>[];
        final columns = wide && places.length > 1 ? 2 : 1;
        final rows = places.isEmpty
            ? 1
            : ((places.length + columns - 1) ~/ columns);
        final itemHeight = wide ? 78.0 : 74.0;
        final contentHeight = loading
            ? 80.0
            : failed
                ? 150.0
                : places.isEmpty
                    ? 110.0
                    : rows * itemHeight + (rows - 1) * 6 + 12;
        final sheetHeight = (56.0 + contentHeight).clamp(
          130.0,
          media.height * (wide ? 0.85 : 0.62),
        );

        Widget content;
        if (loading) {
          content = const Center(child: ProgressRing());
        } else if (failed) {
          content = Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(FluentIcons.cloud_not_synced,
                      size: 30, color: scheme.outline),
                  const SizedBox(height: 6),
                  Text(
                    UiText.t(context, 'Gagal memuat tempat mampir.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: Button(
                      onPressed: _retry,
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                      ),
                      child: Text(
                        UiText.t(context, 'Coba lagi'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (places.isEmpty) {
          content = Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 26, color: scheme.outline),
                  const SizedBox(height: 6),
                  Text(
                    UiText.t(
                      context,
                      'Tidak ada {0} di sepanjang rute.',
                      [widget.label],
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          content = GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            itemCount: places.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: itemHeight,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final place = places[index];
              final minutes = math.max(
                1,
                ((place.distanceMeters * 2 / 1000) / 20 * 60).ceil(),
              );
              final details = [
                if (place.area.isNotEmpty) place.area,
                UiText.t(context, '{0} dari rute',
                    [formatDistance(place.distanceMeters.round())]),
                '+$minutes ${UiText.t(context, 'mnt')}',
              ].join(' · ');
              return HoverButton(
                onPressed: () => widget.onPick(place),
                builder: (context, states) {
                  final active = states.isHovered || states.isPressed;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? scheme.surfaceContainerHighest
                          : scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.55),
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            widget.icon,
                            size: 16,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                place.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                details,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.2,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          FluentIcons.chevron_right,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        }

        return SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(widget.icon, size: 17, color: scheme.primary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${UiText.t(context, 'Mampir')} · ${widget.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: _iconBtn(
                        tooltip: UiText.t(context, 'Muat ulang'),
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        onPressed: _retry,
                        icon: const Icon(FluentIcons.refresh),
                      ),
                    ),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: _iconBtn(
                        tooltip: UiText.t(context, 'Tutup'),
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(FluentIcons.chrome_close),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: SafeArea(top: false, child: content)),
            ],
          ),
        );
      },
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
  Color? backgroundColor, EdgeInsetsGeometry? padding, OutlinedBorder? shape,
}) {
  return ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(backgroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    shape: WidgetStatePropertyAll(shape),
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

Widget _iconBtn({
  BoxConstraints? constraints, required Widget icon, double? iconSize, VoidCallback? onPressed, EdgeInsetsGeometry? padding, String? tooltip, VisualDensity? visualDensity,
}) {
  Widget themed = icon;
  if (icon is Icon) {
    themed = Icon(icon.icon,
        size: iconSize ?? icon.size,
        color: icon.color,
        semanticLabel: icon.semanticLabel);
  }
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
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


/// Google-Maps-style origin marker: white halo around a blue dot.
class _GMapOriginMarker extends StatelessWidget {
  const _GMapOriginMarker();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Center(
          child: Container(
            width: 15,
            height: 15,
            decoration: const BoxDecoration(
              color: Color(0xFF1A73E8),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// Google-Maps-style navigation marker: blue arrow with white outline.
class _GMapNavigationMarker extends StatelessWidget {
  const _GMapNavigationMarker();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(34, 34),
      painter: _GMapNavigationPainter(),
    );
  }
}

class _GMapNavigationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final path = ui.Path()
      ..moveTo(cx, 3)
      ..lineTo(w - 4, h - 5)
      ..lineTo(cx, h - 11)
      ..lineTo(4, h - 5)
      ..close();
    canvas.drawShadow(path, const Color(0x8A000000), 3, false);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF1A73E8)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Google-Maps-style destination pin (red teardrop with white center).
class _GMapDestinationPin extends StatelessWidget {
  const _GMapDestinationPin();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(34, 44),
      painter: _GMapDestinationPinPainter(),
    );
  }
}

class _GMapDestinationPinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final radius = w * 0.42;
    final cy = radius + 2;
    final head = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
    final tail = ui.Path()
      ..moveTo(cx - radius * 0.74, cy + radius * 0.42)
      ..lineTo(cx, h)
      ..lineTo(cx + radius * 0.74, cy + radius * 0.42)
      ..close();
    final pin = ui.Path.combine(
      ui.PathOperation.union,
      ui.Path()..addOval(head),
      tail,
    );
    canvas.drawShadow(pin, const Color(0x8A000000), 4, false);
    canvas.drawPath(pin, Paint()..color = const Color(0xFFEA4335));
    canvas.drawCircle(
      Offset(cx, cy),
      radius * 0.4,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


/// Google-Maps-style navigation arrow used on the "Mulai" button.
class _GMapStartArrow extends StatelessWidget {
  const _GMapStartArrow();

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? Colors.white;
    return CustomPaint(
      size: const Size(16, 16),
      painter: _GMapStartArrowPainter(color),
    );
  }
}

class _GMapStartArrowPainter extends CustomPainter {
  const _GMapStartArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final path = ui.Path()
      ..moveTo(cx, 1.5)
      ..lineTo(w - 2, h - 2.5)
      ..lineTo(cx, h - 6.5)
      ..lineTo(2, h - 2.5)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GMapStartArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}


/// Google-Maps-style maneuver icon for turn-by-turn steps.
class _ManeuverIcon extends StatelessWidget {
  const _ManeuverIcon({
    required this.type,
    required this.modifier,
    required this.color,
    required this.size,
  });

  final String type;
  final String modifier;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (type == 'arrive') {
      return Icon(FluentIcons.flag, size: size, color: color);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _ManeuverPainter(
        kind: _kindFor(type, modifier),
        color: color,
      ),
    );
  }

  static String _kindFor(String type, String modifier) {
    if (type == 'roundabout' || type == 'rotary') return 'roundabout';
    // The depart/continue modifier is a road bearing, not a turn.
    if (type == 'depart' || type == 'continue' || type == 'new name') {
      return 'straight';
    }
    if (modifier.contains('uturn')) return 'uturn';
    if (modifier.contains('left')) return 'left';
    if (modifier.contains('right')) return 'right';
    return 'straight';
  }
}

class _ManeuverPainter extends CustomPainter {
  const _ManeuverPainter({required this.kind, required this.color});

  final String kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.14
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final head = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    void arrowHead(Offset tip, double angle) {
      final len = w * 0.3;
      final spread = w * 0.28;
      canvas.save();
      canvas.translate(tip.dx, tip.dy);
      canvas.rotate(angle);
      final path = ui.Path()
        ..moveTo(0, 0)
        ..lineTo(-len, -spread)
        ..lineTo(-len, spread)
        ..close();
      canvas.drawPath(path, head);
      canvas.restore();
    }

    final path = ui.Path();
    switch (kind) {
      case 'left':
        path.moveTo(w * 0.68, h * 0.92);
        path.lineTo(w * 0.68, h * 0.42);
        path.lineTo(w * 0.26, h * 0.42);
        canvas.drawPath(path, paint);
        arrowHead(Offset(w * 0.12, h * 0.42), math.pi);
        break;
      case 'right':
        path.moveTo(w * 0.32, h * 0.92);
        path.lineTo(w * 0.32, h * 0.42);
        path.lineTo(w * 0.74, h * 0.42);
        canvas.drawPath(path, paint);
        arrowHead(Offset(w * 0.88, h * 0.42), 0);
        break;
      case 'uturn':
        path.moveTo(w * 0.68, h * 0.92);
        path.lineTo(w * 0.68, h * 0.4);
        path.cubicTo(
            w * 0.68, h * 0.1, w * 0.32, h * 0.1, w * 0.32, h * 0.4);
        path.lineTo(w * 0.32, h * 0.62);
        canvas.drawPath(path, paint);
        arrowHead(Offset(w * 0.32, h * 0.78), math.pi / 2);
        break;
      case 'roundabout':
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w / 2, h * 0.48), radius: w * 0.3),
          -math.pi * 0.85,
          math.pi * 1.55,
          false,
          paint,
        );
        path.moveTo(w * 0.5, h * 0.78);
        path.lineTo(w * 0.5, h * 0.95);
        canvas.drawPath(path, paint);
        arrowHead(Offset(w * 0.5, h * 0.9), math.pi / 2);
        arrowHead(Offset(w * 0.22, h * 0.2), math.pi * 0.8);
        break;
      default:
        path.moveTo(w * 0.5, h * 0.92);
        path.lineTo(w * 0.5, h * 0.2);
        canvas.drawPath(path, paint);
        arrowHead(Offset(w * 0.5, h * 0.08), -math.pi / 2);
    }
  }

  @override
  bool shouldRepaint(covariant _ManeuverPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
