import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../theme.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Change the signed-in user's password (current password + new password).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _showCurrent = false;
  bool _showNew = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = AppLocalizations.of(context);
    try {
      await context.read<AuthStore>().changePassword(
            currentPassword: _current.text,
            newPassword: _new.text,
          );
      if (!mounted) return;
      showAppToast(context, l10n.passwordChanged);
      Navigator.of(context).maybePop();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l10n.passwordChangedFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: const TextStyle(fontSize: 12)),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.sekitar;

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(l10n.changePassword),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(context, l10n.currentPassword),
                    TextFormBox(
                      controller: _current,
                      obscureText: !_showCurrent,
                      autofillHints: const [AutofillHints.password],
                      prefix: const Icon(Icons.lock_outline),
                      suffix: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        icon: Icon(_showCurrent
                            ? FluentIcons.hide
                            : FluentIcons.eye_shadow),
                        onPressed: () =>
                            setState(() => _showCurrent = !_showCurrent),
                      ),
                      validator: (value) => (value == null || value.isEmpty)
                          ? l10n.currentPassword
                          : null,
                    ),
                    const SizedBox(height: 14),
                    _label(context, l10n.newPassword),
                    TextFormBox(
                      controller: _new,
                      obscureText: !_showNew,
                      autofillHints: const [AutofillHints.newPassword],
                      prefix: const Icon(Icons.lock_reset_outlined),
                      suffix: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        icon: Icon(_showNew
                            ? FluentIcons.hide
                            : FluentIcons.eye_shadow),
                        onPressed: () =>
                            setState(() => _showNew = !_showNew),
                      ),
                      validator: (value) {
                        if ((value ?? '').length < 8) {
                          return l10n.passwordTooShort;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    _label(context, l10n.confirmNewPassword),
                    TextFormBox(
                      controller: _confirm,
                      obscureText: !_showNew,
                      autofillHints: const [AutofillHints.newPassword],
                      prefix: const Icon(FluentIcons.check_mark),
                      validator: (value) => value != _new.text
                          ? l10n.passwordsDoNotMatch
                          : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(_error!,
                          style: TextStyle(color: palette.danger)),
                    ],
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : Text(l10n.save),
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
