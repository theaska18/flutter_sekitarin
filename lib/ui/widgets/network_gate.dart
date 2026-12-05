import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../../state/network_status.dart';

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
    final online = context.select<NetworkStatus, bool>((status) => status.online);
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
      children: [
        widget.child,
        if (!online) const NoInternetScreen(),
      ],
    );
  }
}

/// Full-screen state shown when the device has no network at all.
class NoInternetScreen extends StatelessWidget {
  const NoInternetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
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
                    color: scheme.errorContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.wifi_off_rounded,
                    size: 46,
                    color: scheme.onErrorContainer,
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
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () =>
                      context.read<NetworkStatus>().checkNow(),
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.retry),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.noInternetRetrying,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
