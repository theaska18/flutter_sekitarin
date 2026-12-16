import 'dart:async';

import 'package:apivideo_live_stream/apivideo_live_stream.dart';
import 'package:flutter/widgets.dart';

import '../core/api_client.dart';
import 'live_like_queue.dart';
import 'screen_awake.dart';

/// Keeps an active host live session alive while the host screen is closed.
/// The streaming controller, polling, comments and stats live here so that
/// navigating back only minimises the live (mini window + floating controls).
class LiveHostService extends ChangeNotifier {
  LiveHostService._();

  static final LiveHostService instance = LiveHostService._();

  ApiClient? _api;
  Map<String, dynamic>? account;
  Map<String, dynamic>? live;
  ApiVideoLiveStreamController? controller;

  bool _sessionActive = false;
  bool hostScreenVisible = false;
  bool cameraReady = false;
  bool muted = false;
  bool streamConnected = false;
  bool ending = false;
  String? streamErrorKey;

  Timer? _poll;
  LiveLikeQueue? _likes;
  int lastCommentId = 0;

  List<Map<String, dynamic>> comments = [];
  List<int> joinedCounts = [];
  int prevViewerCount = 0;
  List<Map<String, dynamic>> products = [];
  Map<String, dynamic>? pinned;
  int viewerCount = 0;
  int peakViewerCount = 0;
  int likeCount = 0;
  int orderCount = 0;
  num gmv = 0;
  String currency = 'IDR';
  List<Map<String, dynamic>> recentOrders = [];

  bool get isActive => _sessionActive;

  void setHostScreenVisible(bool visible) {
    if (hostScreenVisible == visible) return;
    hostScreenVisible = visible;
    notifyListeners();
  }

  int get accountId => (account?['account_id'] as int?) ?? 0;

  int? get liveId {
    final id = live?['live_id'];
    return id is int ? id : null;
  }

  bool get isLive => '${live?['status']}' == 'live';

  String? get streamErrorKeyValue => streamErrorKey;

  Future<void> startSession({
    required ApiClient api,
    required Map<String, dynamic> accountData,
    required Map<String, dynamic> liveData,
  }) async {
    if (controller != null) await _disposeController();
    _api = api;
    account = Map<String, dynamic>.from(accountData);
    live = Map<String, dynamic>.from(liveData);
    _sessionActive = true;
    unawaited(ScreenAwake.acquire('live_host'));
    cameraReady = false;
    muted = false;
    streamConnected = false;
    ending = false;
    streamErrorKey = null;
    lastCommentId = 0;
    comments = [];
    joinedCounts = [];
    prevViewerCount = 0;
    _likes?.dispose();
    final id = liveId;
    _likes = id == null
        ? null
        : LiveLikeQueue(
            api: api,
            liveId: id,
            accountId: '$accountId',
            onCount: (value) {
              likeCount = value;
              notifyListeners();
            },
          );
    applyLivePayload(live!, reset: true, notify: false);
    _poll?.cancel();
    if (id != null) {
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollLive());
    }
    notifyListeners();
    await _initCamera(live!);
  }

  void applyLivePayload(
    Map<String, dynamic> fresh, {
    bool reset = false,
    bool notify = true,
  }) {
    live = Map<String, dynamic>.from(fresh);
    products = (fresh['products'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    pinned = fresh['pinned_product'] is Map
        ? Map<String, dynamic>.from(fresh['pinned_product'] as Map)
        : null;
    viewerCount = (fresh['viewer_count'] as num?)?.toInt() ?? 0;
    peakViewerCount =
        (fresh['peak_viewer_count'] as num?)?.toInt() ?? viewerCount;
    final rawLikes = (fresh['like_count'] as num?)?.toInt() ?? 0;
    likeCount = _likes?.syncServerCount(rawLikes) ?? rawLikes;
    orderCount = (fresh['order_count'] as num?)?.toInt() ?? 0;
    gmv = (fresh['gmv'] as num?) ?? 0;
    currency = '${fresh['currency'] ?? 'IDR'}';
    recentOrders = (fresh['recent_orders'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (reset) {
      comments = [];
      lastCommentId = 0;
      joinedCounts = [];
      prevViewerCount = viewerCount;
    } else if (viewerCount > prevViewerCount) {
      final diff = viewerCount - prevViewerCount;
      if (joinedCounts.length >= 8) joinedCounts.removeAt(0);
      joinedCounts.add(diff);
      prevViewerCount = viewerCount;
    } else {
      prevViewerCount = viewerCount;
    }
    if (notify) notifyListeners();
  }

  void addLike() {
    if (!isLive) return;
    _likes?.addLike();
  }

  Future<void> refreshNow() => _pollLive();

  void mergeComments(List<Map<String, dynamic>> incoming,
      {bool notify = true}) {
    for (final item in incoming) {
      final id = item['comment_id'];
      if (id is int && !comments.any((c) => c['comment_id'] == id)) {
        comments.add(item);
      }
      if (id is int && id > lastCommentId) lastCommentId = id;
    }
    if (comments.length > 80) {
      comments.removeRange(0, comments.length - 80);
    }
    if (notify) notifyListeners();
  }

  Future<void> _pollLive() async {
    if (ending) return;
    final api = _api;
    final id = liveId;
    final currentLive = live;
    if (api == null || id == null || currentLive == null) return;
    try {
      final data = await api.get(
        'live/$id',
        query: {if (lastCommentId > 0) 'since_id': '$lastCommentId'},
      );
      final fresh = data is Map && data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh == null) return;
      if ('${fresh['status']}' != 'live') {
        live = fresh;
        await _finishInternal();
        return;
      }
      final incoming = (fresh['comments'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      applyLivePayload(fresh, notify: false);
      mergeComments(incoming, notify: false);
      notifyListeners();
    } catch (_) {
      // The next poll retries.
    }
  }

  Future<void> _initCamera(Map<String, dynamic> liveData) async {
    await _disposeController();
    final api = _api;
    final acc = account;
    if (api == null || acc == null) return;
    late final ApiVideoLiveStreamController ctrl;
    ctrl = ApiVideoLiveStreamController(
      // Mobile-friendly ingest: 480p/24fps at ~550 kbps total keeps cellular
      // uploads real-time (720p/2 Mbps backed up and delayed the video).
      initialAudioConfig: AudioConfig(
        bitrate: 48000,
        channel: Channel.mono,
      ),
      initialVideoConfig: VideoConfig(
        bitrate: 500000,
        resolution: Resolution.RESOLUTION_480,
        fps: 24,
      ),
      initialCameraPosition: CameraPosition.front,
      onConnectionSuccess: () {
        if (controller != ctrl) return;
        streamConnected = true;
        streamErrorKey = null;
        notifyListeners();
      },
      onConnectionFailed: (error) {
        debugPrint('live connection failed: $error');
        if (controller != ctrl) return;
        streamConnected = false;
        streamErrorKey =
            'Gagal memulai siaran. Periksa koneksi dan izin kamera.';
        notifyListeners();
      },
      onDisconnection: () {
        if (controller != ctrl || ending) return;
        streamConnected = false;
        streamErrorKey = 'Koneksi siaran terputus. Mencoba menyambung ulang…';
        notifyListeners();
      },
      onError: (error) {
        debugPrint('live error: $error');
        if (controller != ctrl) return;
        streamConnected = false;
        streamErrorKey =
            'Gagal memulai siaran. Periksa koneksi dan izin kamera.';
        notifyListeners();
      },
    );
    controller = ctrl;
    try {
      await ctrl.initialize();
      if (controller != ctrl) return;
      cameraReady = true;
      streamConnected = false;
      streamErrorKey = null;
      notifyListeners();
      final streamKey = '${liveData['stream_key'] ?? ''}';
      final rtmpUrl = '${liveData['rtmp_url'] ?? ''}';
      if (streamKey.isEmpty || rtmpUrl.isEmpty) {
        throw Exception('Konfigurasi server live belum lengkap.');
      }
      await ctrl.startStreaming(streamKey: streamKey, url: rtmpUrl);
    } catch (error) {
      debugPrint('live start error: $error');
      if (controller != ctrl) return;
      cameraReady = false;
      streamConnected = false;
      streamErrorKey = 'Gagal memulai siaran. Periksa koneksi dan izin kamera.';
      notifyListeners();
    }
  }

  Future<void> retryCamera() async {
    final current = live;
    if (!_sessionActive || current == null) return;
    ending = false;
    streamErrorKey = null;
    streamConnected = false;
    notifyListeners();
    await _initCamera(current);
  }

  Future<void> _disposeController() async {
    final ctrl = controller;
    controller = null;
    cameraReady = false;
    if (ctrl != null) {
      try {
        await ctrl.stopStreaming().timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        await ctrl.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  Future<void> _finishInternal() async {
    ending = true;
    _poll?.cancel();
    _poll = null;
    _sessionActive = false;
    _likes?.dispose();
    _likes = null;
    unawaited(ScreenAwake.release('live_host'));
    final ctrl = controller;
    controller = null;
    cameraReady = false;
    notifyListeners();
    if (ctrl != null) {
      unawaited(() async {
        try {
          await ctrl.stopStreaming().timeout(const Duration(seconds: 2));
        } catch (_) {}
        try {
          await ctrl.dispose().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }());
    }
  }

  Future<void> sendComment(String text) async {
    final api = _api;
    final id = liveId;
    if (api == null || id == null) return;
    final data = await api.post(
      'live/$id/comment',
      {'body': text},
      '$accountId',
    );
    if (data['comment'] is Map) {
      final row = Map<String, dynamic>.from(data['comment'] as Map);
      mergeComments([row]);
    }
  }

  Future<void> deleteComment(Map<String, dynamic> comment) async {
    final api = _api;
    final id = liveId;
    final commentId = comment['comment_id'];
    if (api == null || id == null || commentId is! int) return;
    await api.post(
      'live/$id/comment/$commentId/delete',
      const {},
      '$accountId',
    );
    comments.removeWhere((c) => c['comment_id'] == commentId);
    notifyListeners();
  }

  Future<void> pinProduct(Map<String, dynamic> product) async {
    final api = _api;
    final id = liveId;
    final serviceId = product['service_id'];
    if (api == null || id == null || serviceId is! int) return;
    final data = await api.post(
      'live/$id/pin',
      {'service_id': serviceId},
      '$accountId',
    );
    if (data['live'] is Map) {
      applyLivePayload(Map<String, dynamic>.from(data['live'] as Map));
    }
  }

  Future<void> unpinProduct() async {
    final api = _api;
    final id = liveId;
    if (api == null || id == null) return;
    final data = await api.post(
      'live/$id/pin',
      {'service_id': 0},
      '$accountId',
    );
    if (data['live'] is Map) {
      applyLivePayload(Map<String, dynamic>.from(data['live'] as Map));
    }
  }

  Future<void> toggleMute() async {
    final ctrl = controller;
    if (ctrl == null) return;
    try {
      await ctrl.toggleMute();
      muted = await ctrl.isMuted;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> switchCamera() async {
    final ctrl = controller;
    if (ctrl == null) return;
    try {
      await ctrl.switchCamera();
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> endLive() async {
    final api = _api;
    final id = liveId;
    if (api == null || id == null) return null;
    ending = true;
    final data = await api.post(
      'live/$id/end',
      const {},
      '$accountId',
    );
    final finalLive = data['live'] is Map
        ? Map<String, dynamic>.from(data['live'] as Map)
        : null;
    if (finalLive != null) live = finalLive;
    await _finishInternal();
    return finalLive;
  }
}

/// Tracks whether a live host screen route is currently in the navigator stack.
/// The mini window is shown whenever a live session is active and no host
/// screen is open, regardless of which tab or pushed page the user is on.
class LiveHostRouteTracker extends NavigatorObserver {
  static const String routeName = '/live-host';
  final Set<Route<dynamic>> _hostRoutes = {};

  void _sync() {
    LiveHostService.instance.setHostScreenVisible(_hostRoutes.isNotEmpty);
  }

  bool _isHostRoute(Route<dynamic>? route) => route?.settings.name == routeName;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isHostRoute(route)) {
      _hostRoutes.add(route);
      _sync();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_hostRoutes.remove(route)) _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_hostRoutes.remove(route)) _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null && _hostRoutes.remove(oldRoute)) _sync();
    if (_isHostRoute(newRoute)) {
      _hostRoutes.add(newRoute!);
      _sync();
    }
  }
}

final LiveHostRouteTracker liveHostRouteTracker = LiveHostRouteTracker();
