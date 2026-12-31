import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/social_events.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_dialog.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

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
    final token = context.read<AuthStore>().api.accessToken;
    final type = account['type_code'] as String?;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dTheme = FluentTheme.of(dialogContext);
        return AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Buka blokir akun ini?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AccountTypeAvatar(
                    account: account,
                    radius: 17,
                    token: token,
                    showStatusDot: false,
                    backgroundColor: Color.alphaBlend(
                      typeColor(dialogContext, type).withValues(alpha: 0.16),
                      dTheme.menuColor,
                    ),
                    foregroundColor: typeColor(dialogContext, type),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${account['display_name'] ?? account['handle'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '@${account['handle'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: dTheme.resources.textFillColorSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                UiText.t(
                  dialogContext,
                  'Akun ini akan bisa mengirim pesan lagi.',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.3,
                  color: dTheme.resources.textFillColorSecondary,
                ),
              ),
            ],
          ),
          actions: [
            SizedBox(
              height: 34,
              child: Button(
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 14),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(
                  UiText.t(dialogContext, 'Batal'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            SizedBox(
              height: 34,
              child: FilledButton(
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 12),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: _btnChild(
                  const Icon(FluentIcons.unlock, size: 15),
                  Text(
                    UiText.t(dialogContext, 'Buka blokir'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete('blocks/$accountId');
      if (!mounted) return;
      setState(() => _rows.removeWhere(
            (item) => item['account_id'] == account['account_id'],
          ));
      notifyBlockedAccountsChanged();
      showAppToast(context, UiText.t(context, 'Blokir dibatalkan'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _row(BuildContext context, Map<String, dynamic> account, String? token) {
    final theme = FluentTheme.of(context);
    final type = account['type_code'] as String?;
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    final primary = theme.accentColor.defaultBrushFor(theme.brightness);
    return Container(
      height: 46,
      padding: const EdgeInsetsDirectional.only(start: 8, end: 8),
      child: Row(
        children: [
          AccountTypeAvatar(
            account: account,
            radius: 17,
            token: token,
            showStatusDot: false,
            backgroundColor:
                Color.alphaBlend(typeColor(context, type).withValues(alpha: 0.16), panel),
            foregroundColor: typeColor(context, type),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${account['display_name'] ?? account['handle'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '@${account['handle'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 32,
            child: Button(
              onPressed: () => _unblock(account),
              style: ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(
                  Color.alphaBlend(
                    primary.withValues(alpha: 0.12),
                    panel,
                  ),
                ),
                foregroundColor: WidgetStatePropertyAll(primary),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
              child: _btnChild(
                const Icon(FluentIcons.unlock, size: 14),
                Text(
                  UiText.t(context, 'Buka blokir'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _listPanel(BuildContext context, String? token) {
    final theme = FluentTheme.of(context);
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    final outline = theme.resources.dividerStrokeColorDefault;
    final children = <Widget>[];
    for (var i = 0; i < _rows.length; i++) {
      if (i > 0) {
        children.add(Divider(
          size: 1,
          style: DividerThemeData(
            thickness: 0.5,
            decoration: BoxDecoration(color: outline),
          ),
        ));
      }
      children.add(_row(context, _rows[i], token));
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Container(
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  theme.resources.controlFillColorDefault,
                  theme.micaBackgroundColor,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(FluentIcons.blocked, size: 24, color: muted),
            ),
            const SizedBox(height: 10),
            Text(
              UiText.t(context, 'Belum ada kontak yang diblokir'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              UiText.t(
                context,
                'Akun yang Anda blokir akan tampil di sini.',
              ),
              style: TextStyle(fontSize: 12, color: muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorState(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              FluentIcons.cloud,
              size: 38,
              color: theme.resources.textFillColorSecondary,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: FilledButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _load();
                },
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 14),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                child: Text(
                  UiText.t(context, 'Coba lagi'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final token = context.read<AuthStore>().api.accessToken;
    return AppScaffold(
      backgroundColor: theme.micaBackgroundColor,
      appBar: AppBar(
        leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.blocked, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${UiText.t(context, 'Kontak diblokir')} (${_rows.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: _FluentRefresh(
        onRefresh: _load,
        child: _loading
            ? const Center(child: ProgressRing())
            : _error != null
                ? _errorState(context)
                : _rows.isEmpty
                    ? _emptyState(context)
                    : ListView(
                        padding: EdgeInsets.zero,
                        children: [_listPanel(context, token)],
                      ),
      ),
    );
  }
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}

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
