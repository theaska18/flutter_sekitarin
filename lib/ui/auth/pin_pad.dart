import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../widgets/app_dialog.dart';

/// Six dots that fill as the PIN is typed, like banking apps.
class PinDots extends StatelessWidget {
  const PinDots({
    super.key,
    required this.filled,
    this.length = 6,
    this.error = false,
  });

  final int filled;
  final int length;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = error ? scheme.error : scheme.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? active : Colors.transparent,
                border: Border.all(
                  color: i < filled ? active : scheme.outlineVariant,
                  width: 1.6,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// In-app numeric keypad (no system keyboard).
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  Widget _key(BuildContext context, String digit) {
    return SizedBox(
      width: 82,
      height: 62,
      child: InkResponse(
        radius: 38,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onDigit(digit);
              }
            : null,
        child: Center(
          child: Text(
            digit,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w500,
              color: enabled
                  ? Theme.of(context).colorScheme.onSurface
                  : Theme.of(context).colorScheme.outline,
            ),
          ),
        ),
      ),
    );
  }

  Widget _backspace(BuildContext context) {
    return SizedBox(
      width: 82,
      height: 62,
      child: InkResponse(
        radius: 38,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onBackspace();
              }
            : null,
        child: Center(
          child: Icon(
            Icons.backspace_outlined,
            size: 24,
            color: enabled
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in row) _key(context, d)],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 82, height: 62),
            _key(context, '0'),
            _backspace(context),
          ],
        ),
      ],
    );
  }
}

/// Full-screen PIN challenge used when opening a saved account.
class PinEntryScreen extends StatefulWidget {
  const PinEntryScreen({super.key, required this.userId});

  /// PINs are per user on this device, so the screen must know whose PIN to
  /// verify before the saved-account session is opened.
  final int userId;

  @override
  State<PinEntryScreen> createState() => _PinEntryScreenState();
}

class _PinEntryScreenState extends State<PinEntryScreen> {
  String _pin = '';
  bool _error = false;
  bool _checking = false;
  int _attempts = 0;

  void _onDigit(String digit) {
    if (_checking || _pin.length >= 6) return;
    setState(() {
      _pin += digit;
      _error = false;
    });
    if (_pin.length == 6) _submit();
  }

  void _onBackspace() {
    if (_checking || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _checking = true);
    final ok =
        await context.read<AuthStore>().verifyPinFor(widget.userId, _pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    HapticFeedback.heavyImpact();
    _attempts++;
    if (_attempts >= 3) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(l10n.pinEnterTitle),
          content: Text(l10n.pinTooMany),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.pinContinue),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _checking = false;
      _error = true;
      _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            Icon(Icons.lock_outline, size: 40, color: scheme.primary),
            const SizedBox(height: 16),
            Text(
              l10n.pinEnterTitle,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                l10n.pinEnterBody,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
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
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 22),
            PinDots(filled: _pin.length, error: _error),
            const SizedBox(height: 14),
            SizedBox(
              height: 20,
              child: _error
                  ? Text(
                      l10n.pinWrong,
                      style: TextStyle(fontSize: 13, color: scheme.error),
                    )
                  : null,
            ),
            const Spacer(),
            PinKeypad(
              enabled: !_checking,
              onDigit: _onDigit,
              onBackspace: _onBackspace,
            ),
            TextButton(
              onPressed:
                  _checking ? null : () => Navigator.of(context).pop(false),
              child: Text(l10n.pinForgot),
            ),
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}
