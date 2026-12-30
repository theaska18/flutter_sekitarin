import 'dart:async';

import 'package:flutter/material.dart';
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
import '../theme.dart';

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
          UiText.t(context, 'Saya setuju dengan') + ' ' +
              UiText.t(context, 'Kebijakan Privasi'));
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
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _languageButton(BuildContext context) {
    return IconButton(
      tooltip: UiText.t(context, 'Bahasa'),
      icon: const Icon(Icons.translate, size: 20),
      onPressed: () async {
        final selected = await showLanguageSheet(context);
        if (selected != null) {
          await LocaleController.instance.select(selected);
        }
      },
    );
  }

  Widget _footer(BuildContext context, {bool start = false}) {
    final scheme = Theme.of(context).colorScheme;
    final linkStyle = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      color: scheme.primary,
    );
    return Column(
      crossAxisAlignment:
          start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          _version.isEmpty ? 'ByDerr Beta' : 'v$_version · ByDerr Beta',
          textAlign: start ? TextAlign.start : TextAlign.center,
          style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: start ? WrapAlignment.start : WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: () => _open(AppConfig.privacyUrl),
              child: Text(UiText.t(context, 'Kebijakan Privasi'),
                  style: linkStyle),
            ),
            Text(' · ',
                style:
                    TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
            InkWell(
              onTap: () => _open(AppConfig.termsUrl),
              child: Text(UiText.t(context, 'Syarat & Ketentuan'),
                  style: linkStyle),
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandPanel(BuildContext context, ThemeData theme) {
    final scheme = theme.colorScheme;
    Widget feature(IconData icon, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: scheme.primary),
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
            scheme.primary.withValues(alpha: 0.16),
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
                    fontSize: 15, height: 1.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 26),
              feature(Icons.chat_bubble_outline, UiText.t(context, 'Chat')),
              feature(Icons.map_outlined, UiText.t(context, 'Peta')),
              feature(Icons.storefront_outlined, UiText.t(context, 'Bisnis')),
              feature(Icons.receipt_long_outlined, UiText.t(context, 'Order')),
              const SizedBox(height: 26),
              _footer(context, start: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, ThemeData theme, bool wide) {
    final scheme = theme.colorScheme;
    final gap = wide ? 10.0 : 14.0;
    final statusText = switch (_handleStatus) {
      _HandleStatus.checking => UiText.t(context, 'Memeriksa…'),
      _HandleStatus.available => UiText.t(context, 'Username tersedia'),
      _HandleStatus.taken => UiText.t(context, 'Username sudah dipakai'),
      _ => UiText.t(context,
          '3–40 karakter: huruf kecil, angka, titik, atau garis bawah.'),
    };
    final statusColor = _handleStatus == _HandleStatus.taken
        ? scheme.error
        : _handleStatus == _HandleStatus.available
            ? context.sekitar.success
            : scheme.onSurfaceVariant;
    final strength = _strength;
    final strengthLabel = strength == 1
        ? UiText.t(context, 'Lemah')
        : strength == 2
            ? UiText.t(context, 'Cukup')
            : UiText.t(context, 'Kuat');
    final strengthColor = strength == 1
        ? scheme.error
        : strength == 2
            ? context.sekitar.warningBright
            : context.sekitar.success;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            UiText.t(context, 'Buat akun ByDerr'),
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (!wide) ...[
            const SizedBox(height: 6),
            Text(
              UiText.t(context,
                  'Akun personal dibuat otomatis. Akun usaha bisa ditambah nanti.'),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          SizedBox(height: wide ? 16 : 22),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Nama'),
              prefixIcon: const Icon(Icons.person_outline),
            ),
            validator: (value) => (value == null || value.trim().isEmpty)
                ? UiText.t(context, 'Nama wajib diisi')
                : null,
          ),
          SizedBox(height: gap),
          TextFormField(
            controller: _username,
            textInputAction: TextInputAction.next,
            onChanged: _onUsernameChanged,
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Username'),
              prefixText: '@',
              helperText: statusText,
              helperMaxLines: 3,
              helperStyle: TextStyle(fontSize: 10.5, color: statusColor),
              suffixIcon: _handleStatus == _HandleStatus.checking
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _handleStatus == _HandleStatus.available
                      ? Icon(Icons.check_circle,
                          color: context.sekitar.success, size: 20)
                      : _handleStatus == _HandleStatus.taken
                          ? Icon(Icons.cancel, color: scheme.error, size: 20)
                          : null,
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
          SizedBox(height: gap),
          TextFormField(
            controller: _referral,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Kode undangan (opsional)'),
              prefixIcon: const Icon(Icons.card_giftcard_outlined),
              helperText: UiText.t(
                context,
                'Dapatkan hadiah untuk pengundang setelah transaksi pertama selesai.',
              ),
              helperMaxLines: 2,
              helperStyle: const TextStyle(fontSize: 10.5),
            ),
          ),
          SizedBox(height: gap),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Email'),
              prefixIcon: const Icon(Icons.mail_outline),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty || !text.contains('@')) {
                return UiText.t(context, 'Email tidak valid');
              }
              return null;
            },
          ),
          const SizedBox(height: 4),
          Text(
            UiText.t(context,
                'Kami akan mengirim tautan verifikasi ke email ini.'),
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
          SizedBox(height: gap),
          TextFormField(
            controller: _password,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Password'),
              helperText:
                  _capsLock ? UiText.t(context, 'Caps Lock aktif') : null,
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _showPassword
                    ? UiText.t(context, 'Sembunyikan password')
                    : UiText.t(context, 'Lihat password'),
                onPressed: () =>
                    setState(() => _showPassword = !_showPassword),
                icon: Icon(_showPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined),
              ),
            ),
            validator: (value) => (value == null || value.length < 8)
                ? UiText.t(context, 'Minimal 8 karakter')
                : null,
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
                            : scheme.surfaceContainerHighest,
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
          SizedBox(height: gap),
          TextFormField(
            controller: _confirm,
            obscureText: !_showConfirm,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: UiText.t(context, 'Ulangi password'),
              prefixIcon: const Icon(Icons.lock_reset),
              suffixIcon: IconButton(
                tooltip: _showConfirm
                    ? UiText.t(context, 'Sembunyikan password')
                    : UiText.t(context, 'Lihat password'),
                onPressed: () =>
                    setState(() => _showConfirm = !_showConfirm),
                icon: Icon(_showConfirm
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined),
              ),
            ),
            validator: (value) => value == _password.text
                ? null
                : UiText.t(context, 'Konfirmasi password tidak sama'),
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _accepted,
                onChanged: (value) =>
                    setState(() => _accepted = value == true),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${UiText.t(context, 'Saya setuju dengan')} ',
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                    InkWell(
                      onTap: () => _open(AppConfig.privacyUrl),
                      child: Text(
                        UiText.t(context, 'Kebijakan Privasi'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    Text(' · ',
                        style: TextStyle(
                            fontSize: 11, color: scheme.onSurfaceVariant)),
                    InkWell(
                      onTap: () => _open(AppConfig.termsUrl),
                      child: Text(
                        UiText.t(context, 'Syarat & Ketentuan'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy || !_accepted ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Daftar')),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Sudah punya akun? Masuk')),
          ),
          if (!wide) ...[
            const SizedBox(height: 14),
            _footer(context),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Daftar')),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Masuk')),
          ),
          _languageButton(context),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final form = _buildForm(context, theme, wide);
            if (!wide) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: form,
                  ),
                ),
              );
            }
            final scheme = theme.colorScheme;
            return Row(
              children: [
                Expanded(child: _brandPanel(context, theme)),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color:
                                  scheme.outlineVariant.withValues(alpha: 0.45),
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
