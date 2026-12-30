import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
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
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Row(
            children: [
              Expanded(
                child: ToggleButton(
                  checked: _tabIndex == 0,
                  onChanged: (_) => setState(() => _tabIndex = 0),
                  child: Text(
                    _tabLabel('Pengikut', widget.followersCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: ToggleButton(
                  checked: _tabIndex == 1,
                  onChanged: (_) => setState(() => _tabIndex = 1),
                  child: Text(
                    _tabLabel('Mengikuti', widget.followingCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = math.min(constraints.maxWidth, 800.0);
              final side = math.max(0.0, (constraints.maxWidth - width) / 2);
              return Padding(
                padding: EdgeInsets.fromLTRB(side + 12, 8, side + 12, 4),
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
              key: ValueKey('${_tabIndex}_$_query'),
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

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final token = context.read<AuthStore>().api.accessToken;
    if (_loading) {
      return const Center(child: ProgressRing());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Button(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.refresh_rounded, size: 18),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Muat ulang')),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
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
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    final showFooter = _hasMore || _loadingMore;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 800.0);
        final side = math.max(0.0, (constraints.maxWidth - width) / 2);
        return _Refreshable(
          onRefresh: _load,
          child: ListView.separated(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(side, 6, side, 6),
            itemCount: visibleRows.length + (showFooter ? 1 : 0),
            separatorBuilder: (_, __) => Divider(),
            itemBuilder: (context, index) {
              if (index >= visibleRows.length) {
                return Padding(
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
                                const Icon(Icons.expand_more_rounded, size: 18),
                                const SizedBox(width: 6),
                                Text(
                                  UiText.t(context, 'Muat lagi'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                  ),
                );
              }
              final account = visibleRows[index];
              final id = account['account_id'] as int? ?? 0;
              final type = account['type_code'] as String?;
              final name = accountName(account);
              final handle = '${account['handle'] ?? ''}';
              final typeLabel = businessTypeName(
                context,
                type,
                '${account['type_label'] ?? ''}',
              );
              final showType = type != null && type != 'personal';
              final displayLine = showType
                  ? '@$handle · $typeLabel'
                  : '@$handle';
              final semanticLabel = showType
                  ? '$name, @$handle, $typeLabel'
                  : '$name, @$handle';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        button: true,
                        label: semanticLabel,
                        excludeSemantics: true,
                        onTap: () => _open(account),
                        child: GestureDetector(
                          onTap: () => _open(account),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            child: Row(
                              children: [
                                AccountTypeAvatar(
                                  account: account,
                                  radius: 19,
                                  token: token,
                                  showBadge: true,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                              Icons.verified,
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
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: scheme.onSurfaceVariant,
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
                    ),
                    if (account['is_self'] != true)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: FollowButton(
                          accountId: id,
                          initialFollowing: account['is_following'] == true,
                          showUndo: widget.type != 'following',
                          onChanged: (result) => _applyFollow(id, result),
                        ),
                      ),
                  ],
                ),
              );
            },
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

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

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
