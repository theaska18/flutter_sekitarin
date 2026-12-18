import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../../state/auth_store.dart';
import '../../state/search_focus.dart';
import '../../state/social_events.dart';
import '../calls/call_status_screen.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../orders/provider_screen.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_search_field.dart';
import '../widgets/block_account_action.dart';
import '../widgets/highlight_text.dart';
import '../widgets/inline_message.dart';
import 'add_contact_screen.dart';
import 'blocked_accounts_screen.dart';
import '../widgets/app_dialog.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<Map<String, dynamic>> _contacts = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _filterFocus = FocusNode();
  final Set<int> _newIds = <int>{};
  Timer? _newBadgeTimer;
  String _query = '';

  @override
  void initState() {
    super.initState();
    blockedAccountsRevision.addListener(_onBlocksChanged);
    _load();
  }

  void _onBlocksChanged() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    blockedAccountsRevision.removeListener(_onBlocksChanged);
    _newBadgeTimer?.cancel();
    if (searchFocusMode.value) searchFocusMode.value = false;
    _filterFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (!mounted) return;
      setState(() {
        _error = null;
        _contacts = data is Map && data['data'] is List
            ? (data['data'] as List).whereType<Map>().map((item) {
                final account = item['account'] is Map
                    ? Map<String, dynamic>.from(item['account'] as Map)
                    : Map<String, dynamic>.from(item);
                account['contact_id'] = item['contact_id'];
                account['alias'] = item['alias'];
                return account;
              }).toList()
            : [];
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBlocked() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const BlockedAccountsScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _addContact() async {
    final addedId = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(builder: (_) => const AddContactScreen()),
    );
    if (!mounted) return;
    if (addedId is int) {
      // Clear the filter so the new contact is visible at the very top.
      _searchController.clear();
      setState(() => _query = '');
    }
    await _load();
    if (!mounted || addedId is! int) return;
    setState(() => _newIds.add(addedId));
    _newBadgeTimer?.cancel();
    _newBadgeTimer = Timer(const Duration(seconds: 60), () {
      if (mounted) setState(() => _newIds.clear());
    });
  }

  List<Map<String, dynamic>> get _visibleContacts {
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? List<Map<String, dynamic>>.from(_contacts)
        : _contacts.where((account) {
            return '${account['alias'] ?? ''} '
                    '${account['display_name'] ?? ''} '
                    '${account['handle'] ?? ''}'
                .toLowerCase()
                .contains(query);
          }).toList();
    if (_newIds.isEmpty) return filtered;
    // Newly added contacts stay first until the badge expires.
    return [
      ...filtered.where((item) => _newIds.contains(item['account_id'])),
      ...filtered.where((item) => !_newIds.contains(item['account_id'])),
    ];
  }

  Future<void> _open(Map<String, dynamic> account) async {
    final accountId = account['account_id'];
    if (accountId is! int) return;
    if (account['type_code'] == 'personal') {
      await openAccountProfile(
        context,
        accountId,
        initialName: '${account['display_name'] ?? ''}',
      );
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProviderScreen(
            accountId: accountId,
            initialName: '${account['display_name'] ?? ''}',
          ),
        ),
      );
    }
    if (mounted) await _load();
  }

  Future<void> _message(Map<String, dynamic> account) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final auth = context.read<AuthStore>();
      final data = await auth.api.post('conversations', {
        'type': 'direct',
        'account_id': account['account_id'],
        if (auth.personalAccountId != null)
          'my_account_id': auth.personalAccountId,
      });
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _call(Map<String, dynamic> account, String kind) async {
    if (_busy) return;
    final accountId = account['account_id'];
    if (accountId is! int) return;
    setState(() => _busy = true);
    try {
      final result = await CallService.instance.startDirectCall(
        accountId: accountId,
        kind: kind,
      );
      if (result == null) {
        if (mounted) {
          showErrorSnack(
            context,
            UiText.t(context, 'Panggilan tidak dapat dimulai.'),
          );
        }
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CallStatusScreen(
            call: result['call'] as Map<String, dynamic>,
            jitsi: result['jitsi'] as Map<String, dynamic>,
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _blockContact(Map<String, dynamic> account) async {
    final accountId = account['account_id'];
    if (accountId is! int) return;
    final name = '${account['alias'] ?? account['display_name'] ?? ''}';
    final blocked = await blockAccountWithConfirmation(
      context,
      accountId,
      name: name,
    );
    if (!blocked || !mounted) return;
    setState(() {
      _contacts.removeWhere((item) => item['account_id'] == accountId);
      _newIds.remove(accountId);
    });
  }

  Future<void> _deleteContact(Map<String, dynamic> account) async {
    final contactId = account['contact_id'];
    if (contactId is! int) return;
    final fallbackName = UiText.t(context, 'kontak ini');
    final name =
        '${account['alias'] ?? account['display_name'] ?? fallbackName}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus kontak?')),
        content: Text(
          UiText.t(
            dialogContext,
            '{0} akan dihapus dari daftar kontak.',
            [name],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete('contacts/$contactId');
      if (mounted) await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _compactAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
    );
  }

  @override
  Widget build(BuildContext context) {
    final token = context.read<AuthStore>().api.accessToken;
    final contacts = _visibleContacts;
    return ValueListenableBuilder<bool>(
      valueListenable: searchFocusMode,
      builder: (context, focused, _) {
        return Scaffold(
          appBar: focused
              ? null
              : AppBar(
                  titleSpacing: 0,
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.contacts_outlined, size: 20),
                      const SizedBox(width: 8),
                      Text('${UiText.t(context, 'Kontak')} (${_contacts.length})'),
                    ],
                  ),
                  actionsPadding: const EdgeInsets.only(right: 4),
                  actions: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 40),
                      tooltip: UiText.t(context, 'Kontak diblokir'),
                      icon: const Icon(Icons.block),
                      onPressed: _openBlocked,
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 40),
                      tooltip: UiText.t(context, 'Tambah'),
                      icon: const Icon(Icons.person_add_alt_1),
                      onPressed: _addContact,
                    ),
                  ],
                ),
          body: SafeArea(
            top: true,
            child: ReadableWidth(
              maxWidth: 680,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: AppSearchField(
                      controller: _searchController,
                      hint: UiText.t(context, 'Cari nama atau username…'),
                      focusNode: _filterFocus,
                      showClear: _query.isNotEmpty,
                      onClear: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      onChanged: (value) =>
                          setState(() => _query = value),
                      onFocusChange: (focused) {
                        searchFocusMode.value = focused;
                      },
                    ),
                  ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const SizedBox(height: 120),
                              InlineMessage(_error!, isError: true),
                            ],
                          )
                        : contacts.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 90),
                                  const Icon(Icons.contacts_outlined, size: 48),
                                  const SizedBox(height: 12),
                                  Center(
                                    child: Text(_contacts.isEmpty
                                        ? UiText.t(context, 'Belum ada kontak')
                                        : UiText.t(
                                            context,
                                            'Tidak ada kontak yang cocok',
                                          )),
                                  ),
                                  const SizedBox(height: 4),
                                  Center(
                                    child: Text(
                                      _contacts.isEmpty
                                          ? UiText.t(
                                              context,
                                              'Tambahkan kontak lewat username.',
                                            )
                                          : UiText.t(
                                              context,
                                              'Ubah filter atau tambah kontak baru.',
                                            ),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.only(bottom: 96),
                                itemCount: contacts.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1, thickness: 0.5),
                                itemBuilder: (context, index) {
                                  final account = contacts[index];
                                  final type = account['type_code'] as String?;
                                  final alias = '${account['alias'] ?? ''}';
                                  final isNew =
                                      _newIds.contains(account['account_id']);
                                  return Material(
                                    color: isNew
                                        ? Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                            .withValues(alpha: 0.28)
                                        : Theme.of(context)
                                            .colorScheme
                                            .surface,
                                    child: ListTile(
                                      contentPadding: const EdgeInsets.only(
                                        left: 12,
                                        right: 0,
                                      ),
                                      minVerticalPadding: 4,
                                      visualDensity: VisualDensity.compact,
                                      onTap: () => _open(account),
                                      leading: AccountTypeAvatar(
                                        account: account,
                                        radius: 20,
                                        token: token,
                                        showStatusDot: true,
                                        backgroundColor: typeColor(type)
                                            .withValues(alpha: 0.15),
                                        foregroundColor: typeColor(type),
                                      ),
                                      title: Row(
                                        children: [
                                          Flexible(
                                            child: HighlightText(
                                              alias.isEmpty
                                                  ? '${account['display_name'] ?? ''}'
                                                  : alias,
                                              query: _query,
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
                                              size: 14,
                                              color: Color(0xFF16A34A),
                                            ),
                                          ],
                                        ],
                                      ),
                                      subtitle: Row(
                                        children: [
                                          Flexible(
                                            child: HighlightText(
                                              alias.isEmpty
                                                  ? '@${account['handle'] ?? ''}'
                                                  : '@${account['handle'] ?? ''} • '
                                                      '${account['display_name'] ?? ''}',
                                              query: _query,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11),
                                            ),
                                          ),
                                          if (isNew) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 1,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Text(
                                                UiText.t(context, 'Baru'),
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w700,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _compactAction(
                                            icon: Icons.chat_bubble_outline,
                                            tooltip: UiText.t(
                                              context,
                                              'Kirim pesan',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _message(account),
                                          ),
                                          _compactAction(
                                            icon: Icons.call_outlined,
                                            tooltip: UiText.t(
                                              context,
                                              'Panggilan suara',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _call(account, 'voice'),
                                          ),
                                          _compactAction(
                                            icon: Icons.videocam_outlined,
                                            tooltip: UiText.t(
                                              context,
                                              'Panggilan video',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _call(account, 'video'),
                                          ),
                                          PopupMenuButton<String>(
                                            padding: EdgeInsets.zero,
                                            iconSize: 20,
                                            tooltip: UiText.t(
                                              context,
                                              'Menu kontak',
                                            ),
                                            onSelected: (action) {
                                              if (action == 'delete') {
                                                _deleteContact(account);
                                              } else if (action == 'block') {
                                                _blockContact(account);
                                              }
                                            },
                                            itemBuilder: (_) => [
                                              PopupMenuItem<String>(
                                                height: 40,
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                                value: 'block',
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.block,
                                                      size: 18,
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Text(
                                                      UiText.t(
                                                        context,
                                                        'Blokir pengguna',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem<String>(
                                                height: 40,
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.person_remove_alt_1,
                                                      size: 18,
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Text(
                                                      UiText.t(
                                                        context,
                                                        'Hapus kontak',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
            ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
