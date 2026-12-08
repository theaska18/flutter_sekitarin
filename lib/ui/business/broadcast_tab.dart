import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../common.dart';
import '../widgets/countdown_text.dart';

/// Driver broadcast board: nearby jobs (swipe right to hold), the held job
/// with release/take actions, active jobs and history.
class BroadcastTab extends StatefulWidget {
  const BroadcastTab({super.key, required this.accountId});

  final int accountId;

  @override
  State<BroadcastTab> createState() => _BroadcastTabState();
}

class _BroadcastTabState extends State<BroadcastTab> {
  List<Map<String, dynamic>> _offers = [];
  Map<String, dynamic>? _held;
  List<Map<String, dynamic>> _mine = [];
  bool _loading = true;
  final Set<int> _busy = {};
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

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final nearby = await api.get(
        'broadcast/nearby',
        accountId: '${widget.accountId}',
      );
      final mine = await api.get(
        'broadcast/mine',
        accountId: '${widget.accountId}',
      );
      if (!mounted) return;
      setState(() {
        final data = nearby is Map ? nearby['data'] : null;
        _offers = data is List
            ? data.whereType<Map>().map(Map<String, dynamic>.from).toList()
            : [];
        final held = nearby is Map ? nearby['held'] : null;
        _held = held is Map ? Map<String, dynamic>.from(held) : null;
        final rows = mine is Map ? mine['data'] : null;
        _mine = rows is List
            ? rows.whereType<Map>().map(Map<String, dynamic>.from).toList()
            : [];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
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
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final active = _mine
        .where((job) => !['selesai', 'batal'].contains('${job['status']}'))
        .toList();
    final history = _mine
        .where((job) => ['selesai', 'batal'].contains('${job['status']}'))
        .toList();
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 66, bottom: 150),
        children: [
          if (_held != null && '${_held!['status']}' == 'ditahan')
            _heldCard(_held!),
          if (active.isNotEmpty) ...[
            _section(l10n.activeBroadcast),
            for (final job in active) _activeRow(job),
          ],
          _section(l10n.broadcastTab),
          if (_offers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
              child: Text(
                l10n.noBroadcastOffers,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          else
            for (final job in _offers) _offerRow(job),
          if (history.isNotEmpty) ...[
            _section(l10n.broadcastHistory),
            for (final job in history) _historyRow(job),
          ],
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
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

  Widget _activeRow(Map<String, dynamic> job) {
    final id = job['job_id'];
    final busy = id is int && _busy.contains(id);
    final status = '${job['status']}';
    final action = switch (status) {
      'ditugaskan' => ('to_pickup', _labelToPickup()),
      'menuju_pickup' => ('picked', _labelPicked()),
      'diambil' => ('delivering', _labelDelivering()),
      'mengantar' => ('done', _labelDone()),
      _ => (null, null),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _title(job),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    _statusLabel(status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _meta(job),
              if (action.$1 != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton(
                    onPressed: busy
                        ? null
                        : () => _act(job, 'status', body: {
                              'action': action.$1,
                            }),
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text('${action.$2}'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyRow(Map<String, dynamic> job) {
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 16),
      title: Text(_title(job)),
      subtitle: _meta(job),
      trailing: Text(
        _statusLabel('${job['status']}'),
        style: const TextStyle(fontSize: 11),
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
      if (price != null) rupiah(price),
      km >= 1
          ? '${km.toStringAsFixed(1)} km'
          : '${(job['distance_m'] as num? ?? 0).round()} m',
      if (job['kind'] == 'delivery') 'Delivery',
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

  String _statusLabel(String status) {
    final l10n = AppLocalizations.of(context);
    return switch (status) {
      'ditugaskan' => l10n.statusAssigned,
      'menuju_pickup' => l10n.statusToPickup,
      'diambil' => l10n.statusPicked,
      'mengantar' => l10n.statusDelivering,
      'selesai' => UiText.t(context, 'Selesai'),
      _ => l10n.cancel,
    };
  }

  String _labelToPickup() => AppLocalizations.of(context).statusToPickup;
  String _labelPicked() => AppLocalizations.of(context).statusPicked;
  String _labelDelivering() => AppLocalizations.of(context).statusDelivering;
  String _labelDone() => UiText.t(context, 'Selesai');
}
