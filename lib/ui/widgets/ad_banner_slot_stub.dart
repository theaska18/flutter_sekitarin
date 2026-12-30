import 'package:flutter/widgets.dart';

/// No ads on web.
class AdBannerSlot extends StatelessWidget {
  const AdBannerSlot({super.key, this.active = true});

  final bool active;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
