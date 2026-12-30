import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../business/order_track_screen.dart';
import 'order_payment_screen.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

/// Requester view for an automatic driver search, refreshed while active.
class BroadcastStatusScreen extends StatefulWidget {
  const BroadcastStatusScreen({super.key, required this.jobId});

  final int jobId;

  @override
  State<BroadcastStatusScreen> createState() => _BroadcastStatusScreenState();
}

class _BroadcastStatusScreenState extends State<BroadcastStatusScreen> {
  Map<String, dynamic>? _job;
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _wsSub = context.read<AuthStore>().ws.events.listen((event) {
      if ('${event['event']}' != 'broadcast.updated') return;
      final payload = event['payload'];
      if (payload is Map && payload['job_id'] == widget.jobId) {
        _load(silent: true);
      }
    });
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final status = '${_job?['status'] ?? ''}';
      if (['selesai', 'batal', 'kedaluwarsa'].contains(status)) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'broadcast/${widget.jobId}',
          );
      if (!mounted) return;
      if (data is Map && data['job'] is Map) {
        setState(() {
          _job = Map<String, dynamic>.from(data['job'] as Map);
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (!silent) showErrorSnack(context, error);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Widget _trackingMap(Map<String, dynamic> job) {
    final pickup = LatLng(
      (job['pickup_lat'] as num).toDouble(),
      (job['pickup_lng'] as num).toDouble(),
    );
    final drop = LatLng(
      (job['drop_lat'] as num).toDouble(),
      (job['drop_lng'] as num).toDouble(),
    );
    final driverLat = (job['driver_lat'] as num?)?.toDouble();
    final driverLng = (job['driver_lng'] as num?)?.toDouble();
    final driver = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : null;
    final center = LatLng(
      (pickup.latitude + drop.latitude) / 2,
      (pickup.longitude + drop.longitude) / 2,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 220,
        child: FlutterMap(
          key: ValueKey('map-$driverLat-$driverLng'),
          options: MapOptions(
            initialCenter: center,
            initialZoom: 13,
            minZoom: 4,
            maxZoom: 18,
          ),
          children: [
            const ThemeMapTileLayer(),
            MarkerLayer(
              markers: [
                Marker(
                  point: pickup,
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.location_on,
                    color: context.sekitar.success,
                    size: 34,
                  ),
                ),
                Marker(
                  point: drop,
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.flag,
                    color: context.sekitar.danger,
                    size: 30,
                  ),
                ),
                if (driver != null)
                  Marker(
                    point: driver,
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.local_taxi,
                      color: context.sekitar.info,
                      size: 32,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pay() async {
    final job = _job;
    if (job == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: job, kind: 'broadcast'),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _rate() async {
    var stars = (widget.jobId > 0 ? 5 : 5);
    final note = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Beri rating')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () =>
                          setDialogState(() => stars = i),
                      icon: Icon(
                        i <= stars ? Icons.star : Icons.star_border,
                        color: context.sekitar.warningBright,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: note,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: UiText.t(dialogContext, 'Catatan (opsional)'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      note.dispose();
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'broadcast/${widget.jobId}/rate',
        {'rating': stars, 'body': note.text.trim()},
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      note.dispose();
    }
  }

  Future<void> _chatDriver() async {
    final accountId = _job?['driver_account_id'];
    if (accountId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
      });
      final conversation = data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
          : null;
      if (conversation == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: conversation),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Batalkan pencarian driver?')),
        content: Text(
          UiText.t(dialogContext,
              'Pencarian akan dihentikan dan driver yang menahan tawaran akan dilepas.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tidak')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Batalkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || _job == null) return;
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${widget.jobId}/cancel',
          );
      await _load();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _statusLabel(String status) {
    return broadcastStatusLabel(
      context,
      {...?_job, 'status': status},
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final job = _job;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Cari driver otomatis'))),
      body: _loading || job == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: scheme.primaryContainer.withValues(alpha: 0.3),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(Icons.local_taxi_outlined, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _statusLabel('${job['status']}'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if ('${job['driver_name'] ?? ''}'.isNotEmpty)
                                Text(
                                  '${UiText.t(context, 'Driver')}: ${job['driver_name']}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              if (job['rating'] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    children: [
                                      for (var i = 1; i <= 5; i++)
                                        Icon(
                                          i <= (job['rating'] as num).toInt()
                                              ? Icons.star
                                              : Icons.star_border,
                                          size: 15,
                                          color: context.sekitar.warningBright,
                                        ),
                                    ],
                                  ),
                                ),
                              if (job['driver_account_id'] is int)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: TextButton.icon(
                                    onPressed: _chatDriver,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(0, 28),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    icon: const Icon(
                                        Icons.chat_bubble_outline,
                                        size: 16),
                                    label: Text(
                                      UiText.t(context, 'Chat'),
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatMoney('${job['currency'] ?? 'IDR'}', (job['price'] as num?) ?? 0),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${UiText.t(context, 'Tunai')} · '
                              '${'${job['payment_status']}' == 'paid' ? UiText.t(context, 'Lunas') : UiText.t(context, 'Belum dibayar')}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (job['pickup_lat'] is num && job['drop_lat'] is num)
                  _trackingMap(job),
                if (job['driver_account_id'] is int)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OrderTrackScreen(
                            order: {
                              'vehicle': job['vehicle'],
                              'start': {
                                'lat': job['pickup_lat'],
                                'lng': job['pickup_lng'],
                                'label': job['pickup_label'],
                              },
                              'end': {
                                'lat': job['drop_lat'],
                                'lng': job['drop_lng'],
                                'label': job['drop_label'],
                              },
                            },
                            driverAccountId: job['driver_account_id'] as int,
                            driverName:
                                '${(job['driver'] is Map ? (job['driver'] as Map)['display_name'] : null) ?? job['driver_name'] ?? ''}',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.route_outlined),
                      label: Text(UiText.t(context, 'Peta rute lengkap')),
                    ),
                  ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.my_location),
                    title: Text('${job['pickup_label'] ?? ''}'),
                    subtitle: Text(
                      '${UiText.t(context, 'Titik jemput')} · '
                      '${((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text('${job['drop_label'] ?? ''}'),
                    subtitle: Text(UiText.t(context, 'Tujuan')),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  UiText.t(context,
                      'Driver terdekat menerima tawaran; status diperbarui otomatis.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if ('${job['status']}' == 'selesai' &&
                    job['rating'] == null &&
                    job['order_id'] == null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _rate,
                    icon: const Icon(Icons.star_outline),
                    label: Text(UiText.t(context, 'Beri rating')),
                  ),
                ],
                if (['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
                        .contains('${job['status']}') &&
                    '${job['payment_status'] ?? 'unpaid'}' != 'paid') ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _pay,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(UiText.t(context, 'Bayar')),
                  ),
                ],
                if (['mencari', 'ditahan', 'ditugaskan', 'menuju_pickup', 'diambil']
                    .contains('${job['status']}')) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _cancel,
                    icon: const Icon(Icons.close),
                    label: Text(UiText.t(context, 'Batalkan pencarian')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
