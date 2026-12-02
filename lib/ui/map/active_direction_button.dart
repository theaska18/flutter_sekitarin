import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import '../../services/direction_service.dart';
import 'directions_screen.dart';

/// App-header indicator for the active route: pulses while a direction is
/// active and opens the directions page when tapped.
class ActiveDirectionButton extends StatefulWidget {
  const ActiveDirectionButton({super.key});

  @override
  State<ActiveDirectionButton> createState() => _ActiveDirectionButtonState();
}

class _ActiveDirectionButtonState extends State<ActiveDirectionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open(DirectionTarget target) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: DirectionService.instance,
      builder: (context, _) {
        final target = DirectionService.instance.active;
        // Only advertise the route once guidance has actually started.
        if (target == null || !DirectionService.instance.navigating) {
          return const SizedBox.shrink();
        }
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final scale = 1 + 0.14 * _controller.value;
            return Transform.scale(scale: scale, child: child);
          },
          child: IconButton(
            tooltip: UiText.t(context, 'Rute aktif ke {0}', [target.name]),
            onPressed: () => _open(target),
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.35),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Icon(Icons.directions, color: scheme.primary, size: 20),
            ),
          ),
        );
      },
    );
  }
}
