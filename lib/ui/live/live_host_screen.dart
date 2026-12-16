import 'dart:async';

import 'package:apivideo_live_stream/apivideo_live_stream.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'live_widgets.dart';

class LiveHostScreen extends StatefulWidget {
  const LiveHostScreen({
    super.key,
    required this.account,
    this.initialLive,
  });

  final Map<String, dynamic> account;
  final Map<String, dynamic>? initialLive;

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
  bool _streamConnected = false;
  String? _streamError;
  bool _ending = false;
  DateTime? _scheduledAt;

  Timer? _poll;
  int _lastCommentId = 0;
  final List<Map<String, dynamic>> _comments = [];
  List<int> _joinedCounts = [];
  int _prevViewerCount = 0;
  List<Map<String, dynamic>> _products = [];
  Map<String, dynamic>? _pinned;
  int _viewerCount = 0;
  int _peakViewerCount = 0;
  int _likeCount = 0;
  int _orderCount = 0;
  num _gmv = 0;
  String _currency = 'IDR';
  List<Map<String, dynamic>> _recentOrders = [];

  int get _accountId => widget.account['account_id'] as int;

  @override
  void initState() {
    super.initState();
    if (widget.initialLive != null) {
      final live = Map<String, dynamic>.from(widget.initialLive!);
      _live = live;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _applyLive(live, reset: true);
          _streamConnected = false;
          _streamError = null;
          _ending = false;
        });
        _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollLive());
        _initCamera(live);
      });
    } else {
      _loadServices();
    }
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

  DateTime? _startedAtOf(Map<String, dynamic>? live) {
    final raw = '${live?['started_at'] ?? ''}';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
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

  String _friendlyStreamError() => UiText.t(
      context, 'Gagal memulai siaran. Periksa koneksi dan izin kamera.');

  void _applyLive(Map<String, dynamic> fresh, {bool reset = false}) {
    _live = fresh;
    _products = (fresh['products'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    _pinned = fresh['pinned_product'] is Map
        ? Map<String, dynamic>.from(fresh['pinned_product'] as Map)
        : null;
    _viewerCount = (fresh['viewer_count'] as num?)?.toInt() ?? 0;
    _peakViewerCount =
        (fresh['peak_viewer_count'] as num?)?.toInt() ?? _viewerCount;
    _likeCount = (fresh['like_count'] as num?)?.toInt() ?? 0;
    _orderCount = (fresh['order_count'] as num?)?.toInt() ?? 0;
    _gmv = (fresh['gmv'] as num?) ?? 0;
    _currency = '${fresh['currency'] ?? 'IDR'}';
    _recentOrders = (fresh['recent_orders'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (reset) {
      _comments.clear();
      _lastCommentId = 0;
      _joinedCounts = [];
      _prevViewerCount = _viewerCount;
    } else if (_viewerCount > _prevViewerCount) {
      final diff = _viewerCount - _prevViewerCount;
      if (_joinedCounts.length >= 8) _joinedCounts.removeAt(0);
      _joinedCounts.add(diff);
      _prevViewerCount = _viewerCount;
    } else {
      _prevViewerCount = _viewerCount;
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
    final statuses = await [Permission.camera, Permission.microphone].request();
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
              if (_scheduledAt != null)
                'scheduled_at': _scheduledAt!.toUtc().toIso8601String(),
            },
            _accountId.toString(),
          );
      if (!mounted) return;
      final live = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (live == null) throw Exception('Live gagal dibuat.');
      if ('${live['status']}' == 'scheduled') {
        final message = UiText.t(context, 'Live dijadwalkan.');
        final messenger = ScaffoldMessenger.of(context);
        if (mounted) Navigator.of(context).pop(true);
        messenger.showSnackBar(SnackBar(content: Text(message)));
        return;
      }
      setState(() {
        _applyLive(live, reset: true);
        _streamConnected = false;
        _streamError = null;
        _ending = false;
      });
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollLive());
      await _initCamera(live);
    } catch (error) {
      if (mounted) {
        setState(() => _streamError = _friendlyStreamError());
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    _cameraReady = false;
    if (controller != null) {
      try {
        await controller.stopStreaming().timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        await controller.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  Future<void> _initCamera(Map<String, dynamic> live) async {
    await _disposeController();
    late final ApiVideoLiveStreamController controller;
    controller = ApiVideoLiveStreamController(
      initialAudioConfig: AudioConfig(),
      initialVideoConfig: VideoConfig.withDefaultBitrate(
        resolution: Resolution.RESOLUTION_720,
        fps: 30,
      ),
      initialCameraPosition: CameraPosition.front,
      onConnectionSuccess: () {
        if (!mounted) return;
        setState(() {
          _streamConnected = true;
          _streamError = null;
        });
      },
      onConnectionFailed: (error) {
        debugPrint('live connection failed: $error');
        if (!mounted) return;
        setState(() {
          _streamConnected = false;
          _streamError = _friendlyStreamError();
        });
      },
      onDisconnection: () {
        if (!mounted || _ending) return;
        setState(() {
          _streamConnected = false;
          _streamError = UiText.t(
            context,
            'Koneksi siaran terputus. Mencoba menyambung ulang…',
          );
        });
      },
      onError: (error) {
        debugPrint('live error: $error');
        if (!mounted) return;
        setState(() {
          _streamConnected = false;
          _streamError = _friendlyStreamError();
        });
      },
    );
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      if (_controller != controller) return;
      setState(() {
        _cameraReady = true;
        _streamConnected = false;
        _streamError = null;
      });
      final streamKey = '${live['stream_key'] ?? ''}';
      final rtmpUrl = '${live['rtmp_url'] ?? ''}';
      if (streamKey.isEmpty || rtmpUrl.isEmpty) {
        throw Exception('Konfigurasi server live belum lengkap.');
      }
      await controller.startStreaming(streamKey: streamKey, url: rtmpUrl);
    } catch (error) {
      debugPrint('live start error: $error');
      if (!mounted) return;
      setState(() => _streamError = _friendlyStreamError());
    }
  }

  Future<void> _retryStream() async {
    final live = _live;
    if (live == null) return;
    setState(() {
      _streamError = null;
      _streamConnected = false;
    });
    await _initCamera(live);
  }

  Future<void> _pollLive() async {
    if (_ending) return;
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
      if ('${fresh['status']}' != 'live') {
        await _finishInternal();
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      final incoming = (fresh['comments'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      setState(() {
        _applyLive(fresh);
        for (final item in incoming) {
          final commentId = item['comment_id'];
          if (commentId is int &&
              !_comments.any((c) => c['comment_id'] == commentId)) {
            _comments.add(item);
          }
          if (commentId is int && commentId > _lastCommentId) {
            _lastCommentId = commentId;
          }
        }
        if (_comments.length > 80) {
          _comments.removeRange(0, _comments.length - 80);
        }
      });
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

  Future<void> _deleteComment(Map<String, dynamic> comment) async {
    final live = _live;
    final id = live?['live_id'];
    final commentId = comment['comment_id'];
    if (id is! int || commentId is! int) return;
    try {
      await context.read<AuthStore>().api.post(
            'live/$id/comment/$commentId/delete',
            const {},
            _accountId.toString(),
          );
      if (!mounted) return;
      setState(
          () => _comments.removeWhere((c) => c['comment_id'] == commentId));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _showCommentMenu(Map<String, dynamic> comment) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.delete_outline, color: Colors.red),
          title: Text(UiText.t(sheetContext, 'Hapus komentar')),
          onTap: () {
            Navigator.of(sheetContext).pop();
            _deleteComment(comment);
          },
        ),
      ),
    );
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
      if (fresh != null) setState(() => _applyLive(fresh));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _unpinProduct() async {
    final live = _live;
    final id = live?['live_id'];
    if (id is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/pin',
            {'service_id': 0},
            _accountId.toString(),
          );
      if (!mounted) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh != null) setState(() => _applyLive(fresh));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openProductSheet() async {
    if (_products.isEmpty) return;
    final pinnedId = _pinned?['service_id'] as int?;
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveProductPickerSheet(
        products: _products,
        pinnedServiceId: pinnedId,
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen['service_id'] == pinnedId) {
      await _unpinProduct();
    } else {
      await _pinProduct(chosen);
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

  Future<void> _shareLive() async {
    final live = _live;
    if (live == null) return;
    final title = '${live['title'] ?? ''}';
    final text = '${UiText.t(context, 'Tonton live {0} di ByDerr sekarang!', [
          title
        ])}\nhttps://byderr.com';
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
                await Clipboard.setData(ClipboardData(text: text));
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

  Future<void> _finishInternal() async {
    _ending = true;
    _poll?.cancel();
    _poll = null;
    final controller = _controller;
    _controller = null;
    _cameraReady = false;
    if (mounted) setState(() {});
    if (controller != null) {
      unawaited(() async {
        try {
          await controller.stopStreaming().timeout(const Duration(seconds: 2));
        } catch (_) {}
        try {
          await controller.dispose().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }());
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
    _ending = true;
    Map<String, dynamic>? finalLive;
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/end',
            const {},
            _accountId.toString(),
          );
      finalLive = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
    } catch (error) {
      _ending = false;
      if (mounted) showErrorSnack(context, error);
      return;
    }
    await _finishInternal();
    if (!mounted) return;
    await showLiveSummaryDialog(context, finalLive ?? _live!);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt ?? now.add(const Duration(minutes: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isBefore(DateTime.now().add(const Duration(seconds: 30)))) {
      showErrorSnack(
        context,
        Exception(UiText.t(context, 'Jadwal live harus di masa depan.')),
      );
      return;
    }
    setState(() => _scheduledAt = picked);
  }

  String _formatSchedule(BuildContext context) {
    final dt = _scheduledAt;
    if (dt == null) return '';
    final loc = MaterialLocalizations.of(context);
    final date = loc.formatMediumDate(dt);
    final time = loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date · $time';
  }

  Future<void> _openPromotions() async {
    final live = _live;
    final id = live?['live_id'];
    if (live == null || id is! int) return;
    List<Map<String, dynamic>> parseList(dynamic raw) {
      return (raw as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LivePromotionsSheet(
        liveId: id,
        accountId: '$_accountId',
        products: _products,
        flashSales: parseList(live['flash_sales']),
        vouchers: parseList(live['vouchers']),
        onLiveUpdated: (fresh) {
          if (mounted) setState(() => _applyLive(fresh));
        },
      ),
    );
  }

  Map<String, dynamic>? _flashFor(Map<String, dynamic>? product) {
    if (product == null) return null;
    final serviceId = product['service_id'];
    final sales = _live?['flash_sales'];
    if (sales is! List) return null;
    for (final item in sales) {
      if (item is Map &&
          item['service_id'] == serviceId &&
          item['active'] == true) {
        return Map<String, dynamic>.from(item);
      }
    }
    return null;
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
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.fact_check_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UiText.t(context, 'Periksa sebelum siaran'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      UiText.t(
                        context,
                        'Pastikan internet stabil, kamera dan mikrofon diizinkan.',
                      ),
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
        ),
        const SizedBox(height: 12),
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
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.event_outlined, color: scheme.primary),
            title: Text(
              _scheduledAt == null
                  ? UiText.t(context, 'Jadwalkan live')
                  : _formatSchedule(context),
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: _scheduledAt == null
                ? Text(UiText.t(context, 'Pilih jadwal live'))
                : null,
            trailing: _scheduledAt == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    tooltip: UiText.t(context, 'Hapus'),
                    onPressed: () => setState(() => _scheduledAt = null),
                    icon: const Icon(Icons.close),
                  ),
            onTap: _pickSchedule,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _starting ? null : _startLive,
          icon: _starting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  _scheduledAt == null
                      ? Icons.videocam_outlined
                      : Icons.event_available_outlined,
                ),
          label: Text(
            UiText.t(
              context,
              _scheduledAt == null ? 'Mulai siaran' : 'Jadwalkan live',
            ),
          ),
        ),
      ],
    );
  }

  Widget _statPill(IconData icon, String value, String label, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color ?? Colors.white70),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _connectionPill() {
    final connected = _streamConnected && _streamError == null;
    final hasError = _streamError != null;
    final color = connected
        ? const Color(0xFF22C55E)
        : hasError
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B);
    final label = connected
        ? UiText.t(context, 'Terhubung')
        : hasError
            ? UiText.t(context, 'Terputus')
            : UiText.t(context, 'Menghubungkan…');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _hostPreview(BuildContext context, {required bool glass}) {
    final controller = _controller;
    if (!_cameraReady || controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final preview = ApiVideoCameraPreview(
      controller: controller,
      fit: glass ? BoxFit.contain : BoxFit.cover,
    );
    if (!glass) return LiveVideoStage(foreground: preview);
    // ignore: invalid_use_of_internal_member
    final textureId = controller.textureId;
    return LiveVideoStage(
      blurred: true,
      foreground: preview,
      background:
          textureId == ApiVideoLiveStreamController.kUninitializedTextureId
              ? null
              : SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: 720,
                      height: 1280,
                      child: Texture(textureId: textureId),
                    ),
                  ),
                ),
    );
  }

  Widget _roundControl({
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
    Color? color,
    Color? background,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: background ?? Colors.black.withValues(alpha: 0.34),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: color ?? Colors.white, size: 21),
          ),
        ),
      ),
    );
  }

  Widget _micButton() {
    return _roundControl(
      icon: _muted ? Icons.mic_off : Icons.mic,
      tooltip: UiText.t(context, _muted ? 'Aktifkan mic' : 'Bisu mic'),
      color: _muted ? const Color(0xFFFCA5A5) : Colors.white,
      background: _muted
          ? const Color(0xFF991B1B).withValues(alpha: 0.88)
          : Colors.black.withValues(alpha: 0.34),
      onPressed: _toggleMute,
    );
  }

  Widget _topBar({bool showEnd = true, bool showVideoControls = true}) {
    final live = _live!;
    final title = '${live['title'] ?? ''}';
    return Row(
      children: [
        if (showEnd)
          IconButton(
            tooltip: UiText.t(context, 'Akhiri Live'),
            onPressed: _endLive,
            icon: const Icon(Icons.close, color: Colors.white),
          )
        else
          const SizedBox(width: 4),
        const LiveBadge(),
        const SizedBox(width: 7),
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
                      size: 12.5, color: Colors.white70),
                  const SizedBox(width: 3),
                  Text(
                    liveViewerLabel(context, _viewerCount),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.timer_outlined,
                      size: 12.5, color: Colors.white70),
                  const SizedBox(width: 2),
                  LiveDurationText(
                    startedAt: _startedAtOf(live),
                    alwaysHours: true,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _roundControl(
          icon: Icons.share_outlined,
          tooltip: UiText.t(context, 'Bagikan'),
          onPressed: _shareLive,
        ),
        if (showVideoControls) ...[
          const SizedBox(width: 5),
          _roundControl(
            icon: Icons.cameraswitch,
            tooltip: UiText.t(context, 'Ganti kamera'),
            onPressed: _switchCamera,
          ),
          const SizedBox(width: 5),
          _micButton(),
        ],
      ],
    );
  }

  Widget _errorBanner() {
    if (_streamError == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
      decoration: BoxDecoration(
        color: const Color(0xFF991B1B).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white, size: 17),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _streamError!,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
            ),
          ),
          TextButton(
            onPressed: _retryStream,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(UiText.t(context, 'Coba lagi')),
          ),
        ],
      ),
    );
  }

  Widget _pinnedArea({required bool compact}) {
    if (_products.isEmpty) return const SizedBox.shrink();
    final pinned = _pinned;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Spacer(),
            TextButton.icon(
              onPressed: _openPromotions,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 28),
              ),
              icon: const Icon(Icons.local_offer_outlined, size: 14),
              label: Text(
                UiText.t(context, 'Promo'),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: _openProductSheet,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 28),
              ),
              icon: const Icon(Icons.grid_view_rounded, size: 14),
              label: Text(
                UiText.t(context, 'Semua produk'),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (pinned != null)
          LivePinnedProductCard(
            product: pinned,
            label: UiText.t(context, 'Produk disematkan'),
            flashSale: _flashFor(pinned),
            onTap: _openProductSheet,
            trailing: IconButton(
              tooltip: UiText.t(context, 'Lepas sematan'),
              onPressed: _unpinProduct,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.push_pin, color: Colors.black54, size: 19),
            ),
          ),
        if (compact) const SizedBox(height: 4),
      ],
    );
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
        const SizedBox(width: 4),
        IconButton(
          tooltip: UiText.t(context, 'Kirim komentar'),
          onPressed: _sendComment,
          icon: const Icon(Icons.send, color: Colors.white),
        ),
      ],
    );
  }

  Widget _statsRow({required bool wrap}) {
    final items = [
      _statPill(
        Icons.favorite,
        '$_likeCount',
        UiText.t(context, 'Suka'),
        color: const Color(0xFFFB7185),
      ),
      _statPill(
        Icons.shopping_bag_outlined,
        '$_orderCount',
        UiText.t(context, 'Order dari live'),
        color: const Color(0xFF4ADE80),
      ),
      _statPill(
        Icons.payments_outlined,
        formatMoney(_currency, _gmv),
        '',
        color: const Color(0xFFFBBF24),
      ),
      if (_peakViewerCount > 0)
        _statPill(
          Icons.trending_up,
          '$_peakViewerCount',
          UiText.t(context, 'Penonton puncak'),
          color: const Color(0xFF60A5FA),
        ),
    ];
    if (wrap) {
      return Wrap(spacing: 6, runSpacing: 6, children: items);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            items[i],
          ],
        ],
      ),
    );
  }

  Widget _buildPhoneBroadcast(BuildContext context) {
    final live = _live!;
    final topPad = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        _hostPreview(context, glass: false),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(6, topPad + 4, 8, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _topBar(),
                const SizedBox(height: 5),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Row(
                    children: [
                      _connectionPill(),
                      const SizedBox(width: 6),
                      Expanded(child: _statsRow(wrap: false)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_streamError != null)
          Positioned(
            left: 10,
            right: 10,
            top: topPad + 92,
            child: _errorBanner(),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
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
                  _pinnedArea(compact: true),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 118),
                    child: LiveCommentList(
                      comments: _comments,
                      recentOrders: _recentOrders,
                      joinedCounts: _joinedCounts,
                      canModerate: true,
                      onDeleteComment: _showCommentMenu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _commentInput(),
                ],
              ),
            ),
          ),
        ),
        if ('${live['status']}' != 'live')
          const Center(
            child: Text(
              'Live berakhir',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
      ],
    );
  }

  Widget _buildTabletBroadcast(BuildContext context) {
    final live = _live!;
    final topPad = MediaQuery.paddingOf(context).top;
    final sideWidth = MediaQuery.sizeOf(context).width >= 1100 ? 400.0 : 360.0;
    return Row(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _hostPreview(context, glass: true),
              Positioned(
                left: 12,
                right: 12,
                top: topPad + 10,
                child: Row(
                  children: [
                    const LiveBadge(),
                    const SizedBox(width: 7),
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
                            startedAt: _startedAtOf(live),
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
                    const Spacer(),
                    _roundControl(
                      icon: Icons.cameraswitch,
                      tooltip: UiText.t(context, 'Ganti kamera'),
                      onPressed: _switchCamera,
                    ),
                    const SizedBox(width: 6),
                    _micButton(),
                  ],
                ),
              ),
              if (_streamError != null)
                Positioned(
                  left: 14,
                  right: 14,
                  top: topPad + 58,
                  child: _errorBanner(),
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
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: _topBar(showVideoControls: false),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                  child: Row(
                    children: [
                      _connectionPill(),
                      const Spacer(),
                      Text(
                        liveViewerLabel(context, _viewerCount),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: _statsRow(wrap: true),
                ),
                const Divider(color: Colors.white12, height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: _pinnedArea(compact: false),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                    child: LiveCommentList(
                      comments: _comments,
                      recentOrders: _recentOrders,
                      joinedCounts: _joinedCounts,
                      canModerate: true,
                      onDeleteComment: _showCommentMenu,
                      expanded: true,
                      padding: const EdgeInsets.only(bottom: 4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: _commentInput(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _broadcastBody(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final tabletLandscape = size.width >= 840 && size.width > size.height;
    return ColoredBox(
      color: Colors.black,
      child: tabletLandscape
          ? _buildTabletBroadcast(context)
          : _buildPhoneBroadcast(context),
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
