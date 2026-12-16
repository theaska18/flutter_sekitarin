import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';

/// Compact Instagram-style post / followers / following counters. Followers and
/// following can be tapped to open the corresponding account list.
class ProfileStats extends StatelessWidget {
  const ProfileStats({
    super.key,
    required this.posts,
    required this.followers,
    required this.following,
    this.onFollowersTap,
    this.onFollowingTap,
  });

  final int posts;
  final int followers;
  final int following;
  final VoidCallback? onFollowersTap;
  final VoidCallback? onFollowingTap;

  Widget _stat(
    BuildContext context,
    int value,
    String label, {
    VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$value',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
    return Expanded(
      child: Semantics(
        container: true,
        label: '$value $label',
        button: onTap != null,
        excludeSemantics: true,
        onTap: onTap,
        child: onTap == null
            ? content
            : InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onTap,
                child: content,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _stat(context, posts, UiText.t(context, 'Post')),
        _stat(
          context,
          followers,
          UiText.t(context, 'Pengikut'),
          onTap: onFollowersTap,
        ),
        _stat(
          context,
          following,
          UiText.t(context, 'Mengikuti'),
          onTap: onFollowingTap,
        ),
      ],
    );
  }
}
