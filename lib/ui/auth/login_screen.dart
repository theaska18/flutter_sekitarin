import 'package:fluent_ui/fluent_ui.dart';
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
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'pin_pad.dart';
import 'forgot_password_screen.dart';
import 'qr_login_dialog.dart';
import 'register_screen.dart';
import '../widgets/app_dialog.dart';
import '../widgets/inline_message.dart';

const EdgeInsets _fieldPadding = EdgeInsets.symmetric(
  horizontal: 10,
  vertical: 10,
);
const TextStyle _fieldStyle = TextStyle(fontSize: 14);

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
      if (!mounted) return;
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
          FluentPageRoute<bool>(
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
    final confirmed = await showAppDialog<bool>(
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
          Button(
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
    final theme = FluentTheme.of(context);
    return SizedBox(
      width: 38,
      height: 38,
      child: Tooltip(
        message: UiText.t(context, 'Bahasa'),
        child: IconButton(
          icon: const Icon(FluentIcons.translate, size: 18),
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
      crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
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
              child: Text(UiText.t(context, 'Kebijakan Privasi'), style: linkStyle),
            ),
            Text(' · ', style: TextStyle(fontSize: 10.5, color: muted)),
            GestureDetector(
              onTap: () => _open(AppConfig.termsUrl),
              child: Text(UiText.t(context, 'Syarat & Ketentuan'), style: linkStyle),
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandPanel(BuildContext context, FluentThemeData theme, AppLocalizations l10n) {
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 480;
        Widget feature(IconData icon, String label) => Padding(
              padding: EdgeInsets.only(bottom: compact ? 8 : 12),
              child: Row(
                mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Container(
                    width: compact ? 26 : 34,
                    height: compact ? 26 : 34,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: compact ? 14 : 18, color: accent),
                  ),
                  SizedBox(width: compact ? 8 : 12),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: compact ? 12.5 : 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
        final features = [
          (FluentIcons.chat, UiText.t(context, 'Chat')),
          (FluentIcons.map_pin, UiText.t(context, 'Peta')),
          (FluentIcons.shop, UiText.t(context, 'Bisnis')),
          (FluentIcons.receipt_processing, UiText.t(context, 'Order')),
        ];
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
          padding: EdgeInsets.all(compact ? 18 : 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ByderrLogo(height: compact ? 42 : 58),
                  SizedBox(height: compact ? 8 : 18),
                  Text(
                    l10n.tagline,
                    style: TextStyle(
                      fontSize: compact ? 13 : 15.5,
                      height: 1.4,
                      color: muted,
                    ),
                  ),
                  SizedBox(height: compact ? 10 : 24),
                  if (compact)
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        for (final item in features) feature(item.$1, item.$2),
                      ],
                    )
                  else
                    for (final item in features) feature(item.$1, item.$2),
                  SizedBox(height: compact ? 8 : 24),
                  _footer(context, start: true),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Desktop browsers must sign in by scanning a QR with the signed-in phone.
  Widget _buildWebQrLogin(
    BuildContext context,
    FluentThemeData theme,
    AppLocalizations l10n,
  ) {
    final scheme = theme.cardColor;
    final panel = Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: scheme,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.resources.dividerStrokeColorDefault,
        ),
      ),
      child: const QrLoginPanel(),
    );
    return AppScaffold(
      body: SafeArea(
        child: Stack(
          children: [
            PositionedDirectional(
              top: 6,
              end: 10,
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
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.resources.textFillColorSecondary,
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

  Widget _fieldLabel(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );

  Widget _buildForm(
    BuildContext context,
    AuthStore auth,
    List<Map<String, dynamic>> saved,
    AppLocalizations l10n,
    FluentThemeData theme,
    bool wide,
  ) {
    final muted = theme.resources.textFillColorSecondary;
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
              style: TextStyle(
                fontSize: 13,
                color: muted,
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
                style: const TextStyle(
                  fontSize: 13,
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
                    style: TextStyle(
                      fontSize: 11,
                      color: muted,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
          ],
          SizedBox(height: wide ? 4 : 24),
          _fieldLabel(context, l10n.email),
          TextFormBox(
            controller: _email,
            padding: _fieldPadding,
            style: _fieldStyle,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            prefix: const Padding(
              padding: EdgeInsetsDirectional.only(start: 10, end: 6),
              child: Icon(FluentIcons.mail, size: 18),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty || !text.contains('@')) {
                return UiText.t(context, 'Email tidak valid');
              }
              return null;
            },
          ),
          SizedBox(height: wide ? 8 : 14),
          _fieldLabel(context, l10n.password),
          TextFormBox(
            controller: _password,
            padding: _fieldPadding,
            style: _fieldStyle,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) {
              final active = HardwareKeyboard.instance.lockModesEnabled.contains(KeyboardLockMode.capsLock);
              if (_capsLock != active) setState(() => _capsLock = active);
            },
            prefix: const Padding(
              padding: EdgeInsetsDirectional.only(start: 10, end: 6),
              child: Icon(FluentIcons.lock, size: 18),
            ),
            suffix: Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: Tooltip(
                message: _showPassword
                    ? UiText.t(context, 'Sembunyikan password')
                    : UiText.t(context, 'Lihat password'),
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  onPressed: () => setState(
                    () => _showPassword = !_showPassword,
                  ),
                  icon: Icon(
                    _showPassword
                        ? FluentIcons.hide
                        : FluentIcons.view,
                    size: 18,
                  ),
                ),
              ),
            ),
            validator: (value) => (value == null || value.isEmpty)
                ? UiText.t(context, 'Password wajib diisi')
                : null,
            onFieldSubmitted: (_) => _submit(),
          ),
          if (_capsLock)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                UiText.t(context, 'Caps Lock aktif'),
                style: TextStyle(fontSize: 10.5, color: muted),
              ),
            ),
          if (_totpRequired) ...[
            const SizedBox(height: 14),
            _fieldLabel(context, UiText.t(context, 'Kode autentikator 2FA')),
            TextFormBox(
              controller: _totp,
              padding: _fieldPadding,
              style: _fieldStyle,
              keyboardType: TextInputType.number,
              maxLength: 12,
              prefix: const Padding(
                padding: EdgeInsetsDirectional.only(start: 10, end: 6),
                child: Icon(FluentIcons.shield, size: 18),
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 32,
              child: Button(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).push(
                          FluentPageRoute<void>(
                            builder: (_) => ForgotPasswordScreen(
                              initialEmail: _email.text.trim(),
                            ),
                          ),
                        ),
                style: ButtonStyle(
                  backgroundColor:
                      const WidgetStatePropertyAll(Colors.transparent),
                  foregroundColor: WidgetStatePropertyAll(
                    theme.accentColor.normal,
                  ),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: BorderSide.none,
                    ),
                  ),
                ),
                child: Text(
                  l10n.forgotPassword,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            InlineMessage(_error!, isError: true),
          ],
          SizedBox(height: wide ? 8 : 14),
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(l10n.signIn),
            ),
          ),
          SizedBox(height: wide ? 6 : 10),
          SizedBox(
            height: 40,
            child: Button(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                        FluentPageRoute<void>(
                          builder: (_) => const RegisterScreen(),
                        ),
                      ),
              style: ButtonStyle(
                backgroundColor:
                    const WidgetStatePropertyAll(Colors.transparent),
                foregroundColor: WidgetStatePropertyAll(
                  theme.accentColor.normal,
                ),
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
                l10n.noAccountRegister,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (!wide) ...[
            const SizedBox(height: 12),
            _footer(context),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStore>();
    final saved = auth.savedSessions;
    if (isDesktopClient) return _buildWebQrLogin(context, theme, l10n);
    return AppScaffold(
      body: SafeArea(
        child: Stack(
          children: [
            PositionedDirectional(
              top: 6,
              end: 10,
              child: _languageButton(context),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 640 &&
                    constraints.maxWidth > constraints.maxHeight;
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
                return Row(
                  children: [
                    Expanded(child: _brandPanel(context, theme, l10n)),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 52, 16, 8),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Container(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 12),
                              decoration: BoxDecoration(
                                color: theme.cardColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: theme
                                      .resources.dividerStrokeColorDefault,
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
    final theme = FluentTheme.of(context);
    final name = '${entry['display_name'] ?? entry['email'] ?? UiText.t(context, 'Akun')}';
    final email = '${entry['email'] ?? ''}';
    final account = <String, dynamic>{
      'avatar_media_id': entry['avatar_media_id'],
      'type_code': 'personal',
    };
    return HoverButton(
      onPressed: busy ? null : onTap,
      builder: (context, states) => Container(
        decoration: BoxDecoration(
          color: theme.cardColor.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: states.isHovered
                ? theme.resources.controlStrokeColorDefault
                : theme.resources.dividerStrokeColorDefault,
          ),
        ),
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
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.resources.textFillColorSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (busy)
              const SizedBox(
                width: 20,
                height: 20,
                child: ProgressRing(strokeWidth: 2),
              )
            else ...[
              Tooltip(
                message: UiText.t(context, 'Hapus akun'),
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  onPressed: onDelete,
                  icon: const Icon(FluentIcons.chrome_close, size: 18),
                ),
              ),
              const Icon(FluentIcons.chevron_right),
            ],
          ],
        ),
      ),
    );
  }
}
