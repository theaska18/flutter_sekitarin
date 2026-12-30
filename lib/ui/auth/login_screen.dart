import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../core/client_platform.dart';
import '../../core/api_exception.dart';
import '../../state/locale_controller.dart';
import '../widgets/language_sheet.dart';
import '../../state/auth_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../widgets/account_avatar.dart';
import '../widgets/byderr_logo.dart';
import 'pin_pad.dart';
import 'forgot_password_screen.dart';
import 'qr_login_dialog.dart';
import 'register_screen.dart';
import '../widgets/app_dialog.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();
  bool _totpRequired = false;
  bool _busy = false;
  bool _showPassword = false;
  bool _capsLock = false;
  String? _error;
  int? _busyUserId;
  String _version = '';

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
    final active = HardwareKeyboard.instance.lockModesEnabled.contains(KeyboardLockMode.capsLock);
    if (_capsLock != active && mounted) {
      setState(() => _capsLock = active);
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _email.dispose();
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthStore>().login(
        _email.text,
        _password.text,
        totp: _totpRequired ? _totp.text : null,
      );
    } on ApiException catch (error) {
      setState(() {
        if (error.code == 'totp_required') {
          _totpRequired = true;
        }
        _error = error.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _switchTo(Map<String, dynamic> entry) async {
    final userId = entry['user_id'];
    final id = userId is int ? userId : int.tryParse('$userId');
    if (id == null) return;
    setState(() {
      _busyUserId = id;
      _error = null;
    });
    final auth = context.read<AuthStore>();
    try {
      final hasPin = await auth.hasPinFor(id);
      if (!mounted) return;
      if (hasPin) {
        final verified = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => PinEntryScreen(userId: id),
          ),
        );
        if (!mounted || verified != true) return;
      }
      final ok = await auth.switchTo(id);
      if (!mounted) return;
      if (!ok) {
        final message = auth.lastError;
        setState(() => _error = message);
        if (message != null && message.isNotEmpty) {
          showErrorSnack(context, message);
        }
      }
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  Future<void> _deleteSaved(Map<String, dynamic> entry) async {
    final name = '${entry['display_name'] ?? entry['email'] ?? UiText.t(context, 'Akun')}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus akun tersimpan?')),
        content: Text(
          UiText.t(
            dialogContext,
            '{0} akan dihapus dari daftar masuk perangkat ini.',
            [name],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final userId = entry['user_id'];
    final id = userId is int ? userId : int.tryParse('$userId');
    if (id == null) return;
    await context.read<AuthStore>().forgetSession(id);
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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
      crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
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
              child: Text(UiText.t(context, 'Kebijakan Privasi'), style: linkStyle),
            ),
            Text(' · ', style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
            InkWell(
              onTap: () => _open(AppConfig.termsUrl),
              child: Text(UiText.t(context, 'Syarat & Ketentuan'), style: linkStyle),
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandPanel(BuildContext context, ThemeData theme, AppLocalizations l10n) {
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
              Text(
                label,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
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
                l10n.tagline,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 28),
              feature(Icons.chat_bubble_outline, UiText.t(context, 'Chat')),
              feature(Icons.map_outlined, UiText.t(context, 'Peta')),
              feature(Icons.storefront_outlined, UiText.t(context, 'Bisnis')),
              feature(Icons.receipt_long_outlined, UiText.t(context, 'Order')),
              const SizedBox(height: 30),
              _footer(context, start: true),
            ],
          ),
        ),
      ),
    );
  }

  /// Desktop browsers must sign in by scanning a QR with the signed-in phone.
  Widget _buildWebQrLogin(
    BuildContext context,
    ThemeData theme,
    AppLocalizations l10n,
  ) {
    final scheme = theme.colorScheme;
    final panel = Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: const QrLoginPanel(),
    );
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 2,
              right: 4,
              child: _languageButton(context),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                if (!wide) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 44, 24, 24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: ByderrLogo(height: 54)),
                            const SizedBox(height: 14),
                            Text(
                              l10n.tagline,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            panel,
                            const SizedBox(height: 16),
                            _footer(context),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Row(
                  children: [
                    Expanded(child: _brandPanel(context, theme, l10n)),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: panel,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    AuthStore auth,
    List<Map<String, dynamic>> saved,
    AppLocalizations l10n,
    ThemeData theme,
    bool wide,
  ) {
    final scheme = theme.colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide) ...[
            const Center(child: ByderrLogo(height: 54)),
            const SizedBox(height: 16),
            Text(
              l10n.tagline,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.savedAccounts,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (final entry in saved) ...[
              _SavedAccountTile(
                entry: entry,
                busy: _busyUserId ==
                    (entry['user_id'] is int
                        ? entry['user_id'] as int
                        : int.tryParse('${entry['user_id']}')),
                onTap: () => _switchTo(entry),
                onDelete: () => _deleteSaved(entry),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    l10n.signInOther,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
          ],
          const SizedBox(height: 24),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: l10n.email,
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
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) {
              final active = HardwareKeyboard.instance.lockModesEnabled.contains(KeyboardLockMode.capsLock);
              if (_capsLock != active) setState(() => _capsLock = active);
            },
            decoration: InputDecoration(
              labelText: l10n.password,
              prefixIcon: const Icon(Icons.lock_outline),
              helperText:
                  _capsLock ? UiText.t(context, 'Caps Lock aktif') : null,
              suffixIcon: IconButton(
                tooltip: _showPassword
                    ? UiText.t(context, 'Sembunyikan password')
                    : UiText.t(context, 'Lihat password'),
                onPressed: () => setState(
                  () => _showPassword = !_showPassword,
                ),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: (value) => (value == null || value.isEmpty)
                ? UiText.t(context, 'Password wajib diisi')
                : null,
            onFieldSubmitted: (_) => _submit(),
          ),
          if (_totpRequired) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _totp,
              keyboardType: TextInputType.number,
              maxLength: 12,
              decoration: InputDecoration(
                labelText: UiText.t(context, 'Kode autentikator 2FA'),
                prefixIcon: const Icon(Icons.verified_user_outlined),
                counterText: '',
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ForgotPasswordScreen(
                            initialEmail: _email.text.trim(),
                          ),
                        ),
                      ),
              child: Text(l10n.forgotPassword),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.signIn),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const RegisterScreen(),
                      ),
                    ),
            child: Text(l10n.noAccountRegister),
          ),
          if (!wide) ...[
            const SizedBox(height: 16),
            _footer(context),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStore>();
    final saved = auth.savedSessions;
    if (isDesktopClient) return _buildWebQrLogin(context, theme, l10n);
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 2,
              right: 4,
              child: _languageButton(context),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final form = _buildForm(
                  context,
                  auth,
                  saved,
                  l10n,
                  theme,
                  wide,
                );
                if (!wide) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 44, 24, 24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: form,
                      ),
                    ),
                  );
                }
                final scheme = theme.colorScheme;
                return Row(
                  children: [
                    Expanded(child: _brandPanel(context, theme, l10n)),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Container(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 24, 20, 20),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.45),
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
          ],
        ),
      ),
    );
  }
}

class _SavedAccountTile extends StatelessWidget {
  const _SavedAccountTile({
    required this.entry,
    required this.busy,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> entry;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = '${entry['display_name'] ?? entry['email'] ?? UiText.t(context, 'Akun')}';
    final email = '${entry['email'] ?? ''}';
    final account = <String, dynamic>{
      'avatar_media_id': entry['avatar_media_id'],
      'type_code': 'personal',
    };
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              AccountAvatar(account: account, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                IconButton(
                  tooltip: UiText.t(context, 'Hapus akun'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.close, size: 18),
                ),
                const Icon(Icons.chevron_right),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
