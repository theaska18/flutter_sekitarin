import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../services/live_guest_room.dart';
import '../../services/live_like_queue.dart';
import '../../services/screen_awake.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../orders/business_catalog_screen.dart';
import 'live_guest_screen.dart';
import 'live_guest_tiles.dart';
import 'live_widgets.dart';
import '../theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

bool _nativeGuestPermission() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

class LiveViewerScreen extends StatefulWidget {
  const LiveViewerScreen({
    super.key,
    required this.liveId,
    this.initialLive,
  });

  final int liveId;
  final Map<String, dynamic>? initialLive;

  @override
  State<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends State<LiveViewerScreen> {
  Map<String, dynamic>? _live;
  RTCPeerConnection? _pc;
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  bool _rendererReady = false;
  bool _videoReady = false;
  bool _videoLoading = false;
  bool _videoFailed = false;
  bool _liveLoadFailed = false;
  bool _disposed = false;
  Timer? _poll;
  Timer? _videoRetry;
  int _lastCommentId = 0;
  final List<Map<String, dynamic>> _comments = [];
  List<Map<String, dynamic>> _recentOrders = [];
  List<int> _joinedCounts = [];
  int _prevViewerCount = 0;
  bool _hasViewerBaseline = false;
  int _likeCount = 0;
  late final LiveLikeQueue _likes;
  final LiveLikeOverlayController _heartController =
      LiveLikeOverlayController();
  DateTime? _lastLikeErrorAt;
  LiveGuestRoom? _guestRoom;
  bool _joinBusy = false;
  bool _guestScreenOpen = false;
  int? _joinDismissedId;
  int? _openedGuestId;
  int _viewerCount = 0;
  int _orderCount = 0;
  final TextEditingController _comment = TextEditingController();
  final Set<int> _seenComments = <int>{};
  final String _awakeTag = 'live_viewer_${identityHashCode(Object())}';

  bool get _isPersonalHost {
    final host = _live?['host'];
    return host is Map && '${host['type_code'] ?? ''}' == 'personal';
  }

  bool get _isHost => _live?['is_host'] == true;

  Map<String, dynamic>? get _myJoin {
    final raw = _live?['my_join'];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }

  List<Map<String, dynamic>> get _guests {
    final raw = _live?['guests'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  LiveGuestRoom _ensureGuestRoom() {
    final existing = _guestRoom;
    if (existing != null) return existing;
    final room = LiveGuestRoom();
    room.addListener(_onGuestRoomChanged);
    _guestRoom = room;
    return room;
  }

  void _onGuestRoomChanged() {
    if (_guestRoom?.hostVideo != null &&
        (_pc != null || _videoLoading || _videoRetry != null)) {
      _pauseHostVideo();
    }
    if (mounted) setState(() {});
  }

  void _pauseHostVideo() {
    _videoRetry?.cancel();
    _videoReady = false;
    _videoLoading = false;
    _videoFailed = false;
    final pc = _pc;
    _pc = null;
    if (pc != null) {
      unawaited(() async {
        try {
          await pc.close();
        } catch (_) {}
        try {
          await pc.dispose();
        } catch (_) {}
      }());
    }
    try {
      _remoteRenderer.srcObject = null;
    } catch (_) {}
  }

  Future<void> _openGuestScreen() async {
    if (_guestScreenOpen || !mounted || _disposed) return;
    final room = _guestRoom;
    if (room == null) return;
    _guestScreenOpen = true;
    // Avoid a second WHEP decode on the same device while the guest screen
    // plays the host stream.
    if (mounted) setState(_pauseHostVideo);
    try {
      await Navigator.of(context).push<void>(
        FluentPageRoute<void>(
          builder: (_) => LiveGuestScreen(
            liveId: widget.liveId,
            live: _live,
            room: room,
            onLeave: _leaveJoin,
          ),
        ),
      );
    } finally {
      _guestScreenOpen = false;
      if (mounted &&
          !_disposed &&
          '${_live?['status']}' == 'live' &&
          !_videoReady &&
          !_videoLoading) {
        _ensureVideo();
      }
    }
  }

  Future<void> _syncJoinState() async {
    if (!mounted || _disposed) return;
    final live = _live;
    if (live == null) return;
    final status = '${live['status']}';
    if (status != 'live') {
      if (_guestRoom != null) await _guestRoom!.leaveRoom();
      return;
    }
    final my = _myJoin;
    final myStatus = '${my?['status'] ?? ''}';
    final approved = myStatus == 'live';
    final api = context.read<AuthStore>().api;
    // Always keep the viewer in the LiveKit room: the host now publishes the
    // live camera there, so this is the primary low-latency video path.
    final room = _ensureGuestRoom();
    if (room.liveId != widget.liveId && !room.connecting) {
      if (room.connected) await room.leaveRoom(notify: false);
      if (!mounted || _disposed) return;
      unawaited(room.connect(
        api: api,
        liveId: widget.liveId,
        publish: approved,
      ));
    } else if (room.liveId == widget.liveId &&
        ((!room.connected && !room.connecting) ||
            (approved && room.connected && !room.publishing))) {
      unawaited(room.connect(
        api: api,
        liveId: widget.liveId,
        publish: approved,
      ));
    }
    if (!approved) {
      if (myStatus == 'rejected' || myStatus == 'ended') {
        final gid = my?['guest_id'];
        if (gid is int && _joinDismissedId != gid) {
          _joinDismissedId = gid;
          if (myStatus == 'rejected' && mounted) {
            showAppToast(
              context,
              UiText.t(context, 'Permintaan bergabung ditolak host.'),
              error: true,
            );
          }
        }
        if (room.publishing) {
          // Reconnect subscribe-only so the host stream stays visible.
          unawaited(room.connect(
            api: api,
            liveId: widget.liveId,
            publish: false,
          ));
        }
        if (_guestScreenOpen && mounted) {
          _guestScreenOpen = false;
          Navigator.of(context).maybePop();
        }
      }
      return;
    }
    final myGuestId = my?['guest_id'] is int ? my!['guest_id'] as int : null;
    if (approved &&
        myGuestId != null &&
        !_guestScreenOpen &&
        _openedGuestId != myGuestId) {
      _openedGuestId = myGuestId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_disposed) unawaited(_openGuestScreen());
      });
    }
  }

  Future<void> _requestJoin() async {
    if (_joinBusy) return;
    setState(() => _joinBusy = true);
    try {
      if (_nativeGuestPermission()) {
        final statuses = await [
          Permission.camera,
          Permission.microphone,
        ].request();
        if (!mounted) return;
        if (statuses[Permission.camera] != PermissionStatus.granted ||
            statuses[Permission.microphone] != PermissionStatus.granted) {
          showErrorSnack(
            context,
            UiText.t(
              context,
              'Izin kamera dan mikrofon diperlukan untuk bergabung.',
            ),
          );
          return;
        }
      }
      final data = await context.read<AuthStore>().api.post(
        'live/${widget.liveId}/join',
        const {},
      );
      if (!mounted) return;
      final my = data['my_join'] is Map
          ? Map<String, dynamic>.from(data['my_join'] as Map)
          : data['guest'] is Map
              ? {
                  'status': 'pending',
                  ...Map<String, dynamic>.from(data['guest'] as Map),
                }
              : null;
      setState(() {
        _joinDismissedId = null;
        if (my != null) _live = {...?_live, 'my_join': my};
      });
      unawaited(_syncJoinState());
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _joinBusy = false);
    }
  }

  Future<void> _leaveJoin() async {
    final my = _myJoin;
    final gid = my?['guest_id'];
    setState(() {
      if (gid is int) _joinDismissedId = gid;
      _openedGuestId = null;
      _live = {...?_live, 'my_join': null};
    });
    if (_guestRoom != null) await _guestRoom!.leaveRoom();
    if (gid is int) {
      try {
        await context.read<AuthStore>().api.post(
          'live/${widget.liveId}/guest/$gid/leave',
          const {},
        );
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        final remaining = _guests.where((g) => g['guest_id'] != gid).toList();
        _live = {...?_live, 'guests': remaining, 'my_join': null};
      });
    }
  }

  Widget _joinControl(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? background,
    Color? color,
  }) {
    return Tooltip(
      message: tooltip,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            background ?? Colors.black.withValues(alpha: 0.58),
          ),
          shape: const WidgetStatePropertyAll(CircleBorder()),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: color ?? Colors.white, size: 21),
        ),
      ),
    );
  }

  Widget _joinBar(BuildContext context) {
    final live = _live;
    if (live == null || '${live['status']}' != 'live' || _isHost) {
      return const SizedBox.shrink();
    }
    if (live['allow_join'] != true) return const SizedBox.shrink();
    final my = _myJoin;
    final status = '${my?['status'] ?? ''}';
    final scheme = LiveScheme(context);
    if (status == 'pending') {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width - 20).clamp(120, 320),
        ),
        child: Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: ProgressRing(
                strokeWidth: 2,
                activeColor: Colors.white,
              ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                UiText.t(context, 'Menunggu persetujuan host…'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Button(
              onPressed: _leaveJoin,
              style: ButtonStyle(
                foregroundColor: const WidgetStatePropertyAll(Colors.white),
                backgroundColor:
                    const WidgetStatePropertyAll(Colors.transparent),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
              child: Text(UiText.t(context, 'Batalkan')),
            ),
          ],
        ),
      ),
      );
    }
    if (status == 'live') {
      final room = _guestRoom;
      final micOn = room?.micOn ?? true;
      final camOn = room?.cameraOn ?? true;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _joinControl(
            context,
            icon: micOn ? FluentIcons.microphone : FluentIcons.mic_off,
            tooltip: UiText.t(context, micOn ? 'Bisu mic' : 'Aktifkan mic'),
            onTap: () => room?.toggleMic(),
          ),
          const SizedBox(width: 5),
          _joinControl(
            context,
            icon: camOn ? FluentIcons.video : FluentIcons.video_off,
            tooltip: UiText.t(
              context,
              camOn ? 'Matikan kamera' : 'Nyalakan kamera',
            ),
            onTap: () => room?.toggleCamera(),
          ),
          const SizedBox(width: 5),
          _joinControl(
            context,
            icon: FluentIcons.full_screen,
            tooltip: UiText.t(context, 'Layar peserta'),
            onTap: _openGuestScreen,
          ),
          const SizedBox(width: 5),
          _joinControl(
            context,
            icon: FluentIcons.decline_call,
            tooltip: UiText.t(context, 'Keluar'),
            background: context.sekitar.dangerOverlay.withValues(alpha: 0.88),
            onTap: _leaveJoin,
          ),
        ],
      );
    }
    return FilledButton(
      onPressed: _joinBusy ? null : _requestJoin,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.primary),
        foregroundColor: WidgetStatePropertyAll(scheme.onPrimary),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _joinBusy
              ? SizedBox(
                  width: 15,
                  height: 15,
                  child: ProgressRing(
                    strokeWidth: 2,
                    activeColor: scheme.onPrimary,
                  ),
                )
              : const Icon(FluentIcons.add_friend, size: 17),
          const SizedBox(width: 6),
          Text(
            UiText.t(context, 'Gabung'),
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(ScreenAwake.acquire(_awakeTag));
    _likes = LiveLikeQueue(
      api: context.read<AuthStore>().api,
      liveId: widget.liveId,
      onCount: (value) {
        if (mounted) setState(() => _likeCount = value);
      },
      onError: (error) {
        if (!mounted) return;
        final now = DateTime.now();
        if (_lastLikeErrorAt == null ||
            now.difference(_lastLikeErrorAt!) > const Duration(seconds: 3)) {
          _lastLikeErrorAt = now;
          showErrorSnack(context, error);
        }
      },
    );
    if (widget.initialLive != null) {
      _applyLive(Map<String, dynamic>.from(widget.initialLive!));
    }
    _fetchLive();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _fetchLive());
  }

  @override
  void dispose() {
    _disposed = true;
    _guestRoom?.dispose();
    _likes.dispose();
    unawaited(ScreenAwake.release(_awakeTag));
    _poll?.cancel();
    _videoRetry?.cancel();
    final pc = _pc;
    _pc = null;
    unawaited(() async {
      if (pc != null) {
        try {
          await pc.close();
        } catch (_) {}
        try {
          await pc.dispose();
        } catch (_) {}
      }
      try {
        await _remoteRenderer.dispose();
      } catch (_) {}
    }());
    _comment.dispose();
    super.dispose();
  }

  void _applyLive(
    Map<String, dynamic> fresh, {
    bool trackEvents = false,
  }) {
    _live = fresh;
    final serverLikes = (fresh['like_count'] as num?)?.toInt() ?? _likeCount;
    _likeCount = _likes.syncServerCount(serverLikes);
    _viewerCount = (fresh['viewer_count'] as num?)?.toInt() ?? _viewerCount;
    _orderCount = (fresh['order_count'] as num?)?.toInt() ?? _orderCount;
    _recentOrders = (fresh['recent_orders'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (trackEvents) {
      if (!_hasViewerBaseline) {
        _hasViewerBaseline = true;
        _prevViewerCount = _viewerCount;
      } else if (_viewerCount > _prevViewerCount) {
        final diff = _viewerCount - _prevViewerCount;
        if (_joinedCounts.length >= 8) _joinedCounts.removeAt(0);
        _joinedCounts.add(diff);
        _prevViewerCount = _viewerCount;
      } else {
        _prevViewerCount = _viewerCount;
      }
    } else {
      _prevViewerCount = _viewerCount;
      _hasViewerBaseline = true;
    }
    final incoming = (fresh['comments'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    for (final item in incoming) {
      final id = item['comment_id'];
      if (id is int && _seenComments.add(id)) {
        _comments.add(item);
        if (id > _lastCommentId) _lastCommentId = id;
      }
    }
    if (_comments.length > 80) {
      _comments.removeRange(0, _comments.length - 80);
    }
  }

  Future<void> _fetchLive() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'live/${widget.liveId}',
        query: {if (_lastCommentId > 0) 'since_id': '$_lastCommentId'},
      );
      if (!mounted || _disposed) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh == null) {
        if (_live == null) setState(() => _liveLoadFailed = true);
        return;
      }
      final wasReady = _videoReady;
      setState(() {
        _liveLoadFailed = false;
        _applyLive(fresh, trackEvents: true);
      });
      unawaited(_syncJoinState());
      final isLive = '${fresh['status']}' == 'live';
      if (isLive && !wasReady && _guestRoom?.hostVideo == null) {
        _videoRetry?.cancel();
        _videoRetry = Timer(const Duration(seconds: 5), () {
          if (!_disposed &&
              mounted &&
              '${_live?['status']}' == 'live' &&
              _guestRoom?.hostVideo == null) {
            _ensureVideo();
          }
        });
      }
      if (!isLive) {
        _poll?.cancel();
        _videoRetry?.cancel();
        if (_pc != null || _videoReady || _videoLoading) {
          _videoReady = false;
          _videoLoading = false;
          final pc = _pc;
          _pc = null;
          if (pc != null) {
            unawaited(() async {
              try {
                await pc.close();
              } catch (_) {}
              try {
                await pc.dispose();
              } catch (_) {}
            }());
          }
          try {
            _remoteRenderer.srcObject = null;
          } catch (_) {}
          if (mounted) setState(() {});
        }
      }
    } catch (_) {
      // The next poll retries; surface a clear state when the first load fails.
      if (mounted && !_disposed && _live == null && !_liveLoadFailed) {
        setState(() => _liveLoadFailed = true);
      }
    }
  }

  void _retryLoad() {
    setState(() => _liveLoadFailed = false);
    _fetchLive();
  }

  void _scheduleRetry(RTCPeerConnection? pc) {
    if (_disposed || !mounted) return;
    if (pc != null && _pc != pc) return;
    _videoRetry?.cancel();
    _videoLoading = false;
    _videoReady = false;
    _videoFailed = true;
    _pc = null;
    if (pc != null) {
      unawaited(() async {
        try {
          await pc.close();
        } catch (_) {}
        try {
          await pc.dispose();
        } catch (_) {}
      }());
    }
    try {
      _remoteRenderer.srcObject = null;
    } catch (_) {}
    if (mounted) setState(() {});
    _videoRetry = Timer(const Duration(seconds: 3), () {
      if (!_disposed && mounted && '${_live?['status']}' == 'live') {
        _ensureVideo();
      }
    });
  }

  Future<void> _ensureVideo() async {
    if (_disposed || !mounted) return;
    if (_videoLoading || _videoReady || _pc != null) return;
    final live = _live;
    if (live == null || '${live['status']}' != 'live') return;
    _videoLoading = true;
    _videoRetry?.cancel();
    if (mounted) setState(() {});
    try {
      if (!_rendererReady) {
        await _remoteRenderer.initialize();
        _rendererReady = true;
      }
      final pc = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
        'iceServers': <Map<String, dynamic>>[],
      }, <String, dynamic>{});
      if (_disposed || !mounted) {
        unawaited(pc.close());
        return;
      }
      _pc = pc;
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      final gathering = Completer<void>();
      pc.onIceGatheringState = (state) {
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathering.isCompleted) {
          gathering.complete();
        }
      };
      pc.onTrack = (event) {
        if (_disposed || !mounted || _pc != pc) return;
        if (event.track.kind == 'video') {
          if (event.streams.isNotEmpty) {
            try {
              _remoteRenderer.srcObject = event.streams.first;
            } catch (_) {}
          }
          _videoRetry?.cancel();
          if (!_videoReady) {
            setState(() {
              _videoReady = true;
              _videoLoading = false;
              _videoFailed = false;
            });
          }
        }
      };
      pc.onConnectionState = (state) {
        if (_disposed || _pc != pc) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _scheduleRetry(pc);
        }
      };
      pc.onIceConnectionState = (state) {
        if (_disposed || _pc != pc) return;
        if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
          _scheduleRetry(pc);
        }
      };
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': true,
      });
      await pc.setLocalDescription(offer);
      try {
        await gathering.future.timeout(const Duration(seconds: 3));
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (_disposed || !mounted || _pc != pc) return;
      final local = await pc.getLocalDescription();
      final offerSdp = local?.sdp ?? offer.sdp ?? '';
      if (offerSdp.isEmpty) throw Exception('SDP offer kosong');
      final answer = await context
          .read<AuthStore>()
          .api
          .postSdp('live/${widget.liveId}/whep', offerSdp);
      if (_disposed || !mounted || _pc != pc) return;
      if (answer.trim().isEmpty) throw Exception('SDP answer kosong');
      await pc.setRemoteDescription(RTCSessionDescription(answer, 'answer'));
      _videoRetry?.cancel();
      _videoRetry = Timer(const Duration(seconds: 10), () {
        if (!_disposed && mounted && !_videoReady) _scheduleRetry(pc);
      });
    } catch (_) {
      if (_disposed || !mounted) return;
      _scheduleRetry(_pc);
    }
  }

  Future<void> _retryVideo() async {
    _videoRetry?.cancel();
    _videoLoading = false;
    _videoReady = false;
    _videoFailed = false;
    final pc = _pc;
    _pc = null;
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
      try {
        await pc.dispose();
      } catch (_) {}
    }
    try {
      _remoteRenderer.srcObject = null;
    } catch (_) {}
    if (mounted) setState(() {});
    if (!_disposed && mounted && '${_live?['status']}' == 'live') {
      _ensureVideo();
    }
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    _comment.clear();
    try {
      final data = await context.read<AuthStore>().api.post(
        'live/${widget.liveId}/comment',
        {'body': text},
      );
      if (!mounted) return;
      final row = data['comment'] is Map
          ? Map<String, dynamic>.from(data['comment'] as Map)
          : null;
      if (row != null) {
        final id = row['comment_id'];
        setState(() {
          if (id is int && _seenComments.add(id)) {
            _comments.add(row);
            if (id > _lastCommentId) _lastCommentId = id;
          }
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (_comment.text.isEmpty) {
        _comment.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      showErrorSnack(context, error);
    }
  }

  void _sendLike() {
    _heartController.addHeart();
    _likes.addLike();
  }

  Future<void> _shareLive() async {
    final live = _live;
    if (live == null) return;
    final title = '${live['title'] ?? ''}';
    final liveUrl = 'https://byderr.com/live/${widget.liveId}';
    final text = '${UiText.t(context, 'Tonton live {0} di ByDerr sekarang!', [
          title
        ])}\n$liveUrl';
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(FluentIcons.share),
              title: Text(UiText.t(sheetContext, 'Bagikan')),
              subtitle:
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              onPressed: () async {
                Navigator.of(sheetContext).pop();
                await Share.share(text, subject: title);
              },
            ),
            ListTile(
              leading: const Icon(FluentIcons.link),
              title: Text(UiText.t(sheetContext, 'Salin tautan')),
              onPressed: () async {
                Navigator.of(sheetContext).pop();
                await Clipboard.setData(ClipboardData(text: liveUrl));
                if (!mounted) return;
                showAppToast(context, UiText.t(context, 'Tautan disalin.'));
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _voucherList() {
    return (_live?['vouchers'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<int, Map<String, dynamic>> _activeFlashSales() {
    final out = <int, Map<String, dynamic>>{};
    final raw = _live?['flash_sales'];
    if (raw is! List) return out;
    for (final item in raw) {
      if (item is Map && item['active'] == true && item['service_id'] is int) {
        out[item['service_id'] as int] = Map<String, dynamic>.from(item);
      }
    }
    return out;
  }

  Map<String, dynamic>? _flashFor(Map<String, dynamic>? product) {
    if (product == null) return null;
    final serviceId = product['service_id'];
    if (serviceId is! int) return null;
    return _activeFlashSales()[serviceId];
  }

  Future<Map<String, dynamic>?> _claimVoucher(
    Map<String, dynamic> voucher,
  ) async {
    final voucherId = voucher['voucher_id'];
    if (voucherId is! int) return null;
    try {
      final data = await context.read<AuthStore>().api.post(
        'live/${widget.liveId}/voucher/$voucherId/claim',
        const {},
      );
      if (!mounted) return null;
      final fresh = data['voucher'] is Map
          ? Map<String, dynamic>.from(data['voucher'] as Map)
          : null;
      if (fresh != null) {
        setState(() {
          final list = _voucherList();
          final index = list.indexWhere(
            (item) => item['voucher_id'] == voucherId,
          );
          if (index >= 0) {
            list[index] = fresh;
          } else {
            list.add(fresh);
          }
          _live = {...?_live, 'vouchers': list};
        });
      }
      showAppToast(context, UiText.t(context, 'Voucher berhasil diklaim.'));
      return fresh;
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return null;
    }
  }

  Future<void> _showVoucherSheet() async {
    final vouchers = _voucherList()
        .where((item) => item['active'] == true || item['claimed'] == true)
        .toList();
    if (vouchers.isEmpty) return;
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => LiveVoucherClaimSheet(
        vouchers: vouchers,
        currency: '${_live?['currency'] ?? 'IDR'}',
        onClaim: _claimVoucher,
      ),
    );
  }

  Widget _voucherControl() {
    if (_isPersonalHost) return const SizedBox.shrink();
    final vouchers = _voucherList()
        .where((item) => item['active'] == true || item['claimed'] == true)
        .toList();
    if (vouchers.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Button(
        onPressed: _showVoucherSheet,
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.55),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  FluentIcons.ticket,
                  size: 16,
                  color: context.sekitar.warning,
                ),
                const SizedBox(width: 5),
                Text(
                  '${UiText.t(context, 'Voucher')} (${vouchers.length})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  FluentIcons.chevron_right,
                  size: 17,
                  color: Color(0xB3FFFFFF),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openHostCatalog() async {
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final accountId = host['account_id'];
    if (accountId is! int) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessCatalogScreen(
          accountId: accountId,
          initialName: host['display_name'] as String?,
          liveId: widget.liveId,
          flashSales: _activeFlashSales(),
        ),
      ),
    );
    if (mounted) _fetchLive();
  }

  Future<void> _openProduct(Map<String, dynamic> product) => _openHostCatalog();

  Widget _videoStage({required bool glass}) {
    final hostTrack = _guestRoom?.hostVideo;
    if (hostTrack != null) {
      final mirrorMode = VideoViewMirrorMode.off;
      final cover = RepaintBoundary(
        child: VideoTrackRenderer(
          hostTrack,
          fit: VideoViewFit.cover,
          mirrorMode: mirrorMode,
        ),
      );
      final contain = RepaintBoundary(
        child: VideoTrackRenderer(
          hostTrack,
          fit: VideoViewFit.contain,
          mirrorMode: mirrorMode,
        ),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ClipRect(
              child: Transform.scale(
                scale: 1.15,
                child: Opacity(opacity: 0.4, child: cover),
              ),
            ),
          ),
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
          ),
          Positioned.fill(child: contain),
        ],
      );
    }
    if (!_videoReady || !_rendererReady) {
      final failed = _videoFailed && !_videoLoading;
      final retrying = _videoFailed && _videoLoading;
      final message = failed
          ? UiText.t(context, 'Siaran terputus')
          : retrying
              ? UiText.t(context, 'Menyambung ulang…')
              : UiText.t(context, 'Menghubungkan siaran…');
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (failed)
              const Icon(FluentIcons.plug_disconnected,
                  color: Color(0xB3FFFFFF), size: 32)
            else
              const SizedBox(
                width: 28,
                height: 28,
                child: ProgressRing(
                  activeColor: Colors.white,
                  strokeWidth: 2.5,
                ),
              ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (failed) ...[
              const SizedBox(height: 6),
              Button(
                onPressed: _retryVideo,
                style: ButtonStyle(
                  foregroundColor: const WidgetStatePropertyAll(Colors.white),
                  backgroundColor:
                      const WidgetStatePropertyAll(Colors.transparent),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 17),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Coba lagi')),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }
    // Lightweight mirror fill: draw the same video texture behind the
    // contained frame (dimmed) without GPU blur or a second decoder. The blur
    // version doubled GPU work and could blank 720p streams on low-end phones.
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ClipRect(
            child: Transform.scale(
              scale: 1.15,
              child: Opacity(
                opacity: 0.4,
                child: RTCVideoView(
                  _remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: RTCVideoView(
              _remoteRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
            ),
          ),
        ),
      ],
    );
  }

  Widget _pinnedCard() {
    if (_isPersonalHost) return const SizedBox.shrink();
    final live = _live;
    final pinned = live?['pinned_product'] is Map
        ? Map<String, dynamic>.from(live!['pinned_product'] as Map)
        : null;
    if (pinned == null) {
      final products = live?['products'];
      if (products is! List || products.isEmpty) {
        return const SizedBox.shrink();
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Button(
            onPressed: _openHostCatalog,
            style: const ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(Colors.transparent),
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder()),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(FluentIcons.shop,
                        size: 19, color: LiveScheme(context).primary),
                    const SizedBox(width: 7),
                    Text(
                      UiText.t(context, 'Lihat katalog'),
                      style: const TextStyle(
                        color: Color(0xDE000000),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(FluentIcons.chevron_right, color: Color(0x8A000000)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return LivePinnedProductCard(
      product: pinned,
      label: UiText.t(context, 'Produk disematkan'),
      flashSale: _flashFor(pinned),
      onTap: () => _openProduct(pinned),
      trailing: const Icon(FluentIcons.chevron_right, color: Color(0x8A000000)),
    );
  }

  Widget _commentArea() {
    if (_live?['comments_enabled'] == false) {
      return Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                UiText.t(context, 'Komentar dimatikan.'),
                style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _likeButton(),
        ],
      );
    }
    return _commentInput();
  }

  Widget _commentInput() {
    return Row(
      children: [
        Expanded(
          child: TextBox(
            controller: _comment,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendComment(),
            placeholder: UiText.t(context, 'Tulis komentar…'),
            placeholderStyle: const TextStyle(
              color: Color(0xB3FFFFFF),
              fontSize: 13.5,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: WidgetStatePropertyAll(
              BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.transparent),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Tooltip(
          message: UiText.t(context, 'Kirim komentar'),
          child: IconButton(
            onPressed: _sendComment,
            icon: const Icon(FluentIcons.send, color: Colors.white),
          ),
        ),
        const SizedBox(width: 4),
        _likeButton(),
      ],
    );
  }

  Widget _likeButton() {
    return LiveLikeButton(
      count: _likeCount,
      onTap: _sendLike,
      size: 44,
      showCount: false,
    );
  }

  Widget _viewerHeader({bool showBack = true, bool showMeta = true}) {
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final title = '${live?['title'] ?? ''}';
    return Row(
      children: [
        if (showBack)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 4, 0),
            child: Tooltip(
              message: UiText.t(context, 'Kembali'),
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(FluentIcons.back, color: Colors.white),
              ),
            ),
          ),
        LiveAvatar(host: host, radius: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${host['display_name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  shadows: [Shadow(color: Color(0x8A000000), blurRadius: 4)],
                ),
              ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.86),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  shadows: const [Shadow(color: Color(0x8A000000), blurRadius: 4)],
                ),
              ),
            ],
          ),
        ),
        if (showMeta) ...[
          const LiveBadge(compact: true),
          const SizedBox(width: 6),
          Semantics(
            container: true,
            label: liveViewerLabel(context, _viewerCount),
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.view,
                      size: 13, color: Colors.white),
                  const SizedBox(width: 3),
                  Text(
                    '$_viewerCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_liveStartedAt() != null) ...[
                    const SizedBox(width: 5),
                    Container(
                      width: 1,
                      height: 11,
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                    const SizedBox(width: 5),
                    LiveDurationText(
                      startedAt: _liveStartedAt(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 2),
        ],
        const SizedBox(width: 2),
        Tooltip(
          message: UiText.t(context, 'Bagikan'),
          child: IconButton(
            onPressed: _shareLive,
            icon: const Icon(FluentIcons.share, color: Colors.white, size: 21),
          ),
        ),
      ],
    );
  }

  Widget _liveEndedView({required bool showIcon}) {
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final canCatalog = host['account_id'] is int && !_isPersonalHost;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            const Icon(FluentIcons.video, color: Color(0x8AFFFFFF), size: 46),
            const SizedBox(height: 10),
          ],
          Text(
            UiText.t(context, 'Live berakhir'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (canCatalog) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _openHostCatalog,
              style: ButtonStyle(
                foregroundColor: const WidgetStatePropertyAll(Colors.white),
                backgroundColor:
                    const WidgetStatePropertyAll(Colors.transparent),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.shop, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Lihat katalog')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _viewerStage(BuildContext context, {required bool glass}) {
    final hostView = _videoStage(glass: glass);
    final guests = _guests;
    final room = _guestRoom;
    if (guests.isEmpty || room == null) return hostView;
    final host = _live?['host'] is Map
        ? Map<String, dynamic>.from(_live!['host'] as Map)
        : const <String, dynamic>{};
    final joined = '${_myJoin?['status'] ?? ''}' == 'live';
    final myId = _myJoin?['guest_id'];
    return LiveMeetingLayout(
      room: room,
      hostView: hostView,
      hostName: '${host['display_name'] ?? ''}',
      guests: guests,
      spacing: 3,
      localGuestId: joined && myId is int ? myId : null,
      showLocal: joined,
    );
  }

  Widget _buildPhone(BuildContext context) {
    final live = _live;
    final status = '${live?['status'] ?? 'live'}';
    final mediaPad = MediaQuery.paddingOf(context);
    final topPad = mediaPad.top;
    return Stack(
      fit: StackFit.expand,
      children: [
        status == 'live'
            ? _viewerStage(context, glass: false)
            : _liveEndedView(showIcon: true),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              4 + mediaPad.left,
              topPad + 4,
              4 + mediaPad.right,
              12,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.78),
                  Colors.black.withValues(alpha: 0.38),
                  Colors.transparent,
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
            child: _viewerHeader(),
          ),
        ),
        if (status == 'live') ...[
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                12 + mediaPad.left,
                18,
                12 + mediaPad.right,
                10,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.86),
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _voucherControl(),
                    _pinnedCard(),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 125),
                      child: LiveCommentList(
                        comments: _comments,
                        recentOrders: _recentOrders,
                        joinedCounts: _joinedCounts,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _commentArea(),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 10 + mediaPad.left,
            top: topPad + 70,
            child: _joinBar(context),
          ),
        ],
        Positioned.fill(
          child: LiveLikeOverlay(
            controller: _heartController,
            startBottom: 40,
            startRight: 34,
          ),
        ),
      ],
    );
  }

  Widget _buildTablet(BuildContext context) {
    final live = _live;
    final status = '${live?['status'] ?? 'live'}';
    final mediaPad = MediaQuery.paddingOf(context);
    final topPad = mediaPad.top;
    final sideWidth = MediaQuery.sizeOf(context).width >= 1100 ? 400.0 : 360.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        Row(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  status == 'live'
                      ? _viewerStage(context, glass: true)
                      : _liveEndedView(showIcon: false),
                  Positioned(
                    left: 12 + mediaPad.left,
                    top: topPad + 10,
                    child: Row(
                      children: [
                        const LiveBadge(compact: true),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.42),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(FluentIcons.timer,
                                  size: 13, color: Color(0xB3FFFFFF)),
                              const SizedBox(width: 3),
                              LiveDurationText(
                                startedAt: _liveStartedAt(),
                                alwaysHours: true,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 12 + mediaPad.left,
                    top: topPad + 48,
                    child: _joinBar(context),
                  ),
                ],
              ),
            ),
            Container(
              width: sideWidth,
              decoration: BoxDecoration(
                color: Color(0xFF0B0D12),
                border: Border(
                  left: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              child: SafeArea(
                left: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                      child: _viewerHeader(showMeta: false),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                      child: Row(
                        children: [
                          Text(
                            liveViewerLabel(context, _viewerCount),
                            style: const TextStyle(
                              color: Color(0xB3FFFFFF),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          if (!_isPersonalHost && _orderCount > 0)
                            Text(
                              '${UiText.t(context, 'Order')} $_orderCount',
                              style: const TextStyle(
                                color: Color(0xB3FFFFFF),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (status == 'live')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _voucherControl(),
                            const SizedBox(height: 4),
                            _pinnedCard(),
                          ],
                        ),
                      ),
                    const Divider(style: DividerThemeData(thickness: 1, verticalMargin: EdgeInsets.symmetric(vertical: 5), decoration: BoxDecoration(color: Color(0x1FFFFFFF)))),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                        child: LiveCommentList(
                          comments: _comments,
                          recentOrders: _recentOrders,
                          joinedCounts: _joinedCounts,
                          expanded: true,
                          padding: const EdgeInsets.only(bottom: 4),
                        ),
                      ),
                    ),
                    if (status == 'live')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        child: _commentArea(),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned.fill(
          child: LiveLikeOverlay(
            controller: _heartController,
            startBottom: 40,
            startRight: 34,
          ),
        ),
      ],
    );
  }

  DateTime? _liveStartedAt() {
    final raw = '${_live?['started_at'] ?? ''}';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  Widget _liveErrorView(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Stack(
        children: [
          Positioned(
            left: 8,
            top: topPad + 4,
            child: Tooltip(
              message: UiText.t(context, 'Kembali'),
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(FluentIcons.back, color: Colors.white),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.plug_disconnected,
                      color: Color(0x99FFFFFF), size: 42),
                  const SizedBox(height: 12),
                  Text(
                    UiText.t(context, 'Gagal memuat live'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: _retryLoad,
                    style: ButtonStyle(
                      foregroundColor:
                          const WidgetStatePropertyAll(Colors.white),
                      backgroundColor:
                          const WidgetStatePropertyAll(Colors.transparent),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.refresh, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Coba lagi')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
  }

  @override
  Widget build(BuildContext context) {
    if (_live == null && _liveLoadFailed) {
      return AppScaffold(
        backgroundColor: Colors.black,
        body: _liveErrorView(context),
      );
    }
    final size = MediaQuery.sizeOf(context);
    final tabletLandscape = size.width >= 840 && size.width > size.height;
    return AppScaffold(
      backgroundColor: Colors.black,
      body: tabletLandscape ? _buildTablet(context) : _buildPhone(context),
    );
  }
}
