import 'package:fluent_ui/fluent_ui.dart';

import '../../config.dart';
import '../theme.dart';
import 'app_network_image.dart';
import 'type_glyph.dart';

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    required this.account,
    this.radius = 24,
    this.token,
    this.fallbackIcon = FluentIcons.people,
    this.fallbackType,
    this.backgroundColor,
    this.foregroundColor,
    this.persist = true,
  });

  final Map<String, dynamic>? account;
  final double radius;
  final String? token;
  final IconData fallbackIcon;
  final String? fallbackType;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final bool persist;

  @override
  Widget build(BuildContext context) {
    final mediaId = account?['avatar_media_id'];
    final palette = context.sekitar;
    final fallback = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: backgroundColor ?? palette.info.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: TypeGlyph.usesMotorbike(fallbackType)
          ? TypeGlyph(
              type: fallbackType,
              size: radius * 1.05,
              color: foregroundColor ?? palette.info,
            )
          : Icon(
              fallbackIcon,
              size: radius * 1.05,
              color: foregroundColor ?? palette.info,
            ),
    );
    if (mediaId is! int) return fallback;
    final headers = token == null || token!.isEmpty
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: radius * 2, maxHeight: radius * 2),
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipOval(
          child: Stack(
            alignment: Alignment.center,
            children: [
              fallback,
              AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
                headers: headers,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: (radius * 2).round(),
                errorWidget: const SizedBox.shrink(),
                persist: persist,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
