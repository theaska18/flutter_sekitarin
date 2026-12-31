import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';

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
  String? _error;

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AuthStore>().api.get('me/security/totp');
      if (!mounted) return;
      setState(() {
        _enabled = data['enabled'] == true;
        _pending = data['pending'] == true;
        _backupRemaining = data['backup_remaining'] is int
            ? data['backup_remaining'] as int
            : 0;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'me/security/totp/setup',
        {},
      );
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
        title: Text(UiText.t(dialogContext, 'Konfirmasi 2FA')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(dialogContext, 'Kode 6 digit'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            TextBox(
              controller: code,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              style: const TextStyle(fontSize: 15, letterSpacing: 2),
              prefix: const Padding(
                padding: EdgeInsetsDirectional.only(start: 10, end: 6),
                child: Icon(FluentIcons.password_field, size: 18),
              ),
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
      final data = await context.read<AuthStore>().api.post(
        'me/security/totp/confirm',
        {'code': codeText},
      );
      final backups = (data['backup_codes'] as List? ?? [])
          .map((e) => '$e')
          .toList();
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
          builder: (dialogContext) {
            final theme = FluentTheme.of(dialogContext);
            final codeBg = Color.alphaBlend(
              theme.resources.controlFillColorDefault,
              Color.alphaBlend(
                theme.cardColor,
                theme.resources.solidBackgroundFillColorBase,
              ),
            );
            return AppAlertDialog(
              title: Text(UiText.t(dialogContext, 'Kode backup')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    UiText.t(dialogContext, 'Simpan kode backup ini di tempat aman.'),
                    style: const TextStyle(fontSize: 12, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: codeBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: theme.resources.dividerStrokeColorDefault,
                      ),
                    ),
                    child: SelectableText(
                      backups.join('\n'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                Button(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: backups.join('\n')),
                    );
                    if (dialogContext.mounted) {
                      showAppToast(
                        dialogContext,
                        UiText.t(dialogContext, 'Kode disalin.'),
                      );
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.copy, size: 14),
                      const SizedBox(width: 5),
                      Text(UiText.t(dialogContext, 'Salin')),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(UiText.t(dialogContext, 'Tutup')),
                ),
              ],
            );
          },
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
        title: Text(UiText.t(dialogContext, 'Matikan 2FA')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(
                dialogContext,
                'Masukkan kode autentikator atau kode backup untuk mematikan 2FA.',
              ),
              style: const TextStyle(fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 8),
            Text(
              UiText.t(dialogContext, 'Kode 6 digit / kode backup'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            TextBox(
              controller: code,
              autofocus: true,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              style: const TextStyle(fontSize: 14),
              prefix: const Padding(
                padding: EdgeInsetsDirectional.only(start: 10, end: 6),
                child: Icon(FluentIcons.password_field, size: 18),
              ),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Matikan 2FA')),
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
      await context.read<AuthStore>().api.post(
        'me/security/totp/disable',
        {'code': codeText},
      );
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
    final success = context.sekitar.success;
    final danger = context.sekitar.danger;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final subColor = Color.alphaBlend(
      theme.resources.controlFillColorDefault,
      cardColor,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final bottomPad = 16 + MediaQuery.viewPaddingOf(context).bottom;

    Widget card(Widget child) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    final statusIcon = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: (_enabled ? success : muted).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        _enabled ? FluentIcons.shield_solid : FluentIcons.shield,
        size: 18,
        color: _enabled ? success : muted,
      ),
    );

    final statusCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              statusIcon,
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _enabled ? _t('2FA aktif') : _t('2FA nonaktif'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _t(
              'Gunakan aplikasi autentikator (Google Authenticator, Authy, 1Password) untuk kode 6 digit saat login.',
            ),
            style: TextStyle(fontSize: 12, height: 1.35, color: muted),
          ),
          if (_enabled) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: subColor,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(FluentIcons.password_field, size: 16, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_t('Kode backup tersisa')}: $_backupRemaining',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: OutlinedButton(
                onPressed: _busy ? null : _disable,
                style: ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(danger),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: BorderSide(color: danger.withValues(alpha: 0.4)),
                    ),
                  ),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.shield, size: 15),
                    const SizedBox(width: 5),
                    Text(
                      _t('Matikan 2FA'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_setupSecret == null) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: FilledButton(
                onPressed: _busy ? null : _setup,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _pending ? FluentIcons.sync : FluentIcons.shield,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _pending
                          ? _t('Mulai ulang pengaturan 2FA')
                          : _t('Aktifkan 2FA'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );

    Widget? setupCard;
    if (_setupSecret != null) {
      setupCard = card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(FluentIcons.password_field, size: 17, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('Secret 2FA'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                'Tambahkan kunci ini ke aplikasi autentikator, lalu masukkan kode 6 digit.',
              ),
              style: TextStyle(fontSize: 12, height: 1.35, color: muted),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
              decoration: BoxDecoration(
                color: subColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: borderColor),
              ),
              child: Row(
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
                          ClipboardData(text: _setupSecret!),
                        );
                        if (context.mounted) {
                          showAppToast(context, UiText.t(context, 'Kode disalin.'));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (_setupUri != null && _setupUri!.isNotEmpty) ...[
              const SizedBox(height: 6),
              SelectableText(
                _setupUri!,
                maxLines: 3,
                style: TextStyle(fontSize: 10.5, color: muted, height: 1.3),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: FilledButton(
                onPressed: _busy ? null : _confirm,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.check_mark, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      _t('Konfirmasi 2FA'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget body() {
      if (_loading) return const Center(child: ProgressRing());
      if (_error != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InlineMessage(_error!, isError: true),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: OutlinedButton(
                      onPressed: _load,
                      child: Text(_t('Coba lagi')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth >= 640 &&
              constraints.maxWidth > constraints.maxHeight;
          if (setupCard != null && landscape) {
            return ListView(
              padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: statusCard),
                        const SizedBox(width: 12),
                        Expanded(child: setupCard),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: setupCard != null ? 720 : 620,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      statusCard,
                      if (setupCard != null) ...[
                        const SizedBox(height: 10),
                        setupCard,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _t('Autentikasi dua faktor (2FA)'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(top: false, child: body()),
    );
  }
}
