import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../common.dart';
import '../fluent/theme.dart';
import 'courier_route_plan_screen.dart';
import 'offer_route_screen.dart';
import '../widgets/countdown_text.dart';
import '../widgets/fluent/app_dialogs.dart';

/// Number of open driver offers, surfaced on the Bisnis "Tawaran" tab.
final ValueNotifier<int> broadcastOffersCount = ValueNotifier<int>(0);

/// Driver offer board: nearby jobs (swipe right to hold) and the held job.
/// Accepted jobs live in the Pesanan tab, so this screen shows offers only.
class BroadcastTab extends StatefulWidget {
  const BroadcastTab({super.key});

  @override
  State<BroadcastTab> createState() => _BroadcastTabState();
}

class _BroadcastTabState extends State<BroadcastTab> {
  List<Map<String, dynamic>> _offers = [];
  Map<String, dynamic>? _held;
  bool _loading = true;
  final Set<int> _busy = {};
  final Set<int> _seenOffers = {};
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    _load();
    broadcastRefreshTick.addListener(_load);
    _wsSub = context.read<AuthStore>().ws.events.listen((event) {
      final type = '${event['type'] ?? ''}';
      if (!type.startsWith('broadcast.')) return;
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 400), _load);
    });
  }

  @override
  void dispose() {
    broadcastRefreshTick.removeListener(_load);
    _wsSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> _driverAccounts() {
    return context
        .read<AuthStore>()
        .accounts
        .where((account) {
          final type = '${account['type_code'] ?? ''}';
          return (type.startsWith('driver_') ||
                  type == 'kurir_makanan' ||
                  type == 'kurir_barang' ||
                  type == 'courier') &&
              account['account_id'] is int;
        })
        .toList();
  }

  String? _accountIdFor(Map<String, dynamic> job) {
    final accounts = _driverAccounts();
    String? pick(String type) {
      for (final account in accounts) {
        if ('${account['type_code']}' == type) {
          return '${account['account_id']}';
        }
      }
      return null;
    }

    final kind = '${job['kind'] ?? 'ride'}';
    final vehicle = '${job['vehicle'] ?? 'motor'}';
    if (kind == 'delivery') {
      return pick('kurir_makanan') ??
          pick('kurir_barang') ??
          pick('courier') ??
          pick('driver_motor') ??
          pick('driver_mobil');
    }
    if (vehicle == 'mobil') return pick('driver_mobil');
    if (vehicle == 'kurir') {
      return pick('kurir_makanan') ??
          pick('kurir_barang') ??
          pick('courier');
    }
    return pick('driver_motor');
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    final accounts = _driverAccounts();
    final offersById = <int, Map<String, dynamic>>{};
    Map<String, dynamic>? heldJob;
    for (final account in accounts) {
      final accountId = '${account['account_id']}';
      try {
        final nearby = await api.get(
          'broadcast/nearby',
          accountId: accountId,
        );
        final data = nearby is Map ? nearby['data'] : null;
        if (data is List) {
          for (final item in data.whereType<Map>()) {
            final job = Map<String, dynamic>.from(item);
            final id = job['job_id'];
            if (id is int) offersById[id] = job;
          }
        }
        final held = nearby is Map ? nearby['held'] : null;
        if (held is Map) {
          final job = Map<String, dynamic>.from(held);
          if ('${job['status']}' == 'ditahan') heldJob = job;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    final offers = offersById.values.toList()
      ..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    final ids = <int>{
      for (final job in offers)
        if (job['job_id'] is int) job['job_id'] as int,
      if (heldJob != null && heldJob['job_id'] is int)
        heldJob['job_id'] as int,
    };
    for (final old in _seenOffers.difference(ids)) {
      FlutterCallkitIncoming.endCall('order-$old');
    }
    _seenOffers
      ..clear()
      ..addAll(ids);
    broadcastOffersCount.value =
        offers.where((job) => '${job['status']}' == 'mencari').length;
    setState(() {
      _offers = offers;
      _held = heldJob;
      _loading = false;
    });
  }

  Future<void> _act(
    Map<String, dynamic> job,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final id = job['job_id'];
    if (id is! int || _busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/$id/$path',
            body,
            _accountIdFor(job),
          );
      // Accepted jobs live in the Pesanan tab: make its list reload now so the
      // job is already there when the driver switches tabs.
      if (path == 'accept') chatOrdersRefreshTick.value++;
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
      // Refresh even on failure so a job already taken elsewhere disappears.
      if (mounted) await _load();
    }
  }

  void _openRoutePlan() {
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => const CourierRoutePlanScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    if (_loading) return const Center(child: ProgressRing());
    final holding = _held != null && '${_held!['status']}' == 'ditahan';
    if (!holding && _offers.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 64, bottom: 150),
          children: [
            SizedBox(
              height: (constraints.maxHeight - 216).clamp(240.0, 900.0),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.campaign_outlined,
                        size: 44,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.noBroadcastOffers,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        UiText.t(
                          context,
                          'Tawaran di sekitar akan muncul di sini. Tetap online agar menerima tawaran.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: _openRoutePlan,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.alt_route, size: 18),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(context, 'Rencana rute multi-order'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _load,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.refresh, size: 18),
                            const SizedBox(width: 6),
                            Text(UiText.t(context, 'Coba lagi')),
                          ],
                        ),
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
    return ListView(
      padding: const EdgeInsets.only(top: 64, bottom: 150),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Button(
                  onPressed: _openRoutePlan,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.alt_route, size: 17),
                      const SizedBox(width: 4),
                      Text(UiText.t(context, 'Rencana rute multi-order')),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: UiText.t(context, 'Muat ulang'),
                  child: IconButton(
                    icon: const Icon(FluentIcons.refresh, size: 17),
                    onPressed: _load,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (holding) ...[
          _heldCard(_held!),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text(
              UiText.t(
                context,
                'Lepas atau ambil tawaran ini sebelum melihat tawaran lain.',
              ),
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ] else ...[
          for (final job in _offers) _offerRow(job),
        ],
      ],
    );
  }

  String _vehicleLabel(Map<String, dynamic> job) {
    if ('${job['kind'] ?? 'ride'}' == 'delivery') {
      return UiText.t(context, 'Kurir');
    }
    final vehicle = '${job['vehicle'] ?? 'motor'}';
    if (vehicle == 'mobil') return UiText.t(context, 'Mobil');
    if (vehicle == 'kurir') return UiText.t(context, 'Kurir');
    return UiText.t(context, 'Motor');
  }

  IconData _vehicleIcon(Map<String, dynamic> job) {
    if ('${job['kind'] ?? 'ride'}' == 'delivery') {
      return Icons.local_shipping_outlined;
    }
    final vehicle = '${job['vehicle'] ?? 'motor'}';
    if (vehicle == 'mobil') return Icons.directions_car_outlined;
    if (vehicle == 'kurir') return Icons.local_shipping_outlined;
    return Icons.two_wheeler_outlined;
  }

  Widget _badge(
    BuildContext context,
    String label,
    IconData icon, {
    bool primary = true,
  }) {
    final scheme = _Scheme(context);
    final bg = primary ? scheme.primaryContainer : scheme.surfaceContainerHigh;
    final fg = primary ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _routeLines(BuildContext context, Map<String, dynamic> job) {
    final scheme = _Scheme(context);
    final pickup = '${job['pickup_label'] ?? ''}'.trim();
    final drop = '${job['drop_label'] ?? ''}'.trim();
    Widget line(IconData icon, String text, Color color, {required bool bold}) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.3,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pickup.isNotEmpty)
          line(Icons.trip_origin, pickup, scheme.primary, bold: true),
        if (pickup.isNotEmpty && drop.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 7, top: 2, bottom: 2),
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 2,
                    height: 2,
                    margin: const EdgeInsets.symmetric(vertical: 1),
                    decoration: BoxDecoration(
                      color: scheme.outline.withValues(alpha: 0.7),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        if (drop.isNotEmpty)
          line(Icons.location_on_outlined, drop,
              scheme.onSurfaceVariant, bold: false),
      ],
    );
  }

  Widget _metaBits(BuildContext context, Map<String, dynamic> job) {
    final scheme = _Scheme(context);
    final distance = formatDistance(job['distance_m']);
    final pickupRaw = job['pickup_distance_m'];
    final pickupDistance =
        pickupRaw is num ? formatDistance(pickupRaw) : '';
    final duration = ((job['duration_s'] as num? ?? 0) / 60).round();
    final created = timeAgo(job['created_at']);
    Widget bit(
      IconData icon,
      String text, {
      bool highlight = false,
    }) =>
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: highlight ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
                color: highlight ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (pickupDistance.isNotEmpty)
          bit(
            Icons.near_me_outlined,
            '${UiText.t(context, 'Jarak penjemputan')} $pickupDistance',
            highlight: true,
          ),
        if (distance.isNotEmpty)
          bit(
            Icons.route_outlined,
            '${UiText.t(context, 'Jarak pengantaran')} $distance',
          ),
        if (duration > 0)
          bit(Icons.schedule_outlined,
              '$duration ${UiText.t(context, 'mnt')}'),
        if (created.isNotEmpty) bit(Icons.access_time, created),
      ],
    );
  }

  Widget _heldCard(Map<String, dynamic> job) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    final id = job['job_id'];
    final busy = id is int && _busy.contains(id);
    final price = job['price'] as num?;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.55)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _badge(context, _vehicleLabel(job), _vehicleIcon(job)),
              const SizedBox(width: 8),
              _badge(context, l10n.heldOffer, Icons.pan_tool_alt_outlined,
                  primary: false),
              const Spacer(),
              if (price != null)
                Text(
                  formatMoney('${job['currency'] ?? 'IDR'}', price),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _routeLines(context, job),
          const SizedBox(height: 8),
          _metaBits(context, job),
          if (job['hold_expires_at'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LiveTimeRemaining(
                expiresAt: job['hold_expires_at'],
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
                onExpired: _load,
              ),
            ),
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Button(
              onPressed: () => _openRoute(job),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.route_outlined, size: 17),
                  const SizedBox(width: 4),
                  Text(
                    UiText.t(context, 'Lihat jalur'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => _act(job, 'release'),
                  child: Text(l10n.releaseOffer),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : () => _act(job, 'accept'),
                  child: busy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: ProgressRing(
                            strokeWidth: 2,
                            activeColor: scheme.onPrimary,
                          ),
                        )
                      : Text(l10n.acceptOffer),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _offerRow(Map<String, dynamic> job) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    final price = job['price'] as num?;
    final busy = job['job_id'] is int && _busy.contains(job['job_id']);
    final card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showOffer(job),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _badge(context, _vehicleLabel(job), _vehicleIcon(job)),
                if ('${job['kind'] ?? 'ride'}' == 'delivery') ...[
                  const SizedBox(width: 6),
                  _badge(context, UiText.t(context, 'Diantar'),
                      Icons.delivery_dining_outlined,
                      primary: false),
                ],
                const Spacer(),
                if (price != null)
                  Text(
                    formatMoney('${job['currency'] ?? 'IDR'}', price),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _routeLines(context, job),
            const SizedBox(height: 8),
            _metaBits(context, job),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                alignment: WrapAlignment.end,
                children: [
                  Button(
                    onPressed: busy ? null : () => _act(job, 'hold'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.pan_tool_alt_outlined, size: 17),
                        const SizedBox(width: 4),
                        Text(
                          l10n.holdOffer,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Button(
                    onPressed: () => _openRoute(job),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.route_outlined, size: 17),
                        const SizedBox(width: 4),
                        Text(
                          UiText.t(context, 'Lihat jalur'),
                          style: const TextStyle(
                            fontSize: 12,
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
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: card,
    );
  }

  Future<void> _openRoute(Map<String, dynamic> job) async {
    final pickupLat = (job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (job['pickup_lng'] as num?)?.toDouble();
    if (pickupLat == null || pickupLng == null) return;
    final dropLat = (job['drop_lat'] as num?)?.toDouble();
    final dropLng = (job['drop_lng'] as num?)?.toDouble();
    if (dropLat == null || dropLng == null) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OfferRouteScreen(
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          dropLat: dropLat,
          dropLng: dropLng,
          pickupLabel: '${job['pickup_label'] ?? ''}',
          dropLabel: '${job['drop_label'] ?? ''}',
        ),
      ),
    );
  }

  Future<void> _showOffer(Map<String, dynamic> job) async {
    final l10n = AppLocalizations.of(context);
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _title(job),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            _meta(job),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _openRoute(job);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.route_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Lihat jalur')),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _act(job, 'hold');
              },
              child: Text(l10n.holdOffer),
            ),
            Button(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(l10n.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _meta(Map<String, dynamic> job) {
    final price = job['price'] as num?;
    final distance = formatDistance(job['distance_m']);
    final bits = [
      if (price != null) formatMoney('${job['currency'] ?? 'IDR'}', price),
      if (distance.isNotEmpty) distance,
      if (job['kind'] == 'delivery') UiText.t(context, 'Diantar'),
    ];
    return Text(
      bits.join(' · '),
      style: TextStyle(
        fontSize: 12,
        color: _Scheme(context).onSurfaceVariant,
      ),
    );
  }

  String _title(Map<String, dynamic> job) {
    final pickup = '${job['pickup_label'] ?? ''}'.trim();
    final drop = '${job['drop_label'] ?? ''}'.trim();
    if (pickup.isNotEmpty && drop.isNotEmpty) return '$pickup → $drop';
    return pickup.isNotEmpty ? pickup : (drop.isNotEmpty ? drop : 'Order');
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Brightness get brightness => theme.brightness;
}
