import 'dart:async';

import 'package:apivideo_live_stream/apivideo_live_stream.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'live_widgets.dart';

class LiveHostScreen extends StatefulWidget {
  const LiveHostScreen({super.key, required this.account});

  final Map<String, dynamic> account;

  @override
  State<LiveHostScreen> createState() => _LiveHostScreenState();
}

class _LiveHostScreenState extends State<LiveHostScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _comment = TextEditingController();
  final Set<int> _selected = <int>{};
  List<Map<String, dynamic>> _services = [];
  bool _loadingServices = true;
  bool _starting = false;

  Map<String, dynamic>? _live;
  ApiVideoLiveStreamController? _controller;
  bool _cameraReady = false;
  bool _muted = false;
  String? _streamError;

  Timer? _poll;
  int _lastCommentId = 0;
  final List<Map<String, dynamic>> _comments = [];
  List<Map<String, dynamic>> _products = [];
  Map<String, dynamic>? _pinned;
  int _viewerCount = 0;

  int get _accountId => widget.account['account_id'] as int;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  @override
  void dispose() {
    _poll?.cancel();
    final controller = _controller;
    if (controller != null) {
      controller.stopStreaming();
      controller.dispose();
    }
    _title.dispose();
    _description.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/$_accountId/services',
            query: {'include_inactive': '1'},
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((item) =>
                  item['is_active'] != false && '${item['kind']}' != 'ride')
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _services = rows;
        _selected
          ..clear()
          ..addAll(rows.map((item) => item['service_id'] as int));
        _loadingServices = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingServices = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _startLive() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Judul live'));
      return;
    }
    if (_selected.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Pilih minimal satu produk.'));
      return;
    }
    final statuses =
        await [Permission.camera, Permission.microphone].request();
    if (!mounted) return;
    if (statuses[Permission.camera] != PermissionStatus.granted ||
        statuses[Permission.microphone] != PermissionStatus.granted) {
      showErrorSnack(context, UiText.t(context, 'Kamera tidak dapat dimulai'));
      return;
    }
    setState(() => _starting = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'live',
        {
          'title': title,
          'description': _description.text.trim(),
          'service_ids': _selected.toList(),
        },
        _accountId.toString(),
      );
      if (!mounted) return;
      final live = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (live == null) throw Exception('Live gagal dibuat.');
      setState(() {
        _live = live;
        _products = (live['products'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _pinned = live['pinned_product'] is Map
            ? Map<String, dynamic>.from(live['pinned_product'] as Map)
            : (_products.isNotEmpty ? _products.first : null);
        _viewerCount = (live['viewer_count'] as num?)?.toInt() ?? 0;
        _seriesReset();
      });
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollLive());
      await _initCamera(live);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _seriesReset() {
    _comments.clear();
    _lastCommentId = 0;
  }

  Future<void> _initCamera(Map<String, dynamic> live) async {
    final controller = ApiVideoLiveStreamController(
      initialAudioConfig: AudioConfig(),
      initialVideoConfig: VideoConfig.withDefaultBitrate(
        resolution: Resolution.RESOLUTION_720,
        fps: 30,
      ),
      initialCameraPosition: CameraPosition.front,
      onConnectionSuccess: () {},
      onConnectionFailed: (error) {
        if (mounted) setState(() => _streamError = error);
      },
      onDisconnection: () {},
      onError: (error) {
        if (mounted) setState(() => _streamError = error.toString());
      },
    );
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() => _cameraReady = true);
      final streamKey = '${live['stream_key'] ?? ''}';
      final rtmpUrl = '${live['rtmp_url'] ?? ''}';
      if (streamKey.isEmpty || rtmpUrl.isEmpty) {
        throw Exception('Konfigurasi server live belum lengkap.');
      }
      await controller.startStreaming(streamKey: streamKey, url: rtmpUrl);
    } catch (error) {
      if (mounted) {
        setState(() => _streamError = '$error');
        showErrorSnack(context, error);
      }
    }
  }

  Future<void> _pollLive() async {
    final live = _live;
    if (live == null) return;
    final id = live['live_id'];
    if (id is! int) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'live/$id',
            query: {if (_lastCommentId > 0) 'since_id': '$_lastCommentId'},
          );
      if (!mounted) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh == null) return;
      final incoming = (fresh['comments'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      for (final item in incoming) {
        final commentId = item['comment_id'];
        if (commentId is int && !_comments.any((c) => c['comment_id'] == commentId)) {
          _comments.add(item);
          if (commentId > _lastCommentId) _lastCommentId = commentId;
        }
      }
      setState(() {
        _live = fresh;
        _products = (fresh['products'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _pinned = fresh['pinned_product'] is Map
            ? Map<String, dynamic>.from(fresh['pinned_product'] as Map)
            : _pinned;
        _viewerCount = (fresh['viewer_count'] as num?)?.toInt() ?? 0;
      });
      if ('${fresh['status']}' != 'live') await _finishInternal();
    } catch (_) {
      // Keep streaming; the next poll retries.
    }
  }

  Future<void> _sendComment() async {
    final live = _live;
    final id = live?['live_id'];
    if (id is! int) return;
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    _comment.clear();
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/comment',
            {'body': text},
            _accountId.toString(),
          );
      if (!mounted) return;
      final row = data['comment'] is Map
          ? Map<String, dynamic>.from(data['comment'] as Map)
          : null;
      if (row != null) {
        final cid = row['comment_id'];
        setState(() {
          if (!_comments.any((c) => c['comment_id'] == cid)) {
            _comments.add(row);
          }
          if (cid is int && cid > _lastCommentId) _lastCommentId = cid;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _pinProduct(Map<String, dynamic> product) async {
    final live = _live;
    final id = live?['live_id'];
    final serviceId = product['service_id'];
    if (id is! int || serviceId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/pin',
            {'service_id': serviceId},
            _accountId.toString(),
          );
      if (!mounted) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh != null) {
        setState(() {
          _live = fresh;
          _products = (fresh['products'] as List? ?? const [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          _pinned = fresh['pinned_product'] is Map
              ? Map<String, dynamic>.from(fresh['pinned_product'] as Map)
              : product;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.toggleMute();
      final muted = await controller.isMuted;
      if (mounted) setState(() => _muted = muted);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.switchCamera();
    } catch (_) {}
  }

  Future<void> _finishInternal() async {
    _poll?.cancel();
    _poll = null;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        await controller.stopStreaming();
        await controller.dispose();
      } catch (_) {}
    }
  }

  Future<void> _endLive() async {
    final live = _live;
    final id = live?['live_id'];
    if (id is! int) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Akhiri live?')),
        content: Text(
          UiText.t(dialogContext, 'Siaran akan berhenti untuk semua penonton.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya, akhiri')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
            'live/$id/end',
            const {},
            _accountId.toString(),
          );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    await _finishInternal();
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget _setupBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = '${widget.account['display_name'] ?? ''}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Row(
          children: [
            LiveAvatar(host: widget.account, radius: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    UiText.t(context, 'Siaran langsung'),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          maxLength: 150,
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Judul live'),
            prefixIcon: const Icon(Icons.title),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _description,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Deskripsi (opsional)'),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          UiText.t(context, 'Pilih produk untuk live'),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        if (_loadingServices)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_services.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              UiText.t(context, 'Belum ada produk aktif'),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < _services.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  CheckboxListTile(
                    dense: true,
                    value: _selected.contains(_services[i]['service_id']),
                    title: Text(
                      '${_services[i]['name'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      formatMoney(
                        '${_services[i]['currency'] ?? 'IDR'}',
                        (_services[i]['discount_price'] as num?) ??
                            (_services[i]['price'] as num? ?? 0),
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    onChanged: (checked) {
                      final id = _services[i]['service_id'] as int;
                      setState(() {
                        if (checked == true) {
                          _selected.add(id);
                        } else {
                          _selected.remove(id);
                        }
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _starting ? null : _startLive,
          icon: _starting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.videocam_outlined),
          label: Text(UiText.t(context, 'Mulai siaran')),
        ),
      ],
    );
  }

  Widget _broadcastBody(BuildContext context) {
    final live = _live!;
    final scheme = Theme.of(context).colorScheme;
    final title = '${live['title'] ?? ''}';
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraReady && _controller != null)
            Center(
              child: ApiVideoCameraPreview(
                controller: _controller!,
                fit: BoxFit.cover,
              ),
            )
          else
            const Center(child: CircularProgressIndicator()),
          if (_streamError != null)
            Positioned(
              left: 16,
              right: 16,
              top: MediaQuery.paddingOf(context).top + 64,
              child: Material(
                color: const Color(0xFFB91C1C),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    _streamError!,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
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
                      onPressed: _endLive,
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    const LiveBadge(),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.remove_red_eye_outlined,
                                  size: 13, color: Colors.white70),
                              const SizedBox(width: 4),
                              Text(
                                liveViewerLabel(context, _viewerCount),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: UiText.t(context, 'Ganti kamera'),
                      onPressed: _switchCamera,
                      icon: const Icon(Icons.cameraswitch, color: Colors.white),
                    ),
                    IconButton(
                      tooltip: UiText.t(
                        context,
                        _muted ? 'Aktifkan mic' : 'Bisu mic',
                      ),
                      onPressed: _toggleMute,
                      icon: Icon(
                        _muted ? Icons.mic_off : Icons.mic,
                        color: _muted ? const Color(0xFFFCA5A5) : Colors.white,
                      ),
                    ),
                    TextButton(
                      onPressed: _endLive,
                      child: const Text(
                        'LIVE',
                        style: TextStyle(
                          color: Color(0xFFFECACA),
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.82),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_comments.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 110),
                        child: ListView.builder(
                          shrinkWrap: true,
                          reverse: true,
                          itemCount: _comments.length > 20 ? 20 : _comments.length,
                          itemBuilder: (context, index) {
                            final c = _comments[_comments.length - 1 - index];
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
                                    Shadow(color: Colors.black54, blurRadius: 3),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (_products.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 42,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _products.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (context, index) {
                            final p = _products[index];
                            final selected = _pinned?['service_id'] == p['service_id'];
                            return ActionChip(
                              backgroundColor: selected
                                  ? scheme.primary
                                  : Colors.white.withValues(alpha: 0.92),
                              label: Text(
                                '${p['name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? scheme.onPrimary
                                      : Colors.black87,
                                ),
                              ),
                              avatar: Icon(
                                selected ? Icons.push_pin : Icons.push_pin_outlined,
                                size: 14,
                                color: selected
                                    ? scheme.onPrimary
                                    : Colors.black54,
                              ),
                              onPressed: () => _pinProduct(p),
                            );
                          },
                        ),
                      ),
                    ],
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
                              hintStyle: const TextStyle(color: Colors.white60),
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

  @override
  Widget build(BuildContext context) {
    final live = _live;
    return Scaffold(
      backgroundColor: live == null ? null : Colors.black,
      appBar: live == null
          ? AppBar(
              title: Text(UiText.t(context, 'Mulai Live')),
            )
          : null,
      body: live == null ? _setupBody(context) : _broadcastBody(context),
    );
  }
}
