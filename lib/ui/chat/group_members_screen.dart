import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import 'add_member_sheet.dart';

/// Standalone list of a group's members with add/remove actions.
class GroupMembersScreen extends StatefulWidget {
  const GroupMembersScreen({
    super.key,
    required this.conversationId,
    this.initial,
  });

  final int conversationId;
  final Map<String, dynamic>? initial;

  @override
  State<GroupMembersScreen> createState() => _GroupMembersScreenState();
}

class _GroupMembersScreenState extends State<GroupMembersScreen> {
  Map<String, dynamic>? _conversation;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _conversation = widget.initial;
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('conversations/${widget.conversationId}');
      if (!mounted) return;
      final conversation = data is Map ? data['conversation'] : null;
      if (conversation is Map) {
        setState(() {
          _conversation = Map<String, dynamic>.from(conversation);
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<Map<String, dynamic>> get _members {
    final raw = _conversation?['members'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  bool get _isOwner {
    final myId = context.read<AuthStore>().user?['user_id'];
    return _members.any(
        (member) => member['user_id'] == myId && member['role'] == 'owner');
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addMember() async {
    final handles = _members
        .map((member) => '${member['handle'] ?? ''}'.toLowerCase())
        .where((handle) => handle.isNotEmpty)
        .toSet();
    final handle = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddMemberSheet(excludeHandles: handles),
    );
    if (handle == null || handle.isEmpty || !mounted) return;
    await _run(() => context.read<AuthStore>().api.post(
          'conversations/${widget.conversationId}/members',
          {'username': handle},
        ));
  }

  Future<void> _removeMember(Map<String, dynamic> member) async {
    await _run(() => context.read<AuthStore>().api.delete(
          'conversations/${widget.conversationId}/members/${member['user_id']}',
        ));
  }

  @override
  Widget build(BuildContext context) {
    final token = context.read<AuthStore>().api.accessToken;
    final myId = context.read<AuthStore>().user?['user_id'];
    final members = _members;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_outline, size: 20),
            const SizedBox(width: 8),
            Text('${UiText.t(context, 'Anggota')} (${members.length})'),
          ],
        ),
        actions: [
          if (_isOwner)
            IconButton(
              tooltip: UiText.t(context, 'Tambah anggota'),
              icon: const Icon(Icons.person_add_alt_1),
              onPressed: _busy ? null : _addMember,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < members.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 0.5),
            Builder(builder: (context) {
              final member = members[i];
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                child: Row(
                  children: [
                    AccountTypeAvatar(
                      account: {
                        'account_id': member['account_id'],
                        'type_code': 'personal',
                        'display_name': member['display_name'],
                        'handle': member['handle'],
                        'avatar_media_id': member['avatar_media_id'],
                        'is_online': member['is_online'] == true,
                      },
                      radius: 20,
                      token: token,
                      showBadge: false,
                      showStatusDot: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${member['display_name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '@${member['handle'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontSize: 11.5, height: 1.15),
                          ),
                        ],
                      ),
                    ),
                    if (_isOwner &&
                        member['user_id'] != myId &&
                        member['role'] != 'owner')
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 36, minHeight: 36),
                        onPressed:
                            _busy ? null : () => _removeMember(member),
                        icon: const Icon(Icons.person_remove_outlined, size: 20),
                        tooltip: UiText.t(context, 'Keluarkan'),
                      ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
