import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/ui_text.dart';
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
  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _videoLoading = false;
  Timer? _poll;
  Timer? _videoRetry;
  int _lastCommentId = 0;
  final List<Map<String, dynamic>> _comments = [];
  final TextEditingController _comment = TextEditingController();
  final Set<int> _seenComments = <int>{};

  @override
  void initState() {
    super.initState();
    if (widget.initialLive != null) {
      _applyLive(Map<String, dynamic>.from(widget.initialLive!));
    }
    _fetchLive();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _fetchLive());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _videoRetry?.cancel();
    _video?.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _applyLive(Map<String, dynamic> fresh, {bool replace = false}) {
    _live = fresh;
    final incoming = (fresh['comments'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (replace) {
      _comments.clear();
      _seenComments.clear();
      _lastCommentId = 0;
    }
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
      if (!mounted) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh == null) return;
      final wasReady = _videoReady;
      setState(() => _applyLive(fresh));
      if ('${fresh['status']}' == 'live' && !wasReady) _ensureVideo();
      if ('${fresh['status']}' != 'live') {
        _poll?.cancel();
        _videoRetry?.cancel();
        await _video?.pause();
      }
    } catch (_) {
      // The next poll retries.
    }
  }

  Future<void> _ensureVideo() async {
    if (_videoLoading || _videoReady) return;
    final live = _live;
    final url = '${live?['hls_url'] ?? ''}';
    if (url.isEmpty) return;
    _videoLoading = true;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await controller.play();
      final old = _video;
      _video = controller;
      if (old != null) await old.dispose();
      setState(() {
        _videoReady = true;
        _videoLoading = false;
      });
      _videoRetry?.cancel();
    } catch (_) {
      _videoLoading = false;
      await controller.dispose();
      if (!mounted) return;
      _videoRetry?.cancel();
      _videoRetry = Timer(const Duration(seconds: 3), () {
        if (mounted && '${_live?['status']}' == 'live') _ensureVideo();
      });
    }
  }

  Future<void> _retryVideo() async {
    _videoReady = false;
    final old = _video;
    _video = null;
    if (old != null) await old.dispose();
    if (mounted) setState(() {});
    _ensureVideo();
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
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openProduct(Map<String, dynamic> product) async {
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
        ),
      ),
    );
    if (mounted) _fetchLive();
  }

  Widget _videoArea(BuildContext context) {
    final live = _live;
    final status = '${live?['status'] ?? 'live'}';
    if (status != 'live') {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.live_tv_outlined, color: Colors.white54, size: 46),
            const SizedBox(height: 10),
            Text(
              UiText.t(context, 'Live berakhir'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }
    final video = _video;
    if (_videoReady && video != null && video.value.isInitialized) {
      final size = video.value.size;
      return Center(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: size.width <= 0 ? 720 : size.width,
            height: size.height <= 0 ? 1280 : size.height,
            child: VideoPlayer(video),
          ),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
          ),
          const SizedBox(height: 12),
          Text(
            UiText.t(context, 'Menunggu siaran…'),
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _retryVideo,
            child: Text(
              UiText.t(context, 'Coba lagi'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final live = _live;
    final host = live?['host'] is Map
        ? Map<String, dynamic>.from(live!['host'] as Map)
        : <String, dynamic>{};
    final title = '${live?['title'] ?? ''}';
    final viewers = (live?['viewer_count'] as num?)?.toInt() ?? 0;
    final pinned = live?['pinned_product'] is Map
        ? Map<String, dynamic>.from(live!['pinned_product'] as Map)
        : null;
    final status = '${live?['status'] ?? 'live'}';
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _videoArea(context),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    LiveAvatar(host: host, radius: 17),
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
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const LiveBadge(compact: true),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.remove_red_eye_outlined,
                              size: 12, color: Colors.white),
                          const SizedBox(width: 3),
                          Text(
                            '$viewers',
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
            ),
          ),
          if (status == 'live')
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (pinned != null) ...[
                        Material(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _openProduct(pinned),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.shopping_bag_outlined,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          UiText.t(context, 'Produk disematkan'),
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: scheme.primary,
                                          ),
                                        ),
                                        Text(
                                          '${pinned['name'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        Text(
                                          '${formatMoney('${pinned['currency'] ?? 'IDR'}', (pinned['discount_price'] as num?) ?? (pinned['price'] as num? ?? 0))} · ${UiText.t(context, 'Ketuk untuk membeli')}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right,
                                      color: scheme.primary),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (_comments.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 120),
                          child: ListView.builder(
                            reverse: true,
                            shrinkWrap: true,
                            itemCount: _comments.length > 20
                                ? 20
                                : _comments.length,
                            itemBuilder: (context, index) {
                              final c =
                                  _comments[_comments.length - 1 - index];
                              final sender = c['sender'] is Map
                                  ? '${(c['sender'] as Map)['display_name'] ?? ''}'
                                  : '';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '$sender: ${c['body'] ?? ''}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    shadows: [
                                      Shadow(
                                          color: Colors.black54, blurRadius: 3),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _comment,
                              style: const TextStyle(color: Colors.white),
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendComment(),
                              decoration: InputDecoration(
                                hintText: UiText.t(context, 'Tulis komentar…'),
                                hintStyle:
                                    const TextStyle(color: Colors.white60),
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.16),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: UiText.t(context, 'Kirim komentar'),
                            onPressed: _sendComment,
                            icon: const Icon(Icons.send, color: Colors.white),
                          ),
                        ],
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
