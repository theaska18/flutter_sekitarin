import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// TOTP two-factor authentication for the signed-in app user.
class TwoFactorScreen extends StatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  State<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends State<TwoFactorScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _enabled = false;
  bool _pending = false;
  int _backupRemaining = 0;
  String? _setupSecret;
  String? _setupUri;

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('me/security/totp');
      if (!mounted) return;
      setState(() {
        _enabled = data['enabled'] == true;
        _pending = data['pending'] == true;
        _backupRemaining = data['backup_remaining'] is int
            ? data['backup_remaining'] as int
            : 0;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post('me/security/totp/setup', {});
      if (!mounted) return;
      setState(() {
        _setupSecret = '${data['secret'] ?? ''}';
        _setupUri = '${data['otpauth_uri'] ?? ''}';
        _pending = true;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final code = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Konfirmasi 2FA')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('6-digit', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            TextBox(
              controller: code,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    final codeText = code.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    code.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .post('me/security/totp/confirm', {'code': codeText});
      final backups = (data['backup_codes'] as List? ?? []).map((e) => '$e').toList();
      if (!mounted) return;
      setState(() {
        _enabled = true;
        _pending = false;
        _setupSecret = null;
        _setupUri = null;
        _backupRemaining = backups.length;
      });
      if (mounted) {
        await showAppDialog<void>(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title: Text(_t('Kode backup')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_t('Simpan kode backup ini di tempat aman.'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                SelectableText(
                  backups.join('\n'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                  ),
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(UiText.t(dialogContext, 'Tutup')),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    if (_busy) return;
    final code = TextEditingController();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Matikan 2FA')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t('Masukkan kode autentikator atau kode backup untuk mematikan 2FA.'),
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            const Text('6-digit / backup', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            TextBox(
              controller: code,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    final codeText = code.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    code.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('me/security/totp/disable', {'code': codeText});
      if (!mounted) return;
      setState(() {
        _enabled = false;
        _pending = false;
        _backupRemaining = 0;
      });
      if (mounted) {
        showAppToast(context, _t('2FA dimatikan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
          _t('Autentikasi dua faktor (2FA)'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding:
                    const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 28),
                children: [
                  Card(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FluentIcons.shield,
                              color: _enabled ? accent : muted,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _enabled ? _t('2FA aktif') : _t('2FA nonaktif'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _t('Gunakan aplikasi autentikator (Google Authenticator, Authy, 1Password) untuk kode 6 digit saat login.'),
                          style: TextStyle(
                            fontSize: 12,
                            color: muted,
                          ),
                        ),
                        if (_enabled) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${_t('Kode backup tersisa')}: $_backupRemaining',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: _busy ? null : _disable,
                            child: Text(_t('Matikan 2FA')),
                          ),
                        ] else if (_setupSecret == null) ...[
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: _busy ? null : _setup,
                            child: Text(_pending
                                ? _t('Mulai ulang pengaturan 2FA')
                                : _t('Aktifkan 2FA')),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_setupSecret != null) ...[
                    const SizedBox(height: 8),
                    Card(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _t('Tambahkan kunci ini ke aplikasi autentikator, lalu masukkan kode 6 digit.'),
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Text(_t('Secret 2FA'),
                              style: TextStyle(
                                  fontSize: 11, color: muted)),
                          Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  _setupSecret!,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: UiText.t(context, 'Salin'),
                                child: IconButton(
                                  iconButtonMode: IconButtonMode.small,
                                  icon: const Icon(FluentIcons.copy, size: 17),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                        ClipboardData(text: _setupSecret!));
                                    if (context.mounted) {
                                      showAppToast(
                                          context,
                                          UiText.t(
                                              context, 'Kode disalin.'));
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          if (_setupUri != null && _setupUri!.isNotEmpty)
                            SelectableText(
                              _setupUri!,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: muted,
                              ),
                            ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: _busy ? null : _confirm,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(FluentIcons.check_mark, size: 16),
                                const SizedBox(width: 6),
                                Text(_t('Konfirmasi 2FA')),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
