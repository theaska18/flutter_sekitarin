import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';

/// Compact Instagram-style post / followers / following counters.
class ProfileStats extends StatelessWidget {
  const ProfileStats({
    super.key,
    required this.posts,
    required this.followers,
    required this.following,
  });

  final int posts;
  final int followers;
  final int following;

  Widget _stat(BuildContext context, int value, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Semantics(
        label: '$value $label',
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _stat(context, posts, UiText.t(context, 'Post')),
        _stat(context, followers, UiText.t(context, 'Pengikut')),
        _stat(context, following, UiText.t(context, 'Mengikuti')),
      ],
    );
  }
}
