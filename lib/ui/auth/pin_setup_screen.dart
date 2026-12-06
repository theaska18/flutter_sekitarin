import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';

/// Mandatory first step after signing in: a 6-digit PIN protects the saved
/// account when it is opened again without a password.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final pin = _pin.text.trim();
    setState(() => _error = null);
    if (pin.length != 6) {
      setState(() => _error = l10n.pinInvalidLength);
      return;
    }
    if (pin != _confirm.text.trim()) {
      setState(() => _error = l10n.pinMismatch);
      return;
    }
    setState(() => _saving = true);
    final auth = context.read<AuthStore>();
    final ok = await auth.setPin(pin);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _error = auth.lastError ?? l10n.pinInvalidLength;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.pinSetupTitle),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Icon(
            Icons.lock_outline,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.pinSetupTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.pinSetupBody,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 6,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: l10n.pinLabel,
              counterText: '',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirm,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 6,
            enabled: !_saving,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: l10n.pinConfirmLabel,
              counterText: '',
              border: const OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.pinSave),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _saving
                ? null
                : () => context.read<AuthStore>().logout(),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
  }
}

/// Overlays the PIN creation page on top of the app as soon as a signed-in
/// user has no PIN yet. The app is already "entered"; this page covers it
/// until the PIN is saved.
class PinGate extends StatelessWidget {
  const PinGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final needsPin = auth.signedIn && !auth.pinSet;
    return Stack(
      children: [
        child,
        if (needsPin)
          const PopScope(
            canPop: false,
            child: PinSetupScreen(),
          ),
      ],
    );
  }
}
