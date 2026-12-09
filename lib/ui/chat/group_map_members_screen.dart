import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_store.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';

/// Standalone list of group members that currently share their live location.
///
/// Pops with `{'user_id': id, 'action': 'focus' | 'directions'}` so the map can
/// react after the page closes.
class GroupMapMembersScreen extends StatelessWidget {
  const GroupMapMembersScreen({
    super.key,
    required this.locations,
    required this.myUserId,
  });

  final List<Map<String, dynamic>> locations;
  final int? myUserId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final token = context.read<AuthStore>().api.accessToken;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_alt_outlined, size: 20),
            const SizedBox(width: 8),
            Text('${l10n.groupMapActiveMembers} (${locations.length})'),
          ],
        ),
      ),
      body: locations.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 120),
                Icon(
                  Icons.location_off_outlined,
                  size: 44,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    l10n.groupMapNoActiveMembers,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            )
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: locations.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, thickness: 0.5),
              itemBuilder: (context, index) {
                final item = locations[index];
                final name = '${item['display_name'] ?? ''}';
                final isMe = item['user_id'] == myUserId;
                return InkWell(
                  onTap: () => Navigator.of(context).pop({
                    'user_id': item['user_id'],
                    'action': 'focus',
                  }),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
                    child: Row(
                      children: [
                        AccountTypeAvatar(
                          account: {
                            'account_id': item['user_id'],
                            'type_code': 'personal',
                            'display_name': name,
                            'avatar_media_id': item['avatar_media_id'],
                            'is_online': true,
                          },
                          radius: 20,
                          token: token,
                          showBadge: false,
                          showStatusDot: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isMe
                                    ? '${UiText.t(context, 'Kamu')} • $name'
                                    : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '@${item['handle'] ?? ''} · '
                                '${timeAgo(item['updated_at'])}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isMe)
                          IconButton(
                            tooltip: l10n.groupMapDirections,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 38, minHeight: 38),
                            icon: const Icon(Icons.directions_outlined),
                            onPressed: () => Navigator.of(context).pop({
                              'user_id': item['user_id'],
                              'action': 'directions',
                            }),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
