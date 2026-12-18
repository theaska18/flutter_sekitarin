import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../common.dart';
import '../widgets/countdown_text.dart';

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
      return pick('kurir_makanan') ?? pick('driver_motor') ?? pick('driver_mobil');
    }
    if (vehicle == 'mobil') return pick('driver_mobil');
    if (vehicle == 'kurir') return pick('kurir_makanan');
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    final holding = _held != null && '${_held!['status']}' == 'ditahan';
    if (!holding && _offers.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 66, bottom: 150),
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
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: _load,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(UiText.t(context, 'Coba lagi')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 66, bottom: 150),
        children: [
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Text(
                l10n.broadcastTab,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final job in _offers) _offerRow(job),
          ],
        ],
      ),
    );
  }

  Widget _heldCard(Map<String, dynamic> job) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final id = job['job_id'];
    final busy = id is int && _busy.contains(id);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        border: Border.all(color: scheme.primary),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _title(job),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                l10n.heldOffer,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _meta(job),
          if (job['hold_expires_at'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: LiveTimeRemaining(
                expiresAt: job['hold_expires_at'],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
                onExpired: _load,
              ),
            ),
          const SizedBox(height: 10),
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
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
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
    return Dismissible(
      key: ValueKey('offer-${job['job_id']}'),
      direction: DismissDirection.startToEnd,
      confirmDismiss: (_) async {
        await _act(job, 'hold');
        return false;
      },
      background: Container(
        color: const Color(0xFF16A34A),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsetsDirectional.only(start: 20),
        child: Row(
          children: [
            const Icon(Icons.pan_tool_alt_outlined, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              l10n.holdOffer,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 8),
        title: Text(
          _title(job),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: _meta(job),
        trailing: Text(
          l10n.swipeToHold,
          style: TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        onTap: () => _showOffer(job),
      ),
    );
  }

  Future<void> _showOffer(Map<String, dynamic> job) async {
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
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
            FilledButton(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _act(job, 'hold');
              },
              child: Text(l10n.holdOffer),
            ),
            TextButton(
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
    final km = ((job['distance_m'] as num? ?? 0) / 1000);
    final bits = [
      if (price != null)
        formatMoney('${job['currency'] ?? 'IDR'}', price),
      km >= 1
          ? '${km.toStringAsFixed(1)} km'
          : '${(job['distance_m'] as num? ?? 0).round()} m',
      if (job['kind'] == 'delivery') UiText.t(context, 'Diantar'),
    ];
    return Text(
      bits.join(' · '),
      style: TextStyle(
        fontSize: 11.5,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
