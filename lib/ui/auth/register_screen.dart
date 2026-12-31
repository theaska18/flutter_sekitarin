import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../widgets/byderr_logo.dart';
import '../widgets/language_sheet.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';
import '../theme.dart';

const EdgeInsets _fieldPadding = EdgeInsets.symmetric(
  horizontal: 10,
  vertical: 10,
);
const TextStyle _fieldStyle = TextStyle(fontSize: 14);

enum _HandleStatus { none, checking, available, taken }

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _referral = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  bool _showConfirm = false;
  bool _accepted = false;
  bool _capsLock = false;
  String? _error;
  String _version = '';
  _HandleStatus _handleStatus = _HandleStatus.none;
  Timer? _handleTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    PackageInfo.fromPlatform().then((info) {
      if (mounted) {
        setState(() => _version = '${info.version} (${info.buildNumber})');
      }
    });
  }

  bool _onKey(KeyEvent event) {
    final active =
        HardwareKeyboard.instance.lockModesEnabled.contains(KeyboardLockMode.capsLock);
    if (_capsLock != active && mounted) {
      setState(() => _capsLock = active);
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _handleTimer?.cancel();
    _name.dispose();
    _username.dispose();
    _referral.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _onUsernameChanged(String value) {
    _handleTimer?.cancel();
    final handle = value.trim().toLowerCase();
    if (!validUsername(handle)) {
      setState(() => _handleStatus = _HandleStatus.none);
      return;
    }
    setState(() => _handleStatus = _HandleStatus.checking);
    _handleTimer = Timer(const Duration(milliseconds: 550), () async {
      try {
        final data = await context.read<AuthStore>().api.get(
          'accounts/handle-available',
          query: {'handle': handle, 'scope': 'personal'},
        );
        if (!mounted) return;
        setState(() {
          _handleStatus = data is Map && data['available'] == true
              ? _HandleStatus.available
              : _HandleStatus.taken;
        });
      } catch (_) {
        if (mounted) setState(() => _handleStatus = _HandleStatus.none);
      }
    });
  }

  int get _strength {
    final value = _password.text;
    if (value.isEmpty) return 0;
    var score = 0;
    if (value.length >= 8) score++;
    if (value.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(value)) score++;
    if (RegExp(r'[0-9]').hasMatch(value)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score++;
    if (score <= 2) return 1;
    if (score <= 3) return 2;
    return 3;
  }

  Future<void> _submit() async {
    if (!_accepted) {
      setState(() => _error =
          '${UiText.t(context, 'Saya setuju dengan')} ${UiText.t(context, 'Kebijakan Privasi')}');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_handleStatus == _HandleStatus.taken) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthStore>().register(
            email: _email.text,
            password: _password.text,
            passwordConfirmation: _confirm.text,
            displayName: _name.text,
            username: _username.text,
            referralCode: _referral.text,
          );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _languageButton(BuildContext context) {
    final theme = FluentTheme.of(context);
    return SizedBox(
      width: 36,
      height: 36,
      child: Tooltip(
        message: UiText.t(context, 'Bahasa'),
        child: IconButton(
          icon: const Icon(FluentIcons.translate, size: 17),
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(
              theme.resources.controlFillColorDefault,
            ),
            foregroundColor: WidgetStatePropertyAll(
              theme.resources.textFillColorPrimary,
            ),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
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
          onPressed: () async {
            final selected = await showLanguageSheet(context);
            if (selected != null) {
              await LocaleController.instance.select(selected);
            }
          },
        ),
      ),
    );
  }

  Widget _footer(BuildContext context, {bool start = false}) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final linkStyle = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      color: accent,
    );
    return Column(
      crossAxisAlignment:
          start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          _version.isEmpty ? 'ByDerr Beta' : 'v$_version · ByDerr Beta',
          textAlign: start ? TextAlign.start : TextAlign.center,
          style: TextStyle(fontSize: 10, color: muted),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: start ? WrapAlignment.start : WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GestureDetector(
              onTap: () => _open(AppConfig.privacyUrl),
              child: Text(UiText.t(context, 'Kebijakan Privasi'),
                  style: linkStyle),
            ),
            Text(' · ',
                style: TextStyle(fontSize: 10.5, color: muted)),
            GestureDetector(
              onTap: () => _open(AppConfig.termsUrl),
              child: Text(UiText.t(context, 'Syarat & Ketentuan'),
                  style: linkStyle),
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandPanel(BuildContext context, FluentThemeData theme) {
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    Widget feature(IconData icon, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Text(label,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600)),
            ],
          ),
        );
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.16),
            Colors.transparent,
          ],
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ByderrLogo(height: 60),
              const SizedBox(height: 20),
              Text(
                UiText.t(context,
                    'Chat, peta, dan usaha di sekitar Anda.'),
                style: TextStyle(
                    fontSize: 15, height: 1.5, color: muted),
              ),
              const SizedBox(height: 26),
              feature(FluentIcons.chat, UiText.t(context, 'Chat')),
              feature(FluentIcons.map_pin, UiText.t(context, 'Peta')),
              feature(FluentIcons.shop, UiText.t(context, 'Bisnis')),
              feature(FluentIcons.receipt_processing, UiText.t(context, 'Order')),
              const SizedBox(height: 26),
              _footer(context, start: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );

  Widget _buildForm(
    BuildContext context,
    FluentThemeData theme, {
    required bool wide,
    required bool compactLandscape,
  }) {
    final palette = context.sekitar;
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final gap = compactLandscape ? 8.0 : 10.0;
    final statusText = switch (_handleStatus) {
      _HandleStatus.checking => UiText.t(context, 'Memeriksa…'),
      _HandleStatus.available => UiText.t(context, 'Username tersedia'),
      _HandleStatus.taken => UiText.t(context, 'Username sudah dipakai'),
      _ => UiText.t(context,
          '3–40 karakter: huruf kecil, angka, titik, atau garis bawah.'),
    };
    final statusColor = _handleStatus == _HandleStatus.taken
        ? palette.danger
        : _handleStatus == _HandleStatus.available
            ? palette.success
            : muted;
    final strength = _strength;
    final strengthLabel = strength == 1
        ? UiText.t(context, 'Lemah')
        : strength == 2
            ? UiText.t(context, 'Cukup')
            : UiText.t(context, 'Kuat');
    final strengthColor = strength == 1
        ? palette.danger
        : strength == 2
            ? palette.warningBright
            : palette.success;

    Widget prefixIcon(IconData icon) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
          child: Icon(icon, size: 18),
        );
    const suffixPad = EdgeInsetsDirectional.only(end: 6);

    final nameField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Nama')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          prefix: prefixIcon(FluentIcons.contact),
          validator: (value) => (value == null || value.trim().isEmpty)
              ? UiText.t(context, 'Nama wajib diisi')
              : null,
        ),
      ],
    );
    final usernameField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Username')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _username,
          textInputAction: TextInputAction.next,
          onChanged: _onUsernameChanged,
          prefix: const Padding(
            padding: EdgeInsetsDirectional.only(start: 10, end: 6),
            child: Text('@'),
          ),
          suffix: _handleStatus == _HandleStatus.none
              ? null
              : Padding(
                  padding: suffixPad,
                  child: _handleStatus == _HandleStatus.checking
                      ? const Padding(
                          padding: EdgeInsets.all(8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: ProgressRing(strokeWidth: 2),
                          ),
                        )
                      : _handleStatus == _HandleStatus.available
                          ? Icon(FluentIcons.completed,
                              color: palette.success, size: 18)
                          : Icon(FluentIcons.cancel,
                              color: palette.danger, size: 18),
                ),
          validator: (value) {
            if (!validUsername(value ?? '')) {
              return UiText.t(context, 'Username tidak valid');
            }
            if (_handleStatus == _HandleStatus.taken) {
              return UiText.t(context, 'Username sudah dipakai');
            }
            return null;
          },
        ),
        Padding(
          padding: EdgeInsets.only(top: compactLandscape ? 2 : 4),
          child: Text(
            statusText,
            maxLines: compactLandscape ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compactLandscape ? 9.5 : 10.5,
              color: statusColor,
            ),
          ),
        ),
      ],
    );
    final referralField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Kode undangan (opsional)')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _referral,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          prefix: prefixIcon(FluentIcons.add_friend),
        ),
        if (!compactLandscape)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              UiText.t(
                context,
                'Dapatkan hadiah untuk pengundang setelah transaksi pertama selesai.',
              ),
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
          ),
      ],
    );
    final emailField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Email')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          prefix: prefixIcon(FluentIcons.mail),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty || !text.contains('@')) {
              return UiText.t(context, 'Email tidak valid');
            }
            return null;
          },
        ),
        if (!compactLandscape)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              UiText.t(
                  context, 'Kami akan mengirim tautan verifikasi ke email ini.'),
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
          ),
      ],
    );
    final passwordField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Password')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _password,
          obscureText: !_showPassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: (_) => setState(() {}),
          prefix: prefixIcon(FluentIcons.lock),
          suffix: Padding(
            padding: suffixPad,
            child: Tooltip(
              message: _showPassword
                  ? UiText.t(context, 'Sembunyikan password')
                  : UiText.t(context, 'Lihat password'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: () =>
                    setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword ? FluentIcons.hide : FluentIcons.eye_shadow,
                  size: 18,
                ),
              ),
            ),
          ),
          validator: (value) => (value == null || value.length < 8)
              ? UiText.t(context, 'Minimal 8 karakter')
              : null,
        ),
        if (_capsLock)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              UiText.t(context, 'Caps Lock aktif'),
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
          ),
        if (_password.text.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 1; i <= 3; i++)
                Expanded(
                  child: Container(
                    height: 4,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: i <= strength
                          ? strengthColor
                          : theme.resources.dividerStrokeColorDefault,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              Text(
                strengthLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: strengthColor,
                ),
              ),
            ],
          ),
        ],
      ],
    );
    final confirmField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(context, UiText.t(context, 'Ulangi password')),
        TextFormBox(
          padding: _fieldPadding,
          style: _fieldStyle,
          controller: _confirm,
          obscureText: !_showConfirm,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          prefix: prefixIcon(FluentIcons.password_field),
          suffix: Padding(
            padding: suffixPad,
            child: Tooltip(
              message: _showConfirm
                  ? UiText.t(context, 'Sembunyikan password')
                  : UiText.t(context, 'Lihat password'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: () =>
                    setState(() => _showConfirm = !_showConfirm),
                icon: Icon(
                  _showConfirm ? FluentIcons.hide : FluentIcons.eye_shadow,
                  size: 18,
                ),
              ),
            ),
          ),
          validator: (value) => value == _password.text
              ? null
              : UiText.t(context, 'Konfirmasi password tidak sama'),
          onFieldSubmitted: (_) => _submit(),
        ),
      ],
    );
    final consentRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            checked: _accepted,
            onChanged: (value) => setState(() => _accepted = value == true),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(
                onTap: () => setState(() => _accepted = !_accepted),
                child: Text(
                  '${UiText.t(context, 'Saya setuju dengan')} ',
                  style: TextStyle(fontSize: 11.5, color: muted),
                ),
              ),
              GestureDetector(
                onTap: () => _open(AppConfig.privacyUrl),
                child: Text(
                  UiText.t(context, 'Kebijakan Privasi'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              Text(' · ', style: TextStyle(fontSize: 11.5, color: muted)),
              GestureDetector(
                onTap: () => _open(AppConfig.termsUrl),
                child: Text(
                  UiText.t(context, 'Syarat & Ketentuan'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final submitButton = SizedBox(
      height: compactLandscape ? 40 : 44,
      child: FilledButton(
        onPressed: _busy || !_accepted ? null : _submit,
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: ProgressRing(strokeWidth: 2),
              )
            : Text(UiText.t(context, 'Daftar')),
      ),
    );
    final backLink = SizedBox(
      height: 38,
      child: Button(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        style: ButtonStyle(
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStatePropertyAll(accent),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: BorderSide.none,
            ),
          ),
        ),
        child: Text(
          UiText.t(context, 'Sudah punya akun? Masuk'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
    final heading = Text(
      UiText.t(context, 'Buat akun ByDerr'),
      style: TextStyle(
        fontSize: compactLandscape ? 17 : 20,
        fontWeight: FontWeight.w800,
      ),
    );

    if (compactLandscape) {
      return Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      nameField,
                      SizedBox(height: gap),
                      usernameField,
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      referralField,
                      SizedBox(height: gap),
                      emailField,
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      passwordField,
                      SizedBox(height: gap),
                      confirmField,
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            consentRow,
            if (_error != null) ...[
              const SizedBox(height: 6),
              InlineMessage(_error!, isError: true),
            ],
            const SizedBox(height: 8),
            submitButton,
          ],
        ),
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          if (!wide) ...[
            const SizedBox(height: 6),
            Text(
              UiText.t(context,
                  'Akun personal dibuat otomatis. Akun usaha bisa ditambah nanti.'),
              style: TextStyle(fontSize: 13, color: muted),
            ),
          ],
          SizedBox(height: wide ? 12 : 14),
          nameField,
          SizedBox(height: gap),
          usernameField,
          SizedBox(height: gap),
          referralField,
          SizedBox(height: gap),
          emailField,
          SizedBox(height: gap),
          passwordField,
          SizedBox(height: gap),
          confirmField,
          const SizedBox(height: 8),
          consentRow,
          if (_error != null) ...[
            const SizedBox(height: 10),
            InlineMessage(_error!, isError: true),
          ],
          SizedBox(height: wide ? 8 : 10),
          submitButton,
          if (!wide) ...[
            const SizedBox(height: 2),
            Center(child: backLink),
            const SizedBox(height: 4),
            _footer(context),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(
        color: theme.resources.controlStrokeColorDefault.withValues(alpha: 0.6),
      ),
    );
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Daftar'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          SizedBox(
            height: 34,
            child: Button(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
                backgroundColor: WidgetStatePropertyAll(
                  theme.resources.controlFillColorDefault,
                ),
                shape: WidgetStatePropertyAll(actionShape),
              ),
              child: Text(
                UiText.t(context, 'Masuk'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _languageButton(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final landscape = constraints.maxWidth > constraints.maxHeight;
            final compactLandscape =
                constraints.maxWidth >= 640 && landscape && constraints.maxWidth < 1000;
            final wide = constraints.maxWidth >= 1000 && landscape;
            final form = _buildForm(
              context,
              theme,
              wide: wide,
              compactLandscape: compactLandscape,
            );
            if (compactLandscape) {
              return Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    16 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: theme.cardColor.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.resources.dividerStrokeColorDefault,
                        ),
                      ),
                      child: form,
                    ),
                  ),
                ),
              );
            }
            if (!wide) {
              return Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    12,
                    20,
                    24 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: form,
                  ),
                ),
              );
            }
            return Row(
              children: [
                Expanded(child: _brandPanel(context, theme)),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                          decoration: BoxDecoration(
                            color: theme.cardColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: theme.resources.dividerStrokeColorDefault,
                            ),
                          ),
                          child: form,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
