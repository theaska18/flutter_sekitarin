import 'package:provider/provider.dart';

import '../../state/auth_store.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../widgets/fluent/app_scaffold.dart';
import '../theme.dart';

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
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_alt_outlined, size: 20),
            const SizedBox(width: 8),
            Text('${l10n.groupMapActiveMembers} (${locations.length})'),
          ],
        )), body: locations.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 120),
                Icon(
                  Icons.location_off_outlined,
                  size: 44,
                  color: _schemeOf(context).onSurfaceVariant,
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
                  const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
              itemBuilder: (context, index) {
                final item = locations[index];
                final name = '${item['display_name'] ?? ''}';
                final isMe = item['user_id'] == myUserId;
                return GestureDetector(onTap: () => Navigator.of(context).pop({
                    'user_id': item['user_id'],
                    'action': 'focus',
                  }), child: Padding(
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
                          _iconBtn(tooltip: l10n.groupMapDirections, visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints(
                                minWidth: 38, minHeight: 38), icon: const Icon(Icons.directions_outlined), onPressed: () => Navigator.of(context).pop({
                              'user_id': item['user_id'],
                              'action': 'directions',
                            })),
                      ],
                    ),
                  ));
              },
            ));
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


Widget _iconBtn({
  BoxConstraints? constraints, required Widget icon, VoidCallback? onPressed, EdgeInsetsGeometry? padding, String? tooltip, VisualDensity? visualDensity,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}
