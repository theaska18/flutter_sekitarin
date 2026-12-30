import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';

/// Sends a password reset link to the account email. Opened from the login
/// screen ("Lupa password?").
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail ?? '');
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthStore>().forgotPassword(_email.text);
      if (!mounted) return;
      setState(() => _sent = true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = UiText.t(context, 'Tidak dapat terhubung ke server'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.forgotPasswordTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _sent
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(
                            color: theme.accentColor.normal
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Icon(FluentIcons.mail_check,
                              size: 38, color: theme.accentColor.normal),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          l10n.resetLinkSent,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.55,
                            color: theme.resources.textFillColorSecondary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () =>
                              Navigator.of(context).maybePop(),
                          child: Text(l10n.backToSignIn),
                        ),
                      ],
                    )
                  : Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.forgotPasswordBody,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: theme.resources.textFillColorSecondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(l10n.email,
                              style: const TextStyle(fontSize: 12)),
                          const SizedBox(height: 4),
                          TextFormBox(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            prefix: const Icon(FluentIcons.mail),
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty || !text.contains('@')) {
                                return UiText.t(context, 'Email tidak valid');
                              }
                              return null;
                            },
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            InlineMessage(_error!, isError: true),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: ProgressRing(strokeWidth: 2),
                                  )
                                : Text(l10n.sendResetLink),
                          ),
                          const SizedBox(height: 8),
                          Button(
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            child: Text(l10n.backToSignIn),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
