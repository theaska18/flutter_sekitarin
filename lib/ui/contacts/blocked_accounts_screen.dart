import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/social_events.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';

/// Lists the accounts the signed-in user blocked, with an unblock action.
///
/// Blocks are person-level on the server: blocking a business account also
/// blocks that person's personal account (and vice versa), so this list shows
/// one row per blocked person.
class BlockedAccountsScreen extends StatefulWidget {
  const BlockedAccountsScreen({super.key});

  @override
  State<BlockedAccountsScreen> createState() => _BlockedAccountsScreenState();
}

class _BlockedAccountsScreenState extends State<BlockedAccountsScreen> {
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
      final data = await context.read<AuthStore>().api.get('blocks');
      if (!mounted) return;
      final list = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      // One row per person: prefer their personal account when present.
      final byUser = <int, Map<String, dynamic>>{};
      for (final row in list) {
        final userId = row['user_id'] is int
            ? row['user_id'] as int
            : (row['account_id'] as int? ?? 0);
        final existing = byUser[userId];
        if (existing == null ||
            (row['type_code'] == 'personal' &&
                existing['type_code'] != 'personal')) {
          byUser[userId] = row;
        }
      }
      setState(() {
        _rows = byUser.values.toList();
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unblock(Map<String, dynamic> account) async {
    final accountId = account['account_id'];
    if (accountId is! int) return;
    final name = '${account['display_name'] ?? account['handle'] ?? ''}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Buka blokir akun ini?')),
        content: Text(
          '$name\n${UiText.t(dialogContext, 'Akun ini akan bisa mengirim pesan lagi.')}',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.lock_open, size: 18),
            label: Text(UiText.t(dialogContext, 'Buka blokir')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete('blocks/$accountId');
      if (!mounted) return;
      setState(() => _rows.removeWhere(
            (item) => item['account_id'] == account['account_id'],
          ));
      notifyBlockedAccountsChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Blokir dibatalkan'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final token = context.read<AuthStore>().api.accessToken;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 20),
            const SizedBox(width: 8),
            Text('${UiText.t(context, 'Kontak diblokir')} (${_rows.length})'),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    children: [
                      const SizedBox(height: 140),
                      Center(child: Text(_error!)),
                    ],
                  )
                : _rows.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 120),
                          Icon(
                            Icons.block,
                            size: 48,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Center(
                            child: Text(
                              UiText.t(context, 'Belum ada kontak yang diblokir'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Center(
                            child: Text(
                              UiText.t(
                                context,
                                'Akun yang Anda blokir akan tampil di sini.',
                              ),
                              style: const TextStyle(fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: _rows.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, thickness: 0.5),
                        itemBuilder: (context, index) {
                          final account = _rows[index];
                          final type = account['type_code'] as String?;
                          return ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            contentPadding:
                                const EdgeInsets.only(left: 10, right: 2),
                            leading: AccountTypeAvatar(
                              account: account,
                              radius: 20,
                              token: token,
                              showStatusDot: false,
                              backgroundColor:
                                  typeColor(type).withValues(alpha: 0.15),
                              foregroundColor: typeColor(type),
                            ),
                            title: Text(
                              '${account['display_name'] ?? account['handle'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '@${account['handle'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                visualDensity: VisualDensity.compact,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => _unblock(account),
                              icon: const Icon(Icons.lock_open, size: 18),
                              label: Text(UiText.t(context, 'Buka blokir')),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
