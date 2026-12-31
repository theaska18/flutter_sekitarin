import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/client_platform.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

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
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final active = error ? palette.danger : theme.accentColor.normal;
    final outline = theme.resources.dividerStrokeColorDefault;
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
                  color: i < filled ? active : outline,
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
    this.keyWidth = 74,
    this.keyHeight = 52,
    this.fontSize = 22,
    this.iconSize = 20,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;
  final double keyWidth;
  final double keyHeight;
  final double fontSize;
  final double iconSize;

  ButtonStyle _keyStyle(BuildContext context, Color color) {
    final theme = FluentTheme.of(context);
    return ButtonStyle(
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (!enabled) return theme.resources.controlFillColorDisabled;
        if (states.isPressed) {
          return theme.accentColor.normal.withValues(alpha: 0.14);
        }
        return theme.resources.controlFillColorDefault;
      }),
      foregroundColor: WidgetStatePropertyAll(color),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: theme.resources.controlStrokeColorDefault
                .withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }

  Widget _key(BuildContext context, String digit) {
    final theme = FluentTheme.of(context);
    final color = enabled
        ? theme.resources.textFillColorPrimary
        : theme.resources.textFillColorDisabled;
    return SizedBox(
      width: keyWidth,
      height: keyHeight,
      child: Button(
        onPressed: enabled
            ? () {
                HapticFeedback.lightImpact();
                onDigit(digit);
              }
            : null,
        style: _keyStyle(context, color),
        child: Center(
          child: Text(
            digit,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  Widget _backspace(BuildContext context) {
    final theme = FluentTheme.of(context);
    final color = enabled
        ? theme.resources.textFillColorPrimary
        : theme.resources.textFillColorDisabled;
    return SizedBox(
      width: keyWidth,
      height: keyHeight,
      child: Button(
        onPressed: enabled
            ? () {
                HapticFeedback.lightImpact();
                onBackspace();
              }
            : null,
        style: _keyStyle(context, color),
        child: Center(
          child: Icon(
            FluentIcons.clear,
            size: iconSize,
            color: color,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = 4.0;
    Widget row(List<Widget> keys) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < keys.length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              keys[i],
            ],
          ],
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([_key(context, '1'), _key(context, '2'), _key(context, '3')]),
        const SizedBox(height: gap),
        row([_key(context, '4'), _key(context, '5'), _key(context, '6')]),
        const SizedBox(height: gap),
        row([_key(context, '7'), _key(context, '8'), _key(context, '9')]),
        const SizedBox(height: gap),
        row([
          SizedBox(width: keyWidth, height: keyHeight),
          _key(context, '0'),
          _backspace(context),
        ]),
      ],
    );
  }
}

/// Six PIN boxes typed from the keyboard (used on web instead of the mobile
/// numeric keypad). Input is captured by an invisible text field so paste,
/// backspace and focus work naturally.
class PinBoxField extends StatefulWidget {
  const PinBoxField({
    super.key,
    required this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.autofocus = true,
    this.hasError = false,
  });

  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool enabled;
  final bool autofocus;
  final bool hasError;

  @override
  State<PinBoxField> createState() => _PinBoxFieldState();
}

class _PinBoxFieldState extends State<PinBoxField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handle);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handle);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handle() {
    final value = _controller.text;
    if (mounted) setState(() {});
    widget.onChanged(value);
    if (value.length == 6) widget.onCompleted?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final value = _controller.text;
    final borderColor =
        widget.hasError ? palette.danger : theme.resources.dividerStrokeColorDefault;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? () => _focusNode.requestFocus() : null,
      child: Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 6; i++)
                Container(
                  width: 46,
                  height: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: i == value.length && widget.enabled
                          ? accent
                          : borderColor,
                      width: i == value.length && widget.enabled ? 1.8 : 1.2,
                    ),
                  ),
                  child: Text(
                    i < value.length ? '●' : '',
                    style: TextStyle(
                      fontSize: 18,
                      color: widget.hasError
                          ? palette.danger
                          : theme.resources.textFillColorPrimary,
                    ),
                  ),
                ),
            ],
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextBox(
                controller: _controller,
                focusNode: _focusNode,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                showCursor: false,
                enableInteractiveSelection: false,
              ),
            ),
          ),
        ],
      ),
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
  int _webEpoch = 0;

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
      await showAppDialog<void>(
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
      _webEpoch++;
    });
  }

  Widget _buildWeb(BuildContext context, AppLocalizations l10n) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.chrome_close),
          onPressed: () => Navigator.of(context).pop(false),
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
                    l10n.pinEnterTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.pinEnterBody,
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
                    enabled: !_checking,
                    hasError: _error,
                    onChanged: (value) {
                      _pin = value;
                    },
                    onCompleted: (value) {
                      _pin = value;
                      _submit();
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 20,
                    child: _error
                        ? Text(
                            l10n.pinWrong,
                            style: TextStyle(
                                fontSize: 13, color: palette.danger),
                          )
                        : null,
                  ),
                  if (_checking)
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
                  const SizedBox(height: 8),
                  Button(
                    onPressed:
                        _checking ? null : () => Navigator.of(context).pop(false),
                    child: Text(l10n.pinForgot),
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
          icon: const Icon(FluentIcons.chrome_close),
          onPressed: () => Navigator.of(context).pop(false),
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
              l10n.pinEnterTitle,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                l10n.pinEnterBody,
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
            PinDots(filled: _pin.length, error: _error),
            const SizedBox(height: 14),
            SizedBox(
              height: 20,
              child: _error
                  ? Text(
                      l10n.pinWrong,
                      style: TextStyle(fontSize: 13, color: palette.danger),
                    )
                  : null,
            ),
            const Spacer(),
            PinKeypad(
              enabled: !_checking,
              onDigit: _onDigit,
              onBackspace: _onBackspace,
            ),
            Button(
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
