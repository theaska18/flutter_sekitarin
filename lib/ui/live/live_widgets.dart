import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../widgets/app_network_image.dart';

class LiveAvatar extends StatelessWidget {
  const LiveAvatar({
    super.key,
    required this.host,
    this.radius = 18,
  });

  final Map<String, dynamic>? host;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avatarId = host?['avatar_media_id'];
    final token = context.read<AuthStore>().api.accessToken;
    final name = '${host?['display_name'] ?? 'Live'}'.trim();
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : 'L';
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: avatarId is int && avatarId > 0
            ? AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$avatarId'),
                headers: token == null || token.isEmpty
                    ? null
                    : {'Authorization': 'Bearer $token'},
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: (radius * 3).round(),
              )
            : Container(
                color: scheme.primaryContainer,
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: radius * 0.85,
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
      ),
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 1.5 : 2.5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D48),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'LIVE',
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 8.5 : 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

String liveViewerLabel(BuildContext context, int count) {
  return '${UiText.t(context, 'Penonton')} $count';
}
