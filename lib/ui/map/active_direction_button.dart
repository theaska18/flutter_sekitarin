
import '../../l10n/ui_text.dart';
import '../../services/direction_service.dart';
import 'directions_screen.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../theme.dart';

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
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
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
          child: _iconBtn(tooltip: UiText.t(context, 'Rute aktif ke {0}', [target.name]), onPressed: () => _open(target), icon: Container(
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
            )),
        );
      },
    );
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
  required Widget icon, VoidCallback? onPressed, String? tooltip,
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
