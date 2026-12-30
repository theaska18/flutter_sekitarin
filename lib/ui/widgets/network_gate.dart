import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../../state/network_status.dart';
import '../theme.dart';
import 'fluent/app_scaffold.dart';

/// Keeps the whole app mounted and paints the "no internet" screen on top while
/// the device has no network interface, so navigation state survives a short
/// outage.
class NetworkGate extends StatefulWidget {
  const NetworkGate({super.key, required this.child});

  final Widget child;

  @override
  State<NetworkGate> createState() => _NetworkGateState();
}

class _NetworkGateState extends State<NetworkGate> {
  bool _online = true;

  @override
  Widget build(BuildContext context) {
    final online = context.select<NetworkStatus, bool>(
      (status) => status.online,
    );
    if (online != _online) {
      _online = online;
      if (online) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final auth = context.read<AuthStore>();
          auth.reconnectRealtime();
          auth.refresh();
        });
      }
    }
    return Stack(
      children: [widget.child, if (!online) const NoInternetScreen()],
    );
  }
}

/// Full-screen state shown when the device has no network at all.
class NoInternetScreen extends StatelessWidget {
  const NoInternetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    return AppScaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: palette.dangerContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    FluentIcons.wifi,
                    size: 46,
                    color: palette.onDangerContainer,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  l10n.noInternetTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.noInternetBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => context.read<NetworkStatus>().checkNow(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.refresh),
                      const SizedBox(width: 6),
                      Text(l10n.retry),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.noInternetRetrying,
                  textAlign: TextAlign.center,
                  style: theme.typography.caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
