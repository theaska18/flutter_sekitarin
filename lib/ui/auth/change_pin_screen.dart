import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/client_platform.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'pin_pad.dart';

enum _PinStep { current, next, confirm }

/// Change the device PIN for the signed-in user: current PIN → new PIN →
/// repeat the new PIN.
class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key});

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  _PinStep _step = _PinStep.current;
  String _entry = '';
  String? _newPin;
  String? _errorText;
  int _attempts = 0;
  bool _saving = false;
  int _webEpoch = 0;

  void _onDigit(String digit) {
    if (_saving || _entry.length >= 6) return;
    setState(() {
      _entry += digit;
      _errorText = null;
    });
    if (_entry.length == 6) _complete();
  }

  void _onBackspace() {
    if (_saving || _entry.isEmpty) return;
    setState(() => _entry = _entry.substring(0, _entry.length - 1));
  }

  Future<void> _complete() async {
    final l10n = AppLocalizations.of(context);
    final auth = context.read<AuthStore>();
    switch (_step) {
      case _PinStep.current:
        final userId = auth.user?['user_id'];
        final id = userId is int ? userId : int.tryParse('$userId');
        final ok = id != null && await auth.verifyPinFor(id, _entry);
        if (!mounted) return;
        if (!ok) {
          HapticFeedback.heavyImpact();
          _attempts++;
          if (_attempts >= 3) {
            await showAppDialog<void>(
              context: context,
              builder: (dialogContext) => AppAlertDialog(
                title: Text(l10n.pinCurrent),
                content: Text(l10n.pinTooMany),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.pinContinue),
                  ),
                ],
              ),
            );
            if (mounted) Navigator.of(context).pop();
            return;
          }
          setState(() {
            _errorText = l10n.pinWrong;
            _entry = '';
            _webEpoch++;
          });
          return;
        }
        setState(() {
          _step = _PinStep.next;
          _entry = '';
          _errorText = null;
          _webEpoch++;
        });
        return;
      case _PinStep.next:
        setState(() {
          _newPin = _entry;
          _step = _PinStep.confirm;
          _entry = '';
          _errorText = null;
          _webEpoch++;
        });
        return;
      case _PinStep.confirm:
        if (_entry != _newPin) {
          HapticFeedback.heavyImpact();
          setState(() {
            _errorText = l10n.pinMismatch;
            _step = _PinStep.next;
            _newPin = null;
            _entry = '';
            _webEpoch++;
          });
          return;
        }
        setState(() => _saving = true);
        final ok = await auth.setPin(_entry);
        if (!mounted) return;
        if (!ok) {
          setState(() {
            _saving = false;
            _errorText = auth.lastError ?? l10n.pinMismatch;
            _entry = '';
            _step = _PinStep.next;
            _newPin = null;
            _webEpoch++;
          });
          return;
        }
        showAppToast(context, l10n.pinChanged);
        Navigator.of(context).pop(true);
        return;
    }
  }

  String _title(AppLocalizations l10n) {
    switch (_step) {
      case _PinStep.current:
        return l10n.pinCurrent;
      case _PinStep.next:
        return l10n.pinLabel;
      case _PinStep.confirm:
        return l10n.pinConfirmLabel;
    }
  }

  Widget _buildWeb(BuildContext context, AppLocalizations l10n) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.changePin,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(FluentIcons.lock, size: 40, color: accent),
                  const SizedBox(height: 14),
                  Text(
                    _title(l10n),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _step == _PinStep.current
                        ? l10n.pinEnterBody
                        : l10n.pinSetupBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.pinDeviceNote,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  PinBoxField(
                    key: ValueKey('${_step}_$_webEpoch'),
                    enabled: !_saving,
                    hasError: _errorText != null,
                    onChanged: (value) {
                      _entry = value;
                    },
                    onCompleted: (value) {
                      _entry = value;
                      _complete();
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 20,
                    child: _errorText != null
                        ? Text(
                            _errorText!,
                            style: TextStyle(
                                fontSize: 13, color: palette.danger),
                          )
                        : null,
                  ),
                  if (_saving)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: ProgressRing(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    if (isDesktopClient) return _buildWeb(context, l10n);
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.changePin,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const Spacer(),
            Icon(FluentIcons.lock, size: 40, color: accent),
            const SizedBox(height: 16),
            Text(
              _title(l10n),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _step == _PinStep.current
                    ? l10n.pinEnterBody
                    : l10n.pinSetupBody,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                l10n.pinDeviceNote,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(height: 22),
            PinDots(filled: _entry.length, error: _errorText != null),
            const SizedBox(height: 14),
            SizedBox(
              height: 20,
              child: _errorText != null
                  ? Text(
                      _errorText!,
                      style: TextStyle(fontSize: 13, color: palette.danger),
                    )
                  : null,
            ),
            const Spacer(),
            PinKeypad(
              enabled: !_saving,
              onDigit: _onDigit,
              onBackspace: _onBackspace,
            ),
            const SizedBox(height: 56),
          ],
        ),
      ),
    );
  }
}
