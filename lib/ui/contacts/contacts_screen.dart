import 'dart:async';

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
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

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
      FluentPageRoute<void>(builder: (_) => const BlockedAccountsScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _addContact() async {
    final addedId = await Navigator.of(context).push<int>(
      FluentPageRoute<int>(builder: (_) => const AddContactScreen()),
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
        FluentPageRoute<void>(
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
        FluentPageRoute<void>(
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
        FluentPageRoute<void>(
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
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus kontak?')),
        content: Text(
          UiText.t(
            dialogContext,
            '{0} akan dihapus dari daftar kontak.',
            [name],
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ));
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
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 32,
        height: 32,
        child: IconButton(
          icon: Icon(icon, size: 17),
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final token = context.read<AuthStore>().api.accessToken;
    final contacts = _visibleContacts;
    return ValueListenableBuilder<bool>(
      valueListenable: searchFocusMode,
      builder: (context, focused, _) {
        return AppScaffold(backgroundColor: sekitarSolidSurface(context), appBar: focused
              ? null
              : AppBar(leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.contact, size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${UiText.t(context, 'Kontak')} (${_contacts.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ), actions: [
                    Tooltip(
                      message: UiText.t(context, 'Kontak diblokir'),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: IconButton(
                          icon: const Icon(FluentIcons.blocked, size: 18),
                          onPressed: _openBlocked,
                          style: ButtonStyle(
                            padding:
                                const WidgetStatePropertyAll(EdgeInsets.zero),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Tooltip(
                      message: UiText.t(context, 'Tambah'),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: IconButton(
                          icon: const Icon(FluentIcons.add_friend, size: 18),
                          onPressed: _addContact,
                          style: ButtonStyle(
                            padding:
                                const WidgetStatePropertyAll(EdgeInsets.zero),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]), body: SafeArea(
            top: focused,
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
              child: _FluentRefresh(onRefresh: _load, child: _loading
                    ? const Center(child: ProgressRing())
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
                                  const Icon(FluentIcons.contact, size: 48),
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
                                padding: const EdgeInsets.only(bottom: 24),
                                itemCount: contacts.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
                                itemBuilder: (context, index) {
                                  final account = contacts[index];
                                  final type = account['type_code'] as String?;
                                  final alias = '${account['alias'] ?? ''}';
                                  final isNew =
                                      _newIds.contains(account['account_id']);
                                  final scheme = _schemeOf(context);
                                  final bg = isNew
                                      ? Color.alphaBlend(
                                          scheme.primary.withValues(alpha: 0.14),
                                          sekitarSolidSurface(context),
                                        )
                                      : Colors.transparent;
                                  return HoverButton(
                                    onPressed: () => _open(account),
                                    builder: (context, states) => Container(
                                      height: 46,
                                      color: states.isHovered && !isNew
                                          ? FluentTheme.of(context)
                                              .resources
                                              .subtleFillColorSecondary
                                          : bg,
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        right: 0,
                                      ),
                                      child: Row(
                                        children: [
                                          AccountTypeAvatar(
                                            account: account,
                                            radius: 17,
                                            token: token,
                                            showStatusDot: true,
                                            backgroundColor: Color.alphaBlend(
                                              typeColor(context, type)
                                                  .withValues(alpha: 0.16),
                                              FluentTheme.of(context)
                                                  .micaBackgroundColor,
                                            ),
                                            foregroundColor:
                                                typeColor(context, type),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: HighlightText(
                                                        alias.isEmpty
                                                            ? '${account['display_name'] ?? ''}'
                                                            : alias,
                                                        query: _query,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                    if (account['verified'] ==
                                                        true) ...[
                                                      const SizedBox(width: 4),
                                                      Icon(
                                                        FluentIcons.completed,
                                                        size: 13,
                                                        color: context
                                                            .sekitar.success,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: HighlightText(
                                                        alias.isEmpty
                                                            ? '@${account['handle'] ?? ''}'
                                                            : '@${account['handle'] ?? ''} • '
                                                                '${account['display_name'] ?? ''}',
                                                        query: _query,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                        ),
                                                      ),
                                                    ),
                                                    if (isNew) ...[
                                                      const SizedBox(width: 6),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 6,
                                                          vertical: 1,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: scheme.primary,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(20),
                                                        ),
                                                        child: Text(
                                                          UiText.t(
                                                              context, 'Baru'),
                                                          style: TextStyle(
                                                            fontSize: 9,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: scheme
                                                                .onPrimary,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          _compactAction(
                                            icon: FluentIcons.chat,
                                            tooltip: UiText.t(
                                              context,
                                              'Kirim pesan',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _message(account),
                                          ),
                                          _compactAction(
                                            icon: FluentIcons.phone,
                                            tooltip: UiText.t(
                                              context,
                                              'Panggilan suara',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _call(account, 'voice'),
                                          ),
                                          _compactAction(
                                            icon: FluentIcons.video,
                                            tooltip: UiText.t(
                                              context,
                                              'Panggilan video',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _call(account, 'video'),
                                          ),
                                          _ContactMenuButton(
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
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              )),
            ),
                ],
              ),
            ),
          ));
      },
    );
  }
}


class _ContactMenuButton extends StatefulWidget {
  const _ContactMenuButton({required this.tooltip, required this.onSelected});
  final String tooltip;
  final ValueChanged<String> onSelected;
  @override
  State<_ContactMenuButton> createState() => _ContactMenuButtonState();
}

class _ContactMenuButtonState extends State<_ContactMenuButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: Tooltip(
        message: widget.tooltip,
        child: SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
          icon: const Icon(FluentIcons.more_vertical, size: 18),
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          onPressed: () {
            _controller.showFlyout<void>(
              builder: (flyoutContext) => appMenuFlyout(
                items: [
                  MenuFlyoutItem(
                    leading: const Icon(FluentIcons.blocked, size: 16),
                    text: Text(UiText.t(context, 'Blokir pengguna')),
                    onPressed: () {
                      Flyout.of(flyoutContext).close();
                      widget.onSelected('block');
                    },
                  ),
                  MenuFlyoutItem(
                    leading: const Icon(FluentIcons.people_block, size: 16),
                    text: Text(UiText.t(context, 'Hapus kontak')),
                    onPressed: () {
                      Flyout.of(flyoutContext).close();
                      widget.onSelected('delete');
                    },
                  ),
                ],
              ),
            );
          },
        ),
        ),
      ),
    );
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


class _FluentRefresh extends StatefulWidget {
  const _FluentRefresh({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_FluentRefresh> createState() => _FluentRefreshState();
}

class _FluentRefreshState extends State<_FluentRefresh> {
  bool _busy = false;
  Future<void> _trigger() async {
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
        if (!_busy &&
            n is OverscrollNotification &&
            n.overscroll < -30 &&
            n.metrics.pixels <= n.metrics.minScrollExtent + 1) {
          _trigger();
        }
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: const Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
