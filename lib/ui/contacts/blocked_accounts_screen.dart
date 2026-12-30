import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/social_events.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_dialog.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../theme.dart';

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
    final confirmed = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Buka blokir akun ini?')),
        content: Text(
          '$name\n${UiText.t(dialogContext, 'Akun ini akan bisa mengirim pesan lagi.')}',
        ),
        actions: [
          Button(
            style: _buttonStyle(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          FilledButton(style: _buttonStyle(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ), onPressed: () => Navigator.of(dialogContext).pop(true), child: _btnChild(const Icon(Icons.lock_open, size: 18), Text(UiText.t(dialogContext, 'Buka blokir')))),
        ],
      ));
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

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final token = context.read<AuthStore>().api.accessToken;
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 20),
            const SizedBox(width: 8),
            Text('${UiText.t(context, 'Kontak diblokir')} (${_rows.length})'),
          ],
        )), body: _FluentRefresh(onRefresh: _load, child: _loading
            ? const Center(child: ProgressRing())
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
                            const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
                        itemBuilder: (context, index) {
                          final account = _rows[index];
                          final type = account['type_code'] as String?;
                          return ListTile(contentPadding:
                                const EdgeInsets.only(left: 10, right: 2), leading: AccountTypeAvatar(
                              account: account,
                              radius: 20,
                              token: token,
                              showStatusDot: false,
                              backgroundColor:
                                  typeColor(context, type).withValues(alpha: 0.15),
                              foregroundColor: typeColor(context, type),
                            ), title: Text(
                              '${account['display_name'] ?? account['handle'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ), subtitle: Text(
                              '@${account['handle'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ), trailing: Button(style: _buttonStyle(
                                minimumSize: const Size(0, 44),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ), onPressed: () => _unblock(account), child: _btnChild(const Icon(Icons.lock_open, size: 18), Text(UiText.t(context, 'Buka blokir')))));
                        },
                      )));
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


ButtonStyle _buttonStyle({
  Size? minimumSize, EdgeInsetsGeometry? padding,
}) {
  return ButtonStyle(
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
  );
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
