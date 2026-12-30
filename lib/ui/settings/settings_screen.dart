import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/update_service.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../services/push_service.dart';
import '../../state/theme_controller.dart';
import '../common.dart';
import '../profile/business_location_screen.dart';
import '../auth/change_password_screen.dart';
import '../auth/change_pin_screen.dart';
import '../auth/verify_email_screen.dart';
import 'session_devices_screen.dart';
import 'safety_screen.dart';
import 'two_factor_screen.dart';
import 'support_screen.dart';
import 'appearance_settings_screen.dart';
import '../profile/business_verification_screen.dart';
import '../profile/create_account_screen.dart';
import '../../l10n/business_types.dart';
import '../profile/identity_verification_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.highlightRealtimeLocation = false});

  /// Scrolls to and briefly highlights the realtime GPS switch. Used when
  /// another screen needs the user to enable it first.
  final bool highlightRealtimeLocation;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Map<String, bool> _consents = {
    'location': false,
    'notifications': false,
  };
  bool _busy = false;
  Timer? _timer;
  Timer? _highlightTimer;
  bool _expiryRefresh = false;
  bool _realtimeHighlighted = false;
  final GlobalKey _realtimeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadConsents();
    if (widget.highlightRealtimeLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (mounted) _highlightRealtime();
        });
      });
    }
    UpdateService.instance.addListener(_onUpdateChanged);
    UpdateService.instance.refreshStatus();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      setState(() {});
      final now = DateTime.now();
      final expired = context.read<AuthStore>().accounts.any((account) {
        final until = account['active_until'];
        if (account['type_code'] == 'personal' ||
            account['is_active'] == false ||
            until == null) {
          return false;
        }
        final parsed = DateTime.tryParse('$until')?.toLocal();
        return parsed != null && !parsed.isAfter(now);
      });
      if (expired && !_expiryRefresh) {
        _expiryRefresh = true;
        context.read<AuthStore>().refresh().whenComplete(() {
          _expiryRefresh = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _highlightTimer?.cancel();
    UpdateService.instance.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _loadConsents() async {
    try {
      final data = await context.read<AuthStore>().api.get('me/consents');
      final latest = data is Map ? data['latest'] : null;
      if (latest is Map) {
        setState(() {
          _consents['location'] = latest['location'] is Map &&
              latest['location']['granted'] == true;
          _consents['notifications'] = latest['notifications'] is Map &&
              latest['notifications']['granted'] == true;
        });
      }
    } catch (_) {
      // Consent defaults stay off.
    }
  }

  /// One switch controls everything: the location consent and the 3-minute
  /// background updates. Turning it off stops sharing completely.
  Future<void> _setRealtimeLocation(bool value) async {
    final auth = context.read<AuthStore>();
    if (!value) {
      await _setConsent('location', false);
      return;
    }
    await _setConsent('location', true);
    if (!mounted || _consents['location'] != true) return;
    final ok = await auth.setBackgroundLocation(true);
    if (!mounted) return;
    if (!ok) {
      await _setConsent('location', false);
      if (mounted) {
        showErrorSnack(
            context, AppLocalizations.of(context).backgroundLocationDenied);
      }
    }
  }

  Future<void> _setConsent(String scope, bool value) async {
    if (scope == 'notifications' && value) {
      unawaited(PushService.requestWebPermission());
    }
    setState(() => _consents[scope] = value);
    try {
      final auth = context.read<AuthStore>();
      await auth.api.put('me/consents/$scope', {
        'granted': value,
        'policy_version': '1.0',
      });
      if (scope == 'location' && !value) {
        await auth.setBackgroundLocation(false);
      }
      await auth.refresh();
    } catch (error) {
      if (mounted) {
        setState(() => _consents[scope] = !value);
        showErrorSnack(context, error);
      }
    }
  }

  String _updateSubtitle(AppLocalizations l10n) {
    final update = UpdateService.instance;
    switch (update.phase) {
      case UpdatePhase.checking:
        return l10n.checkingUpdate;
      case UpdatePhase.queued:
        return l10n.updateBackground;
      case UpdatePhase.downloading:
        final percent = ((update.progress ?? 0) * 100).round();
        return '${l10n.install}… $percent%';
      case UpdatePhase.ready:
        return '${l10n.readyToInstall} • v${update.version ?? ''}';
      case UpdatePhase.error:
        return update.error ?? l10n.updateFailed;
      case UpdatePhase.idle:
        return l10n.installHint;
    }
  }

  Widget? _updateTrailing(BuildContext context) {
    final update = UpdateService.instance;
    switch (update.phase) {
      case UpdatePhase.queued:
      case UpdatePhase.downloading:
        return TextButton(
          onPressed: update.cancelDownload,
          child: Text(UiText.t(context, 'Batal')),
        );
      case UpdatePhase.ready:
        return FilledButton.tonal(
          onPressed: _installUpdate,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            visualDensity: VisualDensity.compact,
          ),
          child: Text(UiText.t(context, 'Pasang')),
        );
      case UpdatePhase.error:
        return TextButton(
          onPressed: _checkUpdate,
          child: Text(UiText.t(context, 'Coba lagi')),
        );
      case UpdatePhase.checking:
        return const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case UpdatePhase.idle:
        return Icon(Icons.chevron_right, size: 18);
    }
  }

  Future<void> _checkUpdate() async {
    final result = await UpdateService.instance.checkForUpdate(manual: true);
    if (!mounted) return;
    final update = UpdateService.instance;
    final l10n = AppLocalizations.of(context);
    if (result == 'latest') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.upToDate)),
      );
    } else if (result == 'ready') {
      await _installUpdate();
    } else if (result == 'error' && update.error != null) {
      showErrorSnack(context, update.error!);
    } else if (result == 'queued') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.updateBackground)),
      );
    }
  }

  Future<void> _installUpdate() async {
    final opened = await UpdateService.instance.install();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).unknownApps)),
      );
    }
  }

  void _onUpdateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(l10n.logoutTitle),
        content: Text(l10n.logoutBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<AuthStore>().logout();
    }
  }

  void _highlightRealtime() {
    final target = _realtimeKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
        alignment: 0.25,
      );
    }
    setState(() => _realtimeHighlighted = true);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _realtimeHighlighted = false);
    });
  }

  Future<void> _activateAccount(Map<String, dynamic> account) async {
    final auth = context.read<AuthStore>();
    try {
      await auth.api.patch('accounts/${account['account_id']}', {
        'is_active': true,
      });
      await auth.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Aktifkan'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBusinessVerification(Map<String, dynamic> account) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BusinessVerificationScreen(
          accountId: account['account_id'] as int,
        ),
      ),
    );
    if (context.mounted) await context.read<AuthStore>().refresh();
  }

  Future<void> _openBusinessSettings(Map<String, dynamic> account) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BusinessLocationScreen(
          accountId: account['account_id'] as int,
        ),
      ),
    );
    if (changed == true && context.mounted) {
      await context.read<AuthStore>().refresh();
    }
  }

  void _showAbout() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                UiText.t(sheetContext, 'Tentang aplikasi'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'ByDerr Beta · v${UpdateService.instance.installedVersion} '
                '(build ${UpdateService.instance.installedBuild})',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(UiText.t(sheetContext, 'Kebijakan privasi')),
                onTap: () => launchUrl(
                  Uri.parse(AppConfig.privacyUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined),
                title: Text(UiText.t(sheetContext, 'Syarat & Ketentuan')),
                onTap: () => launchUrl(
                  Uri.parse(AppConfig.termsUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.support_agent),
                title: Text(UiText.t(sheetContext, 'Bantuan')),
                subtitle: const Text('support@byderr.com'),
                onTap: _contactSupport,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _contactSupport() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SupportScreen()),
    );
  }

  Future<void> _deleteAccount() async {
    final auth = context.read<AuthStore>();
    final password = TextEditingController();
    final email = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus akun')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                UiText.t(dialogContext,
                    'Akun dan semua datanya akan dihapus permanen. Tindakan ini tidak bisa dibatalkan.'),
              ),
              const SizedBox(height: 10),
              Text(
                UiText.t(dialogContext,
                    'Masukkan password dan ketik email Anda untuk mengonfirmasi.'),
                style: const TextStyle(fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Password'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Email'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              const SizedBox(width: 6),
              AppDangerButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Hapus permanen')),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      password.dispose();
      email.dispose();
      return;
    }
    setState(() => _busy = true);
    try {
      await auth.deleteAccount(
        password: password.text,
        email: email.text,
      );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      password.dispose();
      email.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final identityVerified = auth.user?['identity_verified'] == true ||
        auth.user?['identity_status'] == 'verified';
    final l10n = AppLocalizations.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final sidePadding =
        screenWidth > 944 ? (screenWidth - 920) / 2 : 12.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(sidePadding, 12, sidePadding, 36),
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              identityVerified ? Icons.verified : Icons.verified_user_outlined,
              color: identityVerified ? context.sekitar.success : null,
            ),
            title: Text(UiText.t(context, 'Verifikasi identitas')),
            subtitle: Text(
              identityVerified
                  ? UiText.t(context, 'Terverifikasi')
                  : UiText.t(context, 'Belum terverifikasi'),
              style: TextStyle(
                fontSize: 11,
                color: identityVerified ? context.sekitar.success : null,
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const IdentityVerificationScreen(),
                ),
              );
              if (context.mounted) await auth.refresh();
            },
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                AccountAvatar(
                  account: auth.activeAccount,
                  radius: 22,
                  token: auth.api.accessToken,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${auth.user?['display_name'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${auth.user?['email'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (auth.user?['email_verified'] == true) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.verified,
                              size: 13,
                              color: context.sekitar.success,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (auth.user?['email_verified'] != true)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(l10n.notVerified,
                        style: const TextStyle(fontSize: 10)),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VerifyEmailScreen(),
                        ),
                      );
                      if (context.mounted) await auth.refresh();
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        AnimatedBuilder(
          animation: Listenable.merge(
              [ThemeController.instance, LocaleController.instance]),
          builder: (context, _) {
            final themeLabel = switch (ThemeController.instance.mode) {
              ThemeMode.system => l10n.themeSystem,
              ThemeMode.light => l10n.themeLight,
              ThemeMode.dark => l10n.themeDark,
            };
            final locale = LocaleController.instance;
            final languageLabel = locale.followsSystem
                ? l10n.languageSystem
                : LocaleController.nativeName(locale.code);
            return Card(
              child: ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(l10n.sectionDisplay),
                subtitle: Text('$themeLabel · $languageLabel'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AppearanceSettingsScreen(),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        _SectionTitle(l10n.sectionAccount),
        Card(
          child: Column(
            children: [
              for (final account in auth.accounts)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  leading: AccountAvatar(
                    account: account,
                    radius: 20,
                    token: auth.api.accessToken,
                    fallbackIcon: typeIcon(account['type_code'] as String?),
                    backgroundColor: typeColor(context, account['type_code'] as String?)
                        .withValues(alpha: 0.15),
                    foregroundColor: typeColor(context, account['type_code'] as String?),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${account['display_name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _ActiveBadge(active: account['is_active'] != false),
                      if (account['verified'] == true) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.verified,
                          size: 14,
                          color: context.sekitar.success,
                        ),
                      ],
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@${account['handle'] ?? ''} • ${businessTypeName(context, account['type_code'] as String?, '${account['type_label'] ?? ''}')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                      if (account['type_code'] != 'personal' &&
                          account['is_active'] != false &&
                          account['active_until'] != null)
                        Text(
                          timeRemaining(account['active_until']),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (account['type_code'] != 'personal' &&
                          account['location_mode'] == 'realtime')
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Tooltip(
                            message: UiText.t(context, 'Live GPS'),
                            child: Icon(
                              Icons.gps_fixed,
                              size: 16,
                              color: context.sekitar.successText,
                            ),
                          ),
                        ),
                      if (account['type_code'] != 'personal')
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          iconSize: 19,
                          tooltip: l10n.businessSettings,
                          onSelected: (value) async {
                            switch (value) {
                              case 'activate':
                                await _activateAccount(account);
                              case 'verify':
                                await _openBusinessVerification(account);
                              case 'settings':
                                await _openBusinessSettings(account);
                            }
                          },
                          itemBuilder: (_) => [
                            if (account['is_active'] == false)
                              PopupMenuItem(
                                height: 40,
                                value: 'activate',
                                child: Row(
                                  children: [
                                    const Icon(Icons.play_circle_outline,
                                        size: 18),
                                    const SizedBox(width: 8),
                                    Text(UiText.t(context, 'Aktifkan')),
                                  ],
                                ),
                              ),
                            if (_isDriverAccount(account))
                              PopupMenuItem(
                                height: 40,
                                value: 'verify',
                                child: Row(
                                  children: [
                                    _businessVerifyIcon(context, account),
                                    const SizedBox(width: 8),
                                    Text(
                                      UiText.t(
                                          context, 'Verifikasi bisnis'),
                                    ),
                                  ],
                                ),
                              ),
                            PopupMenuItem(
                              height: 40,
                              value: 'settings',
                              child: Row(
                                children: [
                                  const Icon(Icons.settings_outlined,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Text(l10n.businessSettings),
                                ],
                              ),
                            ),
                          ],
                        ),
                      if (account['account_id'] == auth.activeAccountId)
                        Icon(
                          Icons.check_circle,
                          size: 19,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                    ],
                  ),
                  onTap: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await auth
                                .switchAccount(account['account_id'] as int);
                          } catch (error) {
                            if (context.mounted) {
                              showErrorSnack(context, error);
                            }
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                ),
              const Divider(height: 1),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.add_business_outlined, size: 20),
                title: Text(l10n.addBusiness,
                    style: const TextStyle(fontSize: 13)),
                onTap: () async {
                  final created = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => const CreateAccountScreen(),
                    ),
                  );
                  if (created == true && context.mounted) {
                    await context.read<AuthStore>().refresh();
                  }
                },
              ),
            ],
          ),
        ),
        _SectionTitle(l10n.sectionPrivacy),
        Card(
          child: Column(
            children: [
              AnimatedContainer(
                key: _realtimeKey,
                duration: const Duration(milliseconds: 300),
                color: _realtimeHighlighted
                    ? context.sekitar.warningContainer.withValues(alpha: 0.28)
                    : Colors.transparent,
                child: SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  value: (_consents['location'] ?? false) &&
                      auth.backgroundLocation,
                  onChanged: _setRealtimeLocation,
                  secondary: const Icon(Icons.my_location_outlined, size: 20),
                  title: Text(l10n.backgroundLocation,
                      style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    UiText.t(context,
                        'Perbarui lokasi tiap 5 menit saat aplikasi di belakang.'),
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                value: _consents['notifications'] ?? false,
                onChanged: (value) => _setConsent('notifications', value),
                secondary: const Icon(Icons.notifications_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Notifikasi'),
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  UiText.t(context,
                      'Terima notifikasi chat, order, dan promo.'),
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
              if (auth.pinSet)
                ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  leading: const Icon(Icons.lock_outline, size: 20),
                  title: Text(l10n.changePin,
                      style: const TextStyle(fontSize: 13)),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChangePinScreen(),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.password_outlined, size: 20),
                title: Text(l10n.changePassword,
                    style: const TextStyle(fontSize: 13)),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ChangePasswordScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.devices_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Perangkat & sesi'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SessionDevicesScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.verified_user_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Autentikasi dua faktor (2FA)'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TwoFactorScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.health_and_safety_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Keselamatan & darurat'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SafetyScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.privacy_tip_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Kebijakan privasi'),
                  style: const TextStyle(fontSize: 13),
                ),
                onTap: () => launchUrl(
                  Uri.parse(AppConfig.privacyUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.description_outlined, size: 20),
                title: Text(
                  UiText.t(context, 'Syarat & Ketentuan'),
                  style: const TextStyle(fontSize: 13),
                ),
                onTap: () => launchUrl(
                  Uri.parse(AppConfig.termsUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _SectionTitle(l10n.sectionOther),
        Card(
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.info_outline, size: 20),
                title: Text(
                  UiText.t(context, 'Tentang aplikasi'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: _showAbout,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.support_agent, size: 20),
                title: Text(
                  UiText.t(context, 'Bantuan'),
                  style: const TextStyle(fontSize: 13),
                ),
                onTap: _contactSupport,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.android, size: 20),
                title:
                    Text(l10n.appVersion, style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  '${UpdateService.instance.installedVersion} '
                  '(build ${UpdateService.instance.installedBuild})',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              // Custom row instead of ListTile: the "Pasang" button used to
              // squeeze the title and push "Cek update" downwards on narrow
              // screens.
              InkWell(
                onTap: UpdateService.instance.busy
                    ? null
                    : (UpdateService.instance.ready
                        ? _installUpdate
                        : _checkUpdate),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      if (UpdateService.instance.phase == UpdatePhase.queued ||
                          UpdateService.instance.phase ==
                              UpdatePhase.downloading)
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            value: UpdateService.instance.phase ==
                                    UpdatePhase.downloading
                                ? UpdateService.instance.progress
                                : null,
                          ),
                        )
                      else
                        const Icon(Icons.system_update_alt, size: 20),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              UiText.t(context, 'Cek update'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                            Text(
                              _updateSubtitle(l10n),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: UpdateService.instance.phase ==
                                        UpdatePhase.error
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_updateTrailing(context) case final trailing?)
                        trailing,
                    ],
                  ),
                ),
              ),
              if (UpdateService.instance.phase == UpdatePhase.queued ||
                  UpdateService.instance.phase == UpdatePhase.downloading)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: LinearProgressIndicator(
                    value:
                        UpdateService.instance.phase == UpdatePhase.downloading
                            ? UpdateService.instance.progress
                            : null,
                  ),
                ),
              const Divider(height: 1),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: Icon(
                  Icons.delete_forever_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  UiText.t(context, 'Hapus akun'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: _busy ? null : _deleteAccount,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: Icon(
                  Icons.logout,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  l10n.signOut,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: _logout,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

bool _isDriverAccount(Map<String, dynamic> account) {
  final type = '${account['type_code'] ?? ''}';
  return type.startsWith('driver_') || type == 'courier';
}

Widget _businessVerifyIcon(BuildContext context, Map<String, dynamic> account) {
  if (account['verified'] == true) {
    return Icon(Icons.verified, size: 20, color: context.sekitar.success);
  }
  final status = '${account['business_verify_status'] ?? 'none'}';
  if (status == 'pending') {
    return Icon(Icons.hourglass_top, size: 20, color: context.sekitar.warning);
  }
  if (status == 'rejected') {
    return Icon(Icons.error_outline, size: 20, color: context.sekitar.danger);
  }
  return Icon(Icons.shield_outlined, size: 20, color: context.sekitar.info);
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = active ? context.sekitar.successText : Colors.blueGrey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        active ? l10n.active : l10n.inactive,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
