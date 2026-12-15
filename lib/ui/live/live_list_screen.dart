import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'live_host_screen.dart';
import 'live_viewer_screen.dart';
import 'live_widgets.dart';

class LiveListScreen extends StatefulWidget {
  const LiveListScreen({super.key});

  @override
  State<LiveListScreen> createState() => _LiveListScreenState();
}

class _LiveListScreenState extends State<LiveListScreen> {
  List<Map<String, dynamic>> _lives = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('live');
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _lives = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _startLive() async {
    final auth = context.read<AuthStore>();
    final account = auth.activeAccount;
    final type = '${account?['type_code'] ?? ''}';
    if (account == null || type.isEmpty || type == 'personal') {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Hanya akun bisnis')),
          content: Text(
            UiText.t(
              dialogContext,
              'Pindah ke akun bisnis untuk memulai live.',
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ],
        ),
      );
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LiveHostScreen(account: account),
      ),
    );
    if (created == true && mounted) await _load();
  }

  Future<void> _openLive(Map<String, dynamic> live) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LiveViewerScreen(
          liveId: live['live_id'] as int,
          initialLive: live,
        ),
      ),
    );
    if (mounted) _load();
  }

  Widget _liveCard(BuildContext context, Map<String, dynamic> live) {
    final scheme = Theme.of(context).colorScheme;
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final title = '${live['title'] ?? ''}';
    final hostName = '${host['display_name'] ?? ''}';
    final viewers = (live['viewer_count'] as num?)?.toInt() ?? 0;
    final pinned = live['pinned_product'];
    final pinnedName =
        pinned is Map ? '${pinned['name'] ?? ''}'.trim() : '';
    final currency = pinned is Map ? '${pinned['currency'] ?? 'IDR'}' : 'IDR';
    final price = pinned is Map
        ? ((pinned['discount_price'] as num?) ?? (pinned['price'] as num?))
        : null;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openLive(live),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  LiveAvatar(host: host, radius: 25),
                  Positioned(
                    bottom: -4,
                    left: -4,
                    child: const LiveBadge(compact: true),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hostName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(Icons.remove_red_eye_outlined,
                            size: 14, color: scheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          liveViewerLabel(context, viewers),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                        if (pinnedName.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              price == null
                                  ? pinnedName
                                  : '$pinnedName · ${formatMoney(currency, price)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.play_circle_fill, color: scheme.primary, size: 28),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthStore>();
    final account = auth.activeAccount;
    final canHost = account != null &&
        '${account['type_code'] ?? ''}'.isNotEmpty &&
        '${account['type_code'] ?? ''}' != 'personal';
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Live sekarang')),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Mulai Live'),
            onPressed: _startLive,
            icon: Icon(
              Icons.videocam_outlined,
              color: canHost ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: scheme.outlineVariant),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'live-start-fab',
        onPressed: _startLive,
        icon: const Icon(Icons.videocam_outlined),
        label: Text(UiText.t(context, 'Mulai Live')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _lives.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(24, 80, 24, 120),
                      children: [
                        Icon(
                          Icons.live_tv_outlined,
                          size: 54,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          UiText.t(context, 'Belum ada live'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
                      itemCount: _lives.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) =>
                          _liveCard(context, _lives[index]),
                    ),
            ),
    );
  }
}
