import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_search_field.dart';
import '../widgets/highlight_text.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/follow_button.dart';
import 'account_profile_route.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Followers / following list for an account, opened from the profile stats.
class FollowListScreen extends StatefulWidget {
  const FollowListScreen({
    super.key,
    required this.accountId,
    this.initialTab = 0,
    this.accountName,
    this.followersCount,
    this.followingCount,
  });

  final int accountId;
  final int initialTab;
  final String? accountName;
  final int? followersCount;
  final int? followingCount;

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  late int _tabIndex = widget.initialTab.clamp(0, 1);
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _tabLabel(String base, int? count) {
    final label = UiText.t(context, base);
    return count == null ? label : '$label ($count)';
  }

  Widget _tabButton(int index, String label) {
    final selected = _tabIndex == index;
    final theme = FluentTheme.of(context);
    final foreground = selected
        ? theme.accentColor.basedOnLuminance()
        : theme.resources.textFillColorPrimary;
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      foregroundColor: WidgetStatePropertyAll(foreground),
    );
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          index == 0 ? FluentIcons.people : FluentIcons.add_friend,
          size: 15,
          color: foreground,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: foreground,
            ),
          ),
        ),
      ],
    );
    final onPressed = () => setState(() => _tabIndex = index);
    return selected
        ? FilledButton(onPressed: onPressed, style: style, child: child)
        : Button(onPressed: onPressed, style: style, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final activeLabel = UiText.t(
      context,
      _tabIndex == 0 ? 'Pengikut' : 'Mengikuti',
    );
    final owner = (widget.accountName ?? '').trim();
    final title = owner.isEmpty ? activeLabel : '$activeLabel · $owner';
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _tabButton(
                          0,
                          _tabLabel('Pengikut', widget.followersCount),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _tabButton(
                          1,
                          _tabLabel('Mengikuti', widget.followingCount),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = math.min(constraints.maxWidth, 720.0);
              final side = math.max(0.0, (constraints.maxWidth - width) / 2);
              return Padding(
                padding: EdgeInsets.fromLTRB(side + 12, 6, side + 12, 4),
                child: AppSearchField(
                  controller: _search,
                  hint: UiText.t(context, 'Cari nama atau username…'),
                  showClear: _query.isNotEmpty,
                  onClear: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  onChanged: (value) => setState(() => _query = value),
                ),
              );
            },
          ),
          Expanded(
            child: _FollowList(
              key: ValueKey(_tabIndex),
              accountId: widget.accountId,
              type: _tabIndex == 0 ? 'followers' : 'following',
              query: _query,
            ),
          ),
        ],
      ),
    );
  }
}

class _FollowList extends StatefulWidget {
  const _FollowList({
    super.key,
    required this.accountId,
    required this.type,
    required this.query,
  });

  final int accountId;
  final String type;
  final String query;

  @override
  State<_FollowList> createState() => _FollowListState();
}

class _FollowListState extends State<_FollowList> {
  static const int _pageSize = 50;
  final ScrollController _scroll = ScrollController();
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void didUpdateWidget(covariant _FollowList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 250), () {
        if (!mounted) return;
        setState(() {
          _loadingMore = false;
          _hasMore = false;
          _error = null;
        });
        _load();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || !_hasMore || _loadingMore) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 320) {
      _fetchMore();
    }
  }

  Future<void> _load() async {
    await _fetch(append: false);
  }

  Future<void> _fetchMore() async {
    await _fetch(append: true);
  }

  Future<void> _fetch({required bool append}) async {
    if (append) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else if (_rows.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final q = widget.query.trim();
      final query = <String, String>{
        'limit': '$_pageSize',
        'offset': '${append ? _nextOffset : 0}',
      };
      if (q.isNotEmpty) query['q'] = q;
      final data = await context.read<AuthStore>().api.get(
        'accounts/${widget.accountId}/${widget.type}',
        query: query,
      );
      if (!mounted) return;
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];
      final hasMore = data is Map && data['has_more'] == true;
      final nextOffset = data is Map && data['next_offset'] is num
          ? (data['next_offset'] as num).toInt()
          : (append ? _nextOffset : 0) + rows.length;
      setState(() {
        if (append) {
          final known = _rows.map((item) => item['account_id']).toSet();
          _rows.addAll(
            rows.where((item) => !known.contains(item['account_id'])),
          );
        } else {
          _rows = rows;
        }
        _nextOffset = nextOffset;
        _hasMore = hasMore;
        _error = null;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (append) {
        setState(() => _loadingMore = false);
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _loadingMore = false;
          _error = apiErrorMessage(context, error);
        });
      }
    }
  }

  void _applyFollow(int accountId, Map<String, dynamic> result) {
    if (!mounted) return;
    final following = result['is_following'] == true;
    if (widget.type == 'following' && !following) {
      final index = _rows.indexWhere((row) => row['account_id'] == accountId);
      if (index >= 0) {
        late Map<String, dynamic> removed;
        setState(() {
          removed = _rows.removeAt(index);
        });
        final api = context.read<AuthStore>().api;
        final auth = context.read<AuthStore>();
        _showUndoBar(
          context,
          message: UiText.t(context, 'Berhenti mengikuti.'),
          actionLabel: UiText.t(context, 'Urungkan'),
          onAction: () async {
            try {
              final data = await api.post('accounts/$accountId/follow');
              final map = Map<String, dynamic>.from(data);
              if (mounted) {
                setState(() {
                  final restored = Map<String, dynamic>.from(removed);
                  restored['is_following'] = true;
                  if (map['followers_count'] is num) {
                    restored['followers_count'] = map['followers_count'];
                  }
                  if (map['following_count'] is num) {
                    restored['following_count'] = map['following_count'];
                  }
                  final at = index.clamp(0, _rows.length);
                  _rows.insert(at, restored);
                });
              }
              await auth.refresh();
            } catch (error) {
              if (mounted) showErrorSnack(context, error);
            }
          },
        );
      }
      return;
    }
    setState(() {
      for (final row in _rows) {
        if (row['account_id'] != accountId) continue;
        row['is_following'] = following;
        if (result['followers_count'] is num) {
          row['followers_count'] = result['followers_count'];
        }
        if (result['following_count'] is num) {
          row['following_count'] = result['following_count'];
        }
      }
    });
  }

  Future<void> _open(Map<String, dynamic> account) async {
    final id = account['account_id'];
    if (id is! int) return;
    await openAccountProfile(
      context,
      id,
      initialName: account['display_name'] as String?,
    );
    if (mounted) await _load();
  }

  Widget _skeletonRow(BuildContext context) {
    final color = FluentTheme.of(context).resources.controlFillColorSecondary;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              bar(120, 12),
              const SizedBox(height: 6),
              bar(86, 10),
            ],
          ),
        ),
      ],
    );
  }

  Widget _errorState(BuildContext context, String message) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.cloud_not_synced, size: 34, color: secondary),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: secondary),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 16),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Muat ulang')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, String message, bool search) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                search ? FluentIcons.search : FluentIcons.people,
                size: 23,
                color: accent,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: theme.resources.textFillColorPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountRow(
    BuildContext context,
    Map<String, dynamic> account, {
    required String? token,
    required Color muted,
    required bool gridCard,
  }) {
    final theme = FluentTheme.of(context);
    final id = account['account_id'] as int? ?? 0;
    final type = account['type_code'] as String?;
    final isSelf = account['is_self'] == true;
    final name = isSelf ? UiText.t(context, 'Kamu') : accountName(account);
    final handle = '${account['handle'] ?? ''}';
    final typeLabel = businessTypeName(
      context,
      type,
      '${account['type_label'] ?? ''}',
    );
    final showType = type != null && type != 'personal';
    final displayLine = showType ? '@$handle · $typeLabel' : '@$handle';
    final semanticLabel = showType
        ? '$name, @$handle, $typeLabel'
        : '$name, @$handle';
    final row = Row(
      children: [
        Expanded(
          child: Semantics(
            container: true,
            button: true,
            label: semanticLabel,
            excludeSemantics: true,
            onTap: () => _open(account),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(account),
              child: Padding(
                padding: EdgeInsets.fromLTRB(gridCard ? 8 : 10, 7, 6, 7),
                child: Row(
                  children: [
                    AccountTypeAvatar(
                      account: account,
                      radius: 19,
                      token: token,
                      showBadge: true,
                      showStatusDot: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: HighlightText(
                                  name,
                                  query: widget.query,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (account['verified'] == true) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  FluentIcons.verified_brand,
                                  size: 13,
                                  color: context.sekitar.success,
                                ),
                              ],
                            ],
                          ),
                          HighlightText(
                            displayLine,
                            query: widget.query,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (account['is_self'] != true)
          Padding(
            padding: EdgeInsets.only(right: gridCard ? 8 : 12),
            child: FollowButton(
              accountId: id,
              initialFollowing: account['is_following'] == true,
              showUndo: widget.type != 'following',
              onChanged: (result) => _applyFollow(id, result),
            ),
          ),
      ],
    );
    if (!gridCard) return row;
    return Container(
      decoration: BoxDecoration(
        color: theme.resources.cardBackgroundFillColorDefault,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.resources.dividerStrokeColorDefault
              .withValues(alpha: 0.6),
          width: 0.6,
        ),
      ),
      alignment: Alignment.center,
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final token = context.read<AuthStore>().api.accessToken;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 720 ? 2 : 1;
        final maxWidth = columns == 2 ? 1120.0 : 800.0;
        final width = math.min(constraints.maxWidth, maxWidth);
        final side = math.max(0.0, (constraints.maxWidth - width) / 2);

        if (_loading) {
          if (columns == 2) {
            return GridView.builder(
              padding: EdgeInsets.fromLTRB(side + 8, 8, side + 8, 12),
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 6,
                crossAxisSpacing: 8,
                mainAxisExtent: 62,
              ),
              itemCount: 6,
              itemBuilder: (context, _) => Container(
                decoration: BoxDecoration(
                  color: theme.resources.cardBackgroundFillColorDefault,
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: _skeletonRow(context),
              ),
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(side + 12, 8, side + 12, 12),
            itemCount: 6,
            separatorBuilder: (_, __) => Container(
              height: 0.6,
              color: theme.resources.dividerStrokeColorDefault
                  .withValues(alpha: 0.5),
            ),
            itemBuilder: (context, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _skeletonRow(context),
            ),
          );
        }
        if (_error != null) return _errorState(context, _error!);
        final needle = widget.query.trim().toLowerCase();
        final visibleRows = needle.isEmpty
            ? _rows
            : _rows.where((account) {
                return '${account['display_name'] ?? ''} '
                        '${account['handle'] ?? ''}'
                    .toLowerCase()
                    .contains(needle);
              }).toList();
        if (_rows.isEmpty || visibleRows.isEmpty) {
          final message = needle.isNotEmpty
              ? UiText.t(context, 'Tidak ada akun yang cocok')
              : UiText.t(
                  context,
                  widget.type == 'followers'
                      ? 'Belum ada pengikut'
                      : 'Belum ada yang diikuti',
                );
          return _emptyState(context, message, needle.isNotEmpty);
        }
        final showFooter = _hasMore || _loadingMore;
        final rowCount = visibleRows.length;
        final slivers = <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side + 4, 6, side + 4, 6),
            sliver: columns == 2
                ? SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 8,
                          mainAxisExtent: 62,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _accountRow(
                        context,
                        visibleRows[index],
                        token: token,
                        muted: muted,
                        gridCard: true,
                      ),
                      childCount: rowCount,
                    ),
                  )
                : SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      return Column(
                        children: [
                          _accountRow(
                            context,
                            visibleRows[index],
                            token: token,
                            muted: muted,
                            gridCard: false,
                          ),
                          if (index < rowCount - 1)
                            Container(
                              height: 0.6,
                              margin: const EdgeInsetsDirectional.only(
                                start: 54,
                              ),
                              color: theme.resources.dividerStrokeColorDefault
                                  .withValues(alpha: 0.55),
                            ),
                        ],
                      );
                    }, childCount: rowCount),
                  ),
          ),
          if (showFooter)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: _loadingMore
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: ProgressRing(strokeWidth: 2),
                        )
                      : OutlinedButton(
                          onPressed: _fetchMore,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(FluentIcons.chevron_down, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                UiText.t(context, 'Muat lagi'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ];
        return _Refreshable(
          onRefresh: _load,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: slivers,
          ),
        );
      },
    );
  }
}

void _showUndoBar(
  BuildContext context, {
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
}) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: 16,
      right: 16,
      bottom: 24,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: InfoBar(
            title: Text(message),
            severity: InfoBarSeverity.info,
            onClose: () => entry.remove(),
            action: Button(
              onPressed: () {
                entry.remove();
                onAction();
              },
              child: Text(actionLabel),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  Future<void>.delayed(const Duration(seconds: 5), () {
    if (entry.mounted) entry.remove();
  });
}

class _Refreshable extends StatefulWidget {
  const _Refreshable({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_Refreshable> createState() => _RefreshableState();
}

class _RefreshableState extends State<_Refreshable> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels < -40 && !_busy) _run();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
