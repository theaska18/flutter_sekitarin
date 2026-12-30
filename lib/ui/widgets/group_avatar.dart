import 'package:fluent_ui/fluent_ui.dart';

import '../theme.dart';
import 'account_avatar.dart';

/// Group avatar with a small group badge so group chats are visually marked,
/// even when the group has a custom photo.
class GroupAvatar extends StatelessWidget {
  const GroupAvatar({
    super.key,
    required this.mediaId,
    this.token,
    this.radius = 20,
    this.showBadge = true,
  });

  final int? mediaId;
  final String? token;
  final double radius;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    final surface = FluentTheme.of(context).micaBackgroundColor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AccountAvatar(
          account: {'avatar_media_id': mediaId},
          radius: radius,
          token: token,
          fallbackIcon: FluentIcons.people,
          backgroundColor: palette.accent.withValues(alpha: 0.18),
          foregroundColor: palette.accent,
        ),
        if (showBadge)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              padding: EdgeInsets.all(radius * 0.12),
              decoration: BoxDecoration(
                color: palette.info,
                shape: BoxShape.circle,
                border: Border.all(
                  color: surface,
                  width: radius * 0.08,
                ),
              ),
              child: Icon(
                FluentIcons.people,
                size: radius * 0.44,
                color: palette.info.basedOnLuminance(),
              ),
            ),
          ),
      ],
    );
  }
}
