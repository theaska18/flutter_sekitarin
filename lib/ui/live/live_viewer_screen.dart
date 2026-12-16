import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../services/screen_awake.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../orders/business_catalog_screen.dart';
import 'live_widgets.dart';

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
  bool _liking = false;
  double _heartScale = 1.0;
  int _viewerCount = 0;
  int _orderCount = 0;
  final TextEditingController _comment = TextEditingController();
  final Set<int> _seenComments = <int>{};
  final String _awakeTag = 'live_viewer_${identityHashCode(Object())}';

  @override
  void initState() {
    super.initState();
    unawaited(ScreenAwake.acquire(_awakeTag));
    if (widget.initialLive != null) {
      _applyLive(Map<String, dynamic>.from(widget.initialLive!));
    }
    _fetchLive();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _fetchLive());
  }

  @override
  void dispose() {
    _disposed = true;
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
    _likeCount = (fresh['like_count'] as num?)?.toInt() ?? _likeCount;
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
      final isLive = '${fresh['status']}' == 'live';
      if (isLive && !wasReady) _ensureVideo();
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

  Future<void> _sendLike() async {
    if (_liking) return;
    _liking = true;
    final before = _likeCount;
    setState(() {
      _likeCount = before + 1;
      _heartScale = 1.35;
    });
    Future<void>.delayed(const Duration(milliseconds: 160), () {
      if (mounted) setState(() => _heartScale = 1.0);
    });
    try {
      final data = await context.read<AuthStore>().api.post(
        'live/${widget.liveId}/like',
        const {},
      );
      if (!mounted) return;
      if (data['like_count'] is num) {
        setState(() => _likeCount = (data['like_count'] as num).toInt());
      }
    } catch (error) {
      if (mounted) {
        setState(() => _likeCount = before);
        showErrorSnack(context, error);
      }
    } finally {
      _liking = false;
    }
  }

  Future<void> _shareLive() async {
    final live = _live;
    if (live == null) return;
    final title = '${live['title'] ?? ''}';
    final liveUrl = 'https://byderr.com/live/${widget.liveId}';
    final text = '${UiText.t(context, 'Tonton live {0} di ByDerr sekarang!', [
          title
        ])}\n$liveUrl';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(UiText.t(sheetContext, 'Bagikan')),
              subtitle:
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await Share.share(text, subject: title);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_outlined),
              title: Text(UiText.t(sheetContext, 'Salin tautan')),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await Clipboard.setData(ClipboardData(text: liveUrl));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(UiText.t(context, 'Tautan disalin.')),
                  ),
                );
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
      final messenger = ScaffoldMessenger.of(context);
      final message = UiText.t(context, 'Voucher berhasil diklaim.');
      messenger.showSnackBar(SnackBar(content: Text(message)));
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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveVoucherClaimSheet(
        vouchers: vouchers,
        currency: '${_live?['currency'] ?? 'IDR'}',
        onClaim: _claimVoucher,
      ),
    );
  }

  Widget _voucherControl() {
    final vouchers = _voucherList()
        .where((item) => item['active'] == true || item['claimed'] == true)
        .toList();
    if (vouchers.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _showVoucherSheet,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.confirmation_number_outlined,
                    size: 16,
                    color: Color(0xFFFBBF24),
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
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: Colors.white70,
                  ),
                ],
              ),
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
      MaterialPageRoute<void>(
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
              const Icon(Icons.wifi_off_rounded,
                  color: Colors.white70, size: 32)
            else
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  color: Colors.white,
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
              TextButton.icon(
                onPressed: _retryVideo,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(UiText.t(context, 'Coba lagi')),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
              ),
            ],
          ],
        ),
      );
    }
    final foreground = RTCVideoView(
      _remoteRenderer,
      objectFit: glass
          ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain
          : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
    );
    if (!glass) return LiveVideoStage(foreground: foreground);
    return LiveVideoStage(
      blurred: true,
      foreground: foreground,
      background: RTCVideoView(
        _remoteRenderer,
        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
      ),
    );
  }

  Widget _pinnedCard() {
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
        child: Material(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _openHostCatalog,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.storefront_outlined,
                        size: 19, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 7),
                    Text(
                      UiText.t(context, 'Lihat katalog'),
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right, color: Colors.black54),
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
      trailing: const Icon(Icons.chevron_right, color: Colors.black54),
    );
  }

  Widget _commentArea() {
    if (_live?['comments_enabled'] == false) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            UiText.t(context, 'Komentar dimatikan.'),
            style: const TextStyle(color: Colors.white60, fontSize: 11.5),
          ),
        ),
      );
    }
    return _commentInput();
  }

  Widget _commentInput() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _comment,
            style: const TextStyle(color: Colors.white),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendComment(),
            decoration: InputDecoration(
              hintText: UiText.t(context, 'Tulis komentar…'),
              hintStyle: const TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
              ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.16),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: UiText.t(context, 'Kirim komentar'),
          onPressed: _sendComment,
          icon: const Icon(Icons.send, color: Colors.white),
        ),
      ],
    );
  }

  Widget _likeButton({bool compact = false}) {
    final heart = AnimatedScale(
      scale: _heartScale,
      duration: const Duration(milliseconds: 120),
      child: Icon(
        Icons.favorite,
        color: const Color(0xFFFB7185),
        size: compact ? 24 : 26,
      ),
    );
    if (compact) {
      final likeLabel = '${UiText.t(context, 'Suka')} · $_likeCount';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: likeLabel,
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: likeLabel,
              excludeSemantics: true,
              child: Material(
                color: Colors.black.withValues(alpha: 0.55),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _sendLike,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(child: heart),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$_likeCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      );
    }
    return OutlinedButton.icon(
      onPressed: _sendLike,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 36),
      ),
      icon: heart,
      label: Text(
        '${UiText.t(context, 'Suka')} · $_likeCount',
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _viewerHeader({bool showBack = true, bool showMeta = true}) {
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final title = '${live?['title'] ?? ''}';
    const iconButtonConstraints =
        BoxConstraints.tightFor(width: 44, height: 44);
    return Row(
      children: [
        if (showBack)
          IconButton(
            tooltip: UiText.t(context, 'Kembali'),
            constraints: iconButtonConstraints,
            padding: EdgeInsets.zero,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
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
                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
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
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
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
                  const Icon(Icons.remove_red_eye_outlined,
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
        IconButton(
          tooltip: UiText.t(context, 'Bagikan'),
          constraints: iconButtonConstraints,
          padding: EdgeInsets.zero,
          onPressed: _shareLive,
          icon: const Icon(Icons.share_outlined, color: Colors.white, size: 21),
        ),
      ],
    );
  }

  Widget _liveEndedView({required bool showIcon}) {
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final canCatalog = host['account_id'] is int;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            const Icon(Icons.live_tv_outlined, color: Colors.white54, size: 46),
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
            OutlinedButton.icon(
              onPressed: _openHostCatalog,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                minimumSize: const Size(0, 44),
              ),
              icon: const Icon(Icons.storefront_outlined, size: 18),
              label: Text(UiText.t(context, 'Lihat katalog')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhone(BuildContext context) {
    final live = _live;
    final status = '${live?['status'] ?? 'live'}';
    final topPad = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        status == 'live'
            ? _videoStage(glass: false)
            : _liveEndedView(showIcon: true),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(4, topPad + 4, 4, 12),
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
            right: 10,
            top: topPad + 112,
            child: _likeButton(compact: true),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 10),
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
        ],
      ],
    );
  }

  Widget _buildTablet(BuildContext context) {
    final live = _live;
    final status = '${live?['status'] ?? 'live'}';
    final topPad = MediaQuery.paddingOf(context).top;
    final sideWidth = MediaQuery.sizeOf(context).width >= 1100 ? 400.0 : 360.0;
    return Row(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              status == 'live'
                  ? _videoStage(glass: true)
                  : _liveEndedView(showIcon: false),
              Positioned(
                left: 12,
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
                          const Icon(Icons.timer_outlined,
                              size: 13, color: Colors.white70),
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
            ],
          ),
        ),
        Container(
          width: sideWidth,
          decoration: BoxDecoration(
            color: const Color(0xFF0B0D12),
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
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (_orderCount > 0)
                        Text(
                          '${UiText.t(context, 'Order')} $_orderCount',
                          style: const TextStyle(
                            color: Colors.white70,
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
                const Divider(color: Colors.white12, height: 10),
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
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _likeButton(),
                        ),
                        const SizedBox(height: 4),
                        _commentArea(),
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

  DateTime? _liveStartedAt() {
    final raw = '${_live?['started_at'] ?? ''}';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  Widget _liveErrorView(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return SafeArea(
      child: Stack(
        children: [
          Positioned(
            left: 4,
            top: topPad + 4,
            child: IconButton(
              tooltip: UiText.t(context, 'Kembali'),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off_rounded,
                      color: Colors.white60, size: 42),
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
                  OutlinedButton.icon(
                    onPressed: _retryLoad,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(UiText.t(context, 'Coba lagi')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_live == null && _liveLoadFailed) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _liveErrorView(context),
      );
    }
    final size = MediaQuery.sizeOf(context);
    final tabletLandscape = size.width >= 840 && size.width > size.height;
    return Scaffold(
      backgroundColor: Colors.black,
      body: tabletLandscape ? _buildTablet(context) : _buildPhone(context),
    );
  }
}
