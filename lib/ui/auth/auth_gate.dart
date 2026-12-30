import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../home/home_shell.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'login_screen.dart';
import 'verify_email_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _ensureAutoRetry() {
    if (_retryTimer?.isActive == true) return;
    _retryTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted) return;
      final auth = context.read<AuthStore>();
      if (auth.signedIn || !auth.hasStoredToken) {
        timer.cancel();
        _retryTimer = null;
        return;
      }
      if (!auth.loading) auth.retryBootstrap();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final auth = context.read<AuthStore>();
    if (!auth.signedIn && auth.hasStoredToken) {
      auth.retryBootstrap();
    } else if (auth.signedIn) {
      auth.reconnectRealtime();
      auth.registerPushToken();
      auth.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    if (auth.loading) {
      return const AppScaffold(
        body: Center(child: ProgressRing()),
      );
    }
    if (auth.signedIn) {
      _retryTimer?.cancel();
      _retryTimer = null;
      if (auth.user?['email_verified'] != true) {
        return const VerifyEmailScreen();
      }
      return const HomeShell();
    }
    if (auth.hasStoredToken) {
      _ensureAutoRetry();
      return _ConnectionRetry(auth: auth);
    }
    // Signed out (manual "Keluar" or another device took over): drop any
    // pushed page (settings/profile/chat) so the login screen is visible.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = Navigator.of(context, rootNavigator: true);
      if (navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      }
    });
    return const LoginScreen();
  }
}

class _ConnectionRetry extends StatelessWidget {
  const _ConnectionRetry({required this.auth});

  final AuthStore auth;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  WindowsIcons.wifi_error0,
                  size: 56,
                  color: context.sekitar.danger,
                ),
                const SizedBox(height: 16),
                Text(
                  UiText.t(context, 'Tidak dapat terhubung ke server'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  auth.lastError ??
                      UiText.t(context,
                          'Periksa koneksi internet lalu coba lagi. Sesi Anda tetap tersimpan.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  UiText.t(context, 'Mencoba menyambung ulang otomatis…'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: FluentTheme.of(context)
                        .resources
                        .textFillColorSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(onPressed: auth.loading ? null : auth.retryBootstrap, child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(FluentIcons.refresh, size: 16), const SizedBox(width: 6), Flexible(child: Text(UiText.t(context, 'Coba lagi'), overflow: TextOverflow.ellipsis))])),
                const SizedBox(height: 4),
                Button(
                  onPressed: auth.logout,
                  child: Text(UiText.t(context, 'Keluar')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
