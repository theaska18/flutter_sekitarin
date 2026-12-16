import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/live_host_service.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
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
  List<Map<String, dynamic>> _upcoming = [];
  int? _busyUpcomingId;
  bool _loading = true;
  String? _error;
  String _query = '';
  String _filter = 'all';
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent && _lives.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final position = await LocationService.current();
      final query = <String, String>{};
      if (position != null) {
        query['lat'] = '${position.latitude}';
        query['lng'] = '${position.longitude}';
      }
      final data =
          await context.read<AuthStore>().api.get('live', query: query);
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final upcoming = data is Map && data['upcoming'] is List
          ? (data['upcoming'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _lives = rows;
        _upcoming = upcoming;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      final message = apiErrorMessage(context, error);
      setState(() {
        _loading = false;
        if (_lives.isEmpty) _error = message;
      });
      if (_lives.isNotEmpty) showErrorSnack(context, error);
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
    if (LiveHostService.instance.isActive) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
          builder: (_) => LiveHostScreen(
            account: LiveHostService.instance.account ?? account,
            resumeSession: true,
          ),
        ),
      );
      if (mounted) await _load(silent: true);
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
        builder: (_) => LiveHostScreen(account: account),
      ),
    );
    if (created == true && mounted) await _load(silent: true);
  }

  Future<void> _openLive(Map<String, dynamic> live) async {
    final id = live['live_id'];
    if (id is! int) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LiveViewerScreen(
          liveId: id,
          initialLive: live,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  String _formatScheduled(BuildContext context, Map<String, dynamic> live) {
    final raw = '${live['scheduled_at'] ?? ''}';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    final loc = MaterialLocalizations.of(context);
    final date = loc.formatMediumDate(dt);
    final time = loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date · $time';
  }

  Future<void> _toggleRemind(Map<String, dynamic> live) async {
    final id = live['live_id'];
    if (id is! int || _busyUpcomingId != null) return;
    setState(() => _busyUpcomingId = id);
    try {
      final data = await context.read<AuthStore>().api.post(
        'live/$id/remind',
        const {},
      );
      if (!mounted) return;
      setState(() {
        _upcoming = _upcoming.map((item) {
          if (item['live_id'] != id) return item;
          final next = Map<String, dynamic>.from(item);
          next['is_reminded'] = data['is_reminded'] == true;
          next['reminder_count'] =
              (data['reminder_count'] as num?)?.toInt() ?? 0;
          return next;
        }).toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyUpcomingId = null);
    }
  }

  Future<void> _startScheduled(Map<String, dynamic> live) async {
    final id = live['live_id'];
    if (id is! int || _busyUpcomingId != null) return;
    final auth = context.read<AuthStore>();
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final hostAccountId = host['account_id'] as int?;
    if (hostAccountId == null) return;
    Map<String, dynamic>? account;
    for (final item in auth.accounts) {
      if (item['account_id'] == hostAccountId) {
        account = Map<String, dynamic>.from(item);
        break;
      }
    }
    account ??= auth.activeAccount == null
        ? null
        : Map<String, dynamic>.from(auth.activeAccount!);
    if (account == null) return;
    setState(() => _busyUpcomingId = id);
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/start',
            const {},
            '$hostAccountId',
          );
      if (!mounted) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh == null) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
          builder: (_) => LiveHostScreen(
            account: account!,
            initialLive: fresh,
          ),
        ),
      );
      if (mounted) await _load(silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyUpcomingId = null);
    }
  }

  Future<void> _editScheduled(Map<String, dynamic> live) async {
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final hostAccountId = host['account_id'] as int?;
    if (hostAccountId == null) return;
    final auth = context.read<AuthStore>();
    Map<String, dynamic>? account;
    for (final item in auth.accounts) {
      if (item['account_id'] == hostAccountId) {
        account = Map<String, dynamic>.from(item);
        break;
      }
    }
    account ??= auth.activeAccount == null
        ? null
        : Map<String, dynamic>.from(auth.activeAccount!);
    if (account == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
        builder: (_) => LiveHostScreen(
          account: account!,
          editLive: live,
        ),
      ),
    );
    if (changed == true && mounted) await _load(silent: true);
  }

  Future<void> _cancelScheduled(Map<String, dynamic> live) async {
    final id = live['live_id'];
    if (id is! int || _busyUpcomingId != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Batalkan jadwal live?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Batalkan jadwal')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyUpcomingId = id);
    try {
      await context.read<AuthStore>().api.post('live/$id/cancel', const {});
      if (!mounted) return;
      setState(() {
        _upcoming.removeWhere((item) => item['live_id'] == id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(UiText.t(context, 'Jadwal live dibatalkan.')),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyUpcomingId = null);
    }
  }

  Widget _upcomingCard(BuildContext context, Map<String, dynamic> live) {
    final scheme = Theme.of(context).colorScheme;
    final id = live['live_id'];
    final title = '${live['title'] ?? ''}';
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final isHost = live['is_host'] == true;
    final reminded = live['is_reminded'] == true;
    final reminderCount = (live['reminder_count'] as num?)?.toInt() ?? 0;
    final busy = _busyUpcomingId == id;
    return Container(
      width: 264,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.event_available_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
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
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${host['display_name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 13, color: scheme.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _formatScheduled(context, live),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Icon(
                Icons.notifications_none_rounded,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 3),
              Text(
                '$reminderCount',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (isHost) ...[
                FilledButton(
                  onPressed:
                      busy || id is! int ? null : () => _startScheduled(live),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    UiText.t(context, 'Mulai sekarang'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  iconSize: 20,
                  onSelected: (value) {
                    if (value == 'edit') {
                      _editScheduled(live);
                    } else if (value == 'cancel') {
                      _cancelScheduled(live);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(UiText.t(context, 'Ubah jadwal')),
                    ),
                    PopupMenuItem(
                      value: 'cancel',
                      child: Text(UiText.t(context, 'Batalkan jadwal')),
                    ),
                  ],
                ),
              ] else
                OutlinedButton.icon(
                  onPressed:
                      busy || id is! int ? null : () => _toggleRemind(live),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: Icon(
                    reminded
                        ? Icons.notifications_active
                        : Icons.notifications_none,
                    size: 14,
                  ),
                  label: Text(
                    UiText.t(
                        context, reminded ? 'Diingatkan' : 'Ingatkan saya'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _upcomingSection(
    BuildContext context,
    List<Map<String, dynamic>> upcoming,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              Icon(Icons.event_note_rounded, size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                UiText.t(context, 'Segera hadir'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '(${upcoming.length})',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 136,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: upcoming.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) =>
                _upcomingCard(context, upcoming[index]),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  List<Map<String, dynamic>> _productsOf(Map<String, dynamic> live) {
    return (live['products'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  bool _isPromo(Map<String, dynamic> live) {
    final pinned = live['pinned_product'];
    final candidates = <Map<String, dynamic>>[
      if (pinned is Map) Map<String, dynamic>.from(pinned),
      ..._productsOf(live),
    ];
    for (final product in candidates) {
      final price = (product['price'] as num?)?.toDouble();
      final discount = (product['discount_price'] as num?)?.toDouble();
      if (discount != null && price != null && discount < price) {
        return true;
      }
    }
    return false;
  }

  bool _isNearby(Map<String, dynamic> live) {
    final distance = (live['distance_m'] as num?)?.toDouble();
    return distance != null && distance > 0 && distance <= 2000;
  }

  List<Map<String, dynamic>> _visibleUpcoming() {
    if (_query.trim().isNotEmpty) return const [];
    if (_filter == 'following') {
      return _upcoming.where((live) => live['is_following'] == true).toList();
    }
    if (_filter == 'nearby') {
      return _upcoming.where(_isNearby).toList();
    }
    if (_filter == 'all') return _upcoming;
    return const [];
  }

  List<Map<String, dynamic>> _visibleLives() {
    final query = _query.trim().toLowerCase();
    var rows = _lives.where((live) {
      if (_filter == 'following' && live['is_following'] != true) return false;
      if (_filter == 'nearby' && !_isNearby(live)) return false;
      if (_filter == 'promo' && !_isPromo(live)) return false;
      if (query.isEmpty) return true;
      final host = live['host'] is Map
          ? Map<String, dynamic>.from(live['host'] as Map)
          : <String, dynamic>{};
      final fields = <String>[
        '${live['title'] ?? ''}',
        '${host['display_name'] ?? ''}',
        '${host['handle'] ?? ''}',
        '${live['description'] ?? ''}',
      ];
      for (final product in _productsOf(live)) {
        fields.add('${product['name'] ?? ''}');
      }
      final pinned = live['pinned_product'];
      if (pinned is Map) fields.add('${pinned['name'] ?? ''}');
      return fields.any((field) => field.toLowerCase().contains(query));
    }).toList();
    if (_filter == 'popular') {
      rows.sort((a, b) {
        final av = (a['viewer_count'] as num?)?.toInt() ?? 0;
        final bv = (b['viewer_count'] as num?)?.toInt() ?? 0;
        return bv.compareTo(av);
      });
    }
    return rows;
  }

  Widget _skeletonGrid(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 1000
        ? 4
        : width >= 680
            ? 3
            : 2;
    Widget block(double height, {double radius = 10}) => Container(
          height: height,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(radius),
          ),
        );
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
      itemCount: cols * 2,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 12,
        crossAxisSpacing: 10,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (context, index) => Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: block(200, radius: 0)),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(11),
                  const SizedBox(height: 6),
                  FractionallySizedBox(widthFactor: 0.65, child: block(10)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canHost = context.watch<AuthStore>().activeAccount != null &&
        '${context.watch<AuthStore>().activeAccount?['type_code'] ?? ''}' !=
            'personal' &&
        '${context.watch<AuthStore>().activeAccount?['type_code'] ?? ''}' != '';
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              scheme.primaryContainer,
                              scheme.primary.withValues(alpha: 0.22),
                            ],
                          ),
                        ),
                        child: Icon(
                          Icons.live_tv_rounded,
                          size: 50,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        UiText.t(context, 'Belum ada live'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        UiText.t(
                          context,
                          'Belum ada yang siaran sekarang. Mulai siaran pertamamu atau cek lagi nanti.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: 220,
                        child: FilledButton.icon(
                          onPressed: _startLive,
                          icon: const Icon(Icons.videocam_outlined),
                          label: Text(UiText.t(context, 'Mulai Live')),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: 220,
                        child: OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(UiText.t(context, 'Muat ulang')),
                        ),
                      ),
                      if (!canHost) ...[
                        const SizedBox(height: 12),
                        Text(
                          UiText.t(
                            context,
                            'Pindah ke akun bisnis untuk memulai live.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 58,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 14),
              Text(
                _error ?? UiText.global('Permintaan gagal.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(UiText.t(context, 'Muat ulang')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noResultsState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 54,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 10),
            Text(
              UiText.t(context, 'Tidak ada live yang cocok'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () {
                _search.clear();
                setState(() {
                  _query = '';
                  _filter = 'all';
                });
              },
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: Text(UiText.t(context, 'Hapus filter')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, Map<String, dynamic> live) {
    final scheme = Theme.of(context).colorScheme;
    final token = context.read<AuthStore>().api.accessToken;
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final products = _productsOf(live);
    final pinned = live['pinned_product'] is Map
        ? Map<String, dynamic>.from(live['pinned_product'] as Map)
        : (products.isNotEmpty ? products.first : null);
    int? imageId;
    if (live['cover_media_id'] is int) {
      final coverId = live['cover_media_id'] as int;
      if (coverId > 0) imageId = coverId;
    }
    if (imageId == null && pinned != null && pinned['image_media_id'] is int) {
      final id = pinned['image_media_id'] as int;
      if (id > 0) imageId = id;
    }
    if (imageId == null) {
      for (final product in products) {
        final id = product['image_media_id'];
        if (id is int && id > 0) {
          imageId = id;
          break;
        }
      }
    }
    if (imageId == null && host['avatar_media_id'] is int) {
      final id = host['avatar_media_id'] as int;
      if (id > 0) imageId = id;
    }
    final fallback = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.86),
            const Color(0xFF0F172A),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.storefront_rounded,
        size: 46,
        color: Colors.white.withValues(alpha: 0.85),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageId != null)
          AppNetworkImage(
            url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
            headers: token == null || token.isEmpty
                ? null
                : {'Authorization': 'Bearer $token'},
            fit: BoxFit.cover,
            lowQuality: true,
            thumbnailWidth: 500,
          )
        else
          fallback,
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.45, 1],
                colors: [
                  Colors.black.withValues(alpha: 0.45),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.78),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _liveCard(BuildContext context, Map<String, dynamic> live) {
    final scheme = Theme.of(context).colorScheme;
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    final title = '${live['title'] ?? ''}';
    final hostName = '${host['display_name'] ?? ''}';
    final viewers = (live['viewer_count'] as num?)?.toInt() ?? 0;
    final distance = (live['distance_m'] as num?)?.toDouble();
    final pinned = live['pinned_product'] is Map
        ? Map<String, dynamic>.from(live['pinned_product'] as Map)
        : null;
    final price = pinned == null
        ? null
        : (pinned['discount_price'] as num?) ?? (pinned['price'] as num?);
    final original = pinned?['price'] as num?;
    final hasDiscount = price != null && original != null && price < original;
    final percent = hasDiscount && original > 0
        ? (((original - price) / original) * 100).round()
        : 0;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      child: InkWell(
        onTap: () => _openLive(live),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: constraints.maxWidth,
                width: constraints.maxWidth,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _cover(context, live),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LiveBadge(compact: true),
                          if (hasDiscount) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFACC15),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '-$percent%',
                                style: const TextStyle(
                                  color: Colors.black87,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (distance != null && distance > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.near_me_outlined,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    formatDistance(distance),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.remove_red_eye_outlined,
                                  size: 11,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '$viewers',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Row(
                        children: [
                          LiveAvatar(host: host, radius: 12),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              hostName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                shadows: [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          if (pinned != null) ...[
                            Icon(
                              Icons.local_offer_rounded,
                              size: 12,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                formatMoney(
                                  '${pinned['currency'] ?? 'IDR'}',
                                  price ?? 0,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ] else
                            Expanded(
                              child: Text(
                                '${host['handle'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _liveContent(BuildContext context, List<Map<String, dynamic>> rows) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 1000
            ? 4
            : width >= 680
                ? 3
                : 2;
        const spacing = 10.0;
        const padding = 12.0;
        final cardWidth = (width - padding * 2 - spacing * (cols - 1)) / cols;
        final extent = cardWidth + 82;
        final upcomingRows = _visibleUpcoming();
        final showUpcoming = upcomingRows.isNotEmpty;
        return RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (showUpcoming)
                SliverToBoxAdapter(
                  child: _upcomingSection(context, upcomingRows),
                ),
              if (rows.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _lives.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.live_tv_outlined,
                                  size: 44,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  UiText.t(context, 'Belum ada live'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _noResultsState(context),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    padding,
                    4,
                    padding,
                    120,
                  ),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: spacing,
                      mainAxisExtent: extent,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _liveCard(context, rows[index]),
                      childCount: rows.length,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchAndFilters(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chips = <(String, String)>[
      ('all', 'Semua'),
      ('following', 'Diikuti'),
      ('nearby', 'Sekitar'),
      ('popular', 'Populer'),
      ('promo', 'Promo'),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: UiText.t(context, 'Cari live atau produk…'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
              isDense: true,
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: chips.length,
            separatorBuilder: (_, __) => const SizedBox(width: 7),
            itemBuilder: (context, index) {
              final item = chips[index];
              final selected = _filter == item.$1;
              final count = item.$1 == 'following'
                  ? _lives.where((live) => live['is_following'] == true).length
                  : item.$1 == 'nearby'
                      ? _lives.where(_isNearby).length
                      : item.$1 == 'promo'
                          ? _lives.where(_isPromo).length
                          : _lives.length;
              return ChoiceChip(
                selected: selected,
                onSelected: (_) => setState(() => _filter = item.$1),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  '${UiText.t(context, item.$2)} ($count)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color:
                        selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                ),
                selectedColor: scheme.primary,
                backgroundColor: scheme.surfaceContainerHighest,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAny = _lives.isNotEmpty || _upcoming.isNotEmpty;
    final hasData = !_loading && _error == null && hasAny;
    final rows = _visibleLives();
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Live sekarang')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: scheme.outlineVariant),
        ),
      ),
      floatingActionButton: hasData
          ? FloatingActionButton.extended(
              heroTag: 'live-start-fab',
              onPressed: _startLive,
              icon: const Icon(Icons.videocam_outlined),
              label: Text(UiText.t(context, 'Mulai Live')),
            )
          : null,
      body: _loading
          ? _skeletonGrid(context)
          : _error != null && !hasAny
              ? _errorState(context)
              : !hasAny
                  ? _emptyState(context)
                  : Column(
                      children: [
                        if (_lives.isNotEmpty) _searchAndFilters(context),
                        Expanded(child: _liveContent(context, rows)),
                      ],
                    ),
    );
  }
}
