import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/follow_button.dart';
import 'account_profile_route.dart';

/// Followers / following list for an account, opened from the profile stats.
class FollowListScreen extends StatelessWidget {
  const FollowListScreen({
    super.key,
    required this.accountId,
    this.initialTab = 0,
  });

  final int accountId;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(UiText.t(context, 'Profil')),
          bottom: TabBar(
            tabs: [
              Tab(text: UiText.t(context, 'Pengikut')),
              Tab(text: UiText.t(context, 'Mengikuti')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _FollowList(accountId: accountId, type: 'followers'),
            _FollowList(accountId: accountId, type: 'following'),
          ],
        ),
      ),
    );
  }
}

class _FollowList extends StatefulWidget {
  const _FollowList({required this.accountId, required this.type});

  final int accountId;
  final String type;

  @override
  State<_FollowList> createState() => _FollowListState();
}

class _FollowListState extends State<_FollowList> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'accounts/${widget.accountId}/${widget.type}',
        query: {'limit': '100'},
      );
      if (!mounted) return;
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _rows = rows;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(context, error);
      });
    }
  }

  void _applyFollow(int accountId, Map<String, dynamic> result) {
    if (!mounted) return;
    setState(() {
      for (final row in _rows) {
        if (row['account_id'] != accountId) continue;
        row['is_following'] = result['is_following'] == true;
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
    final scheme = Theme.of(context).colorScheme;
    final token = context.read<AuthStore>().api.accessToken;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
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
              FilledButton.tonalIcon(
                onPressed: _load,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(UiText.t(context, 'Muat ulang')),
              ),
            ],
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            UiText.t(
              context,
              widget.type == 'followers'
                  ? 'Belum ada pengikut'
                  : 'Belum ada yang diikuti',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: _rows.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: 62,
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
        itemBuilder: (context, index) {
          final account = _rows[index];
          final id = account['account_id'] as int? ?? 0;
          final type = account['type_code'] as String?;
          return InkWell(
            onTap: () => _open(account),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                accountName(account),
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
                              const Icon(
                                Icons.verified,
                                size: 13,
                                color: Color(0xFF16A34A),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '@${account['handle'] ?? ''} · ${businessTypeName(context, type, '${account['type_label'] ?? ''}')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (account['is_self'] != true) ...[
                    const SizedBox(width: 8),
                    FollowButton(
                      accountId: id,
                      initialFollowing: account['is_following'] == true,
                      onChanged: (result) => _applyFollow(id, result),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
