import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Blocking screen shown while the signed-in account has not verified its
/// email. The email link verifies the account server-side; returning to the
/// app triggers `AuthStore.refresh()` and this gate disappears.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _resending = false;
  bool _checking = false;

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    final auth = context.read<AuthStore>();
    final l10n = AppLocalizations.of(context);
    try {
      await auth.resendVerification();
      if (!mounted) return;
      showAppToast(context, l10n.verifyEmailSent);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final auth = context.read<AuthStore>();
    try {
      await auth.refresh();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStore>();
    final email = (auth.user?['email'] ?? '').toString();
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;

    return AppScaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Icon(FluentIcons.mail_secure,
                        size: 42, color: accent),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.verifyEmailTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.verifyEmailBody(email),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.55,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _checking ? null : _check, child: Row(mainAxisSize: MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.center, children: [_checking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : const Icon(FluentIcons.refresh, size: 16), const SizedBox(width: 6), Flexible(child: Text(l10n.verifyEmailCheck, overflow: TextOverflow.ellipsis))]))),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _resending ? null : _resend, child: Row(mainAxisSize: MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.center, children: [_resending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : const Icon(FluentIcons.send, size: 16), const SizedBox(width: 6), Flexible(child: Text(l10n.verifyEmailResend, overflow: TextOverflow.ellipsis))]))),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n.verifyEmailHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Button(
                    onPressed: () => auth.logout(),
                    child: Text(l10n.verifyEmailLogout),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
