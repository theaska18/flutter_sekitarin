import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Konfirmasi 2FA')),
        content: TextField(
          controller: code,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: '6-digit',
            counterText: '',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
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
        await showDialog<void>(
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Matikan 2FA')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_t('Masukkan kode autentikator atau kode backup untuk mematikan 2FA.'),
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            TextField(
              controller: code,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '6-digit / backup',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('2FA dimatikan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_t('Autentikasi dua faktor (2FA)'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _enabled ? Icons.verified_user : Icons.shield_outlined,
                                color: _enabled ? scheme.primary : scheme.outline,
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
                              color: scheme.onSurfaceVariant,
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
                  ),
                  if (_setupSecret != null) ...[
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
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
                                    fontSize: 11, color: scheme.onSurfaceVariant)),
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
                                IconButton(
                                  tooltip: UiText.t(context, 'Salin'),
                                  icon: const Icon(Icons.copy, size: 17),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                        ClipboardData(text: _setupSecret!));
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(UiText.t(
                                                context, 'Kode disalin.'))),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                            if (_setupUri != null && _setupUri!.isNotEmpty)
                              SelectableText(
                                _setupUri!,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: _busy ? null : _confirm,
                              icon: const Icon(Icons.check, size: 16),
                              label: Text(_t('Konfirmasi 2FA')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
