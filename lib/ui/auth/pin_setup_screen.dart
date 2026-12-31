import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/client_platform.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'pin_pad.dart';

/// Mandatory first step after signing in: a 6-digit PIN protects the saved
/// account when it is opened again without a password. Banking-style keypad.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String _entry = '';
  String? _first;
  String? _errorText;
  bool _saving = false;
  int _webEpoch = 0;

  Future<void> _onWebPinComplete(String pin) async {
    final l10n = AppLocalizations.of(context);
    if (_first == null) {
      setState(() {
        _first = pin;
        _errorText = null;
        _webEpoch++;
      });
      return;
    }
    if (pin != _first) {
      setState(() {
        _errorText = l10n.pinMismatch;
        _first = null;
        _webEpoch++;
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final auth = context.read<AuthStore>();
    final ok = await auth.setPin(pin);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _errorText = auth.lastError ?? l10n.pinMismatch;
        _first = null;
        _webEpoch++;
      });
    }
  }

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
    if (_first == null) {
      setState(() {
        _first = _entry;
        _entry = '';
      });
      return;
    }
    if (_entry != _first) {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorText = l10n.pinMismatch;
        _entry = '';
        _first = null;
      });
      return;
    }
    setState(() => _saving = true);
    final auth = context.read<AuthStore>();
    final ok = await auth.setPin(_entry);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _errorText = auth.lastError ?? l10n.pinMismatch;
        _entry = '';
        _first = null;
      });
    }
    // On success `PinGate` removes this overlay automatically.
  }

  Widget _buildWeb(BuildContext context, AppLocalizations l10n) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return PopScope(
      canPop: false,
      child: AppScaffold(
        backgroundColor: theme.micaBackgroundColor,
        appBar: AppBar(
          title: Text(l10n.pinSetupTitle),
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
                      _first != null ? l10n.pinConfirmLabel : l10n.pinLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.pinSetupBody,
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
                      key: ValueKey(_webEpoch),
                      enabled: !_saving,
                      hasError: _errorText != null,
                      onChanged: (_) {},
                      onCompleted: _onWebPinComplete,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 20,
                      child: _errorText != null
                          ? Text(
                              _errorText!,
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.danger,
                              ),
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
                    const SizedBox(height: 10),
                    Button(
                      onPressed: _saving
                          ? null
                          : () => context.read<AuthStore>().logout(),
                      child: Text(l10n.signOut),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    if (isDesktopClient) return _buildWeb(context, l10n);
    final confirming = _first != null;
    return PopScope(
      canPop: false,
      child: AppScaffold(
        backgroundColor: theme.micaBackgroundColor,
        appBar: AppBar(
          title: Text(l10n.pinSetupTitle),
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final landscape = constraints.maxWidth >= 640 &&
                  constraints.maxWidth > constraints.maxHeight;
              final status = _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : _errorText != null
                      ? Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.danger,
                          ),
                        )
                      : null;
              final info = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FluentIcons.lock,
                    size: landscape ? 28 : 32,
                    color: accent,
                  ),
                  SizedBox(height: landscape ? 8 : 12),
                  Text(
                    confirming ? l10n.pinConfirmLabel : l10n.pinLabel,
                    style: TextStyle(
                      fontSize: landscape ? 18 : 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.pinSetupBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.pinDeviceNote,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: landscape ? 10.5 : 11,
                      height: 1.35,
                      color: muted,
                    ),
                  ),
                  SizedBox(height: landscape ? 12 : 18),
                  PinDots(filled: _entry.length, error: _errorText != null),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 20,
                    child: Center(child: status),
                  ),
                ],
              );
              final logout = SizedBox(
                height: 36,
                child: Button(
                  onPressed: _saving
                      ? null
                      : () => context.read<AuthStore>().logout(),
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 14),
                    ),
                    backgroundColor: WidgetStatePropertyAll(
                      theme.resources.controlFillColorDefault,
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: theme.resources.controlStrokeColorDefault
                              .withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                  child: Text(
                    l10n.signOut,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
              if (landscape) {
                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      8,
                      20,
                      12 + MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 20),
                              child: info,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PinKeypad(
                                enabled: !_saving,
                                keyWidth: 64,
                                keyHeight: 44,
                                fontSize: 20,
                                iconSize: 19,
                                onDigit: _onDigit,
                                onBackspace: _onBackspace,
                              ),
                              const SizedBox(height: 8),
                              logout,
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  12 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 20).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      info,
                      const SizedBox(height: 12),
                      PinKeypad(
                        enabled: !_saving,
                        onDigit: _onDigit,
                        onBackspace: _onBackspace,
                      ),
                      const SizedBox(height: 10),
                      logout,
                    ],
                  ),
                ),
              );
            },
          ),
        ),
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
        Visibility(
          visible: !needsPin,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: child,
        ),
        if (needsPin) const Positioned.fill(child: PinSetupScreen()),
      ],
    );
  }
}
