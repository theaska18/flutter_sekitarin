import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';

const EdgeInsets _fieldPadding = EdgeInsets.symmetric(
  horizontal: 10,
  vertical: 10,
);
const TextStyle _fieldStyle = TextStyle(fontSize: 14);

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
  bool _capsLock = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    final active = HardwareKeyboard.instance.lockModesEnabled
        .contains(KeyboardLockMode.capsLock);
    if (_capsLock != active && mounted) {
      setState(() => _capsLock = active);
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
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
        child: Text(
          text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _syncCapsLock(String _) {
    final active = HardwareKeyboard.instance.lockModesEnabled
        .contains(KeyboardLockMode.capsLock);
    if (_capsLock != active) setState(() => _capsLock = active);
  }

  Widget _visibilityToggle({
    required bool visible,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: Tooltip(
        message: visible
            ? UiText.t(context, 'Sembunyikan password')
            : UiText.t(context, 'Lihat password'),
        child: IconButton(
          iconButtonMode: IconButtonMode.small,
          onPressed: onPressed,
          icon: Icon(
            visible ? FluentIcons.hide : FluentIcons.view,
            size: 18,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.changePassword,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              12,
              landscape ? 8 : 14,
              12,
              16 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    landscape ? 10 : 12,
                    12,
                    12,
                  ),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: theme.resources.dividerStrokeColorDefault,
                    ),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label(context, l10n.currentPassword),
                        TextFormBox(
                          controller: _current,
                          padding: _fieldPadding,
                          style: _fieldStyle,
                          obscureText: !_showCurrent,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.password],
                          onChanged: (value) {
                            _clearError();
                            _syncCapsLock(value);
                          },
                          prefix: const Padding(
                            padding:
                                EdgeInsetsDirectional.only(start: 10, end: 6),
                            child: Icon(FluentIcons.lock, size: 18),
                          ),
                          suffix: _visibilityToggle(
                            visible: _showCurrent,
                            onPressed: () => setState(
                              () => _showCurrent = !_showCurrent,
                            ),
                          ),
                          validator: (value) => (value == null || value.isEmpty)
                              ? UiText.t(context, 'Password wajib diisi')
                              : null,
                        ),
                        SizedBox(height: landscape ? 8 : 12),
                        _label(context, l10n.newPassword),
                        TextFormBox(
                          controller: _new,
                          padding: _fieldPadding,
                          style: _fieldStyle,
                          obscureText: !_showNew,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          onChanged: (value) {
                            _clearError();
                            _syncCapsLock(value);
                          },
                          prefix: const Padding(
                            padding:
                                EdgeInsetsDirectional.only(start: 10, end: 6),
                            child: Icon(FluentIcons.password_field, size: 18),
                          ),
                          suffix: _visibilityToggle(
                            visible: _showNew,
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
                        SizedBox(height: landscape ? 8 : 12),
                        _label(context, l10n.confirmNewPassword),
                        TextFormBox(
                          controller: _confirm,
                          padding: _fieldPadding,
                          style: _fieldStyle,
                          obscureText: !_showNew,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.newPassword],
                          onChanged: (value) {
                            _clearError();
                            _syncCapsLock(value);
                          },
                          prefix: const Padding(
                            padding:
                                EdgeInsetsDirectional.only(start: 10, end: 6),
                            child: Icon(FluentIcons.check_mark, size: 18),
                          ),
                          validator: (value) => value != _new.text
                              ? l10n.passwordsDoNotMatch
                              : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_capsLock)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              UiText.t(context, 'Caps Lock aktif'),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: theme.resources.textFillColorSecondary,
                              ),
                            ),
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          InlineMessage(_error!, isError: true),
                        ],
                        SizedBox(height: landscape ? 10 : 14),
                        SizedBox(
                          height: 42,
                          child: FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: ProgressRing(strokeWidth: 2),
                                  )
                                : Text(l10n.save),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
