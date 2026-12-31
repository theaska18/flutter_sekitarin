import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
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
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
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
        return Button(
          onPressed: update.cancelDownload,
          child: Text(UiText.t(context, 'Batal')),
        );
      case UpdatePhase.ready:
        return OutlinedButton(
          onPressed: _installUpdate,
          child: Text(UiText.t(context, 'Pasang')),
        );
      case UpdatePhase.error:
        return Button(
          onPressed: _checkUpdate,
          child: Text(UiText.t(context, 'Coba lagi')),
        );
      case UpdatePhase.checking:
        return const SizedBox(
          width: 18,
          height: 18,
          child: ProgressRing(strokeWidth: 2),
        );
      case UpdatePhase.idle:
        return const Icon(FluentIcons.chevron_right, size: 20);
    }
  }

  Future<void> _checkUpdate() async {
    final result = await UpdateService.instance.checkForUpdate(manual: true);
    if (!mounted) return;
    final update = UpdateService.instance;
    final l10n = AppLocalizations.of(context);
    if (result == 'latest') {
      showAppToast(context, l10n.upToDate);
    } else if (result == 'ready') {
      await _installUpdate();
    } else if (result == 'error' && update.error != null) {
      showErrorSnack(context, update.error!);
    } else if (result == 'queued') {
      showAppToast(context, l10n.updateBackground);
    }
  }

  Future<void> _installUpdate() async {
    final opened = await UpdateService.instance.install();
    if (!opened && mounted) {
      showAppToast(context, AppLocalizations.of(context).unknownApps);
    }
  }

  void _onUpdateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(l10n.logoutTitle),
        content: Text(l10n.logoutBody),
        actions: [
          Button(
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
        showAppToast(context, UiText.t(context, 'Aktifkan'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBusinessVerification(Map<String, dynamic> account) async {
    await Navigator.of(context).push<void>(
      FluentPageRoute(
        builder: (_) => BusinessVerificationScreen(
          accountId: account['account_id'] as int,
        ),
      ),
    );
    if (!mounted) return;
    await context.read<AuthStore>().refresh();
  }

  Future<void> _openBusinessSettings(Map<String, dynamic> account) async {
    final changed = await Navigator.of(context).push<bool>(
      FluentPageRoute(
        builder: (_) => BusinessLocationScreen(
          accountId: account['account_id'] as int,
        ),
      ),
    );
    if (changed == true && mounted) {
      await context.read<AuthStore>().refresh();
    }
  }

  void _showAbout() {
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        final theme = FluentTheme.of(sheetContext);
        final muted = theme.resources.textFillColorSecondary;
        final accent = theme.accentColor.normal;
        final cardColor = Color.alphaBlend(
          theme.cardColor,
          theme.resources.solidBackgroundFillColorBase,
        );
        final borderColor = theme.resources.dividerStrokeColorDefault;
        final version =
            '${l10n.appName} · v${UpdateService.instance.installedVersion} '
            '(build ${UpdateService.instance.installedBuild})';
        return Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/brand/app_icon.png',
                        width: 34,
                        height: 34,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UiText.t(sheetContext, 'Tentang aplikasi'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            version,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10),
                      leading: Icon(
                        FluentIcons.shield,
                        size: 18,
                        color: accent,
                      ),
                      title: Text(
                        UiText.t(sheetContext, 'Kebijakan privasi'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Icon(
                        FluentIcons.open_in_new_window,
                        size: 14,
                        color: muted,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse(AppConfig.privacyUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10),
                      leading: Icon(
                        FluentIcons.document,
                        size: 18,
                        color: accent,
                      ),
                      title: Text(
                        UiText.t(sheetContext, 'Syarat & Ketentuan'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Icon(
                        FluentIcons.open_in_new_window,
                        size: 14,
                        color: muted,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse(AppConfig.termsUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10),
                      leading: Icon(
                        FluentIcons.help,
                        size: 18,
                        color: accent,
                      ),
                      title: Text(
                        UiText.t(sheetContext, 'Bantuan'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'support@byderr.com',
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                      trailing: Icon(
                        FluentIcons.chevron_right,
                        size: 16,
                        color: muted,
                      ),
                      onPressed: _contactSupport,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _contactSupport() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => const SupportScreen()),
    );
  }

  Future<void> _deleteAccount() async {
    final auth = context.read<AuthStore>();
    final password = TextEditingController();
    final email = TextEditingController();
    final confirmed = await showAppDialog<bool>(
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
              Text(UiText.t(dialogContext, 'Password'),
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              PasswordBox(
                controller: password,
                placeholder: UiText.t(dialogContext, 'Password'),
              ),
              const SizedBox(height: 8),
              Text(UiText.t(dialogContext, 'Email'),
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              TextBox(
                controller: email,
                keyboardType: TextInputType.emailAddress,
              ),
            ],
          ),
        ),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Button(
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
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final sidePadding =
        screenWidth > 944 ? (screenWidth - 920) / 2 : 12.0;
    final children = <Widget>[
        Card(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(
              identityVerified
                  ? FluentIcons.verified_brand
                  : FluentIcons.shield,
              color: identityVerified ? palette.success : null,
            ),
            title: Text(UiText.t(context, 'Verifikasi identitas')),
            subtitle: Text(
              identityVerified
                  ? UiText.t(context, 'Terverifikasi')
                  : UiText.t(context, 'Belum terverifikasi'),
              style: TextStyle(
                fontSize: 11,
                color: identityVerified ? palette.success : null,
              ),
            ),
            trailing: const Icon(FluentIcons.chevron_right),
            onPressed: () async {
              await Navigator.of(context).push(
                FluentPageRoute<void>(
                  builder: (_) => const IdentityVerificationScreen(),
                ),
              );
              if (context.mounted) await auth.refresh();
            },
          ),
        ),
        const SizedBox(height: 6),
        Card(
          padding: EdgeInsets.zero,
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
                                color: muted,
                              ),
                            ),
                          ),
                          if (auth.user?['email_verified'] == true) ...[
                            const SizedBox(width: 4),
                            Icon(
                              FluentIcons.verified_brand,
                              size: 13,
                              color: palette.success,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (auth.user?['email_verified'] != true)
                  Button(
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                    ),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        FluentPageRoute<void>(
                          builder: (_) => const VerifyEmailScreen(),
                        ),
                      );
                      if (context.mounted) await auth.refresh();
                    },
                    child: Text(l10n.notVerified,
                        style: const TextStyle(fontSize: 10)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        AnimatedBuilder(
          animation: Listenable.merge(
              [ThemeController.instance, LocaleController.instance]),
          builder: (context, _) {
            final themeLabel = switch (ThemeController.instance.mode.name) {
              'light' => l10n.themeLight,
              'dark' => l10n.themeDark,
              _ => l10n.themeSystem,
            };
            final locale = LocaleController.instance;
            final languageLabel = locale.followsSystem
                ? l10n.languageSystem
                : LocaleController.nativeName(locale.code);
            return Card(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(FluentIcons.personalize),
                title: Text(l10n.sectionDisplay),
                subtitle: Text('$themeLabel · $languageLabel'),
                trailing: const Icon(FluentIcons.chevron_right),
                onPressed: () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => const AppearanceSettingsScreen(),
                  ),
                ),
              ),
            );
          },
        ),
        _SectionTitle(l10n.sectionAccount),
        Card(
          padding: EdgeInsets.zero,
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
                    fallbackType: account['type_code'] as String?,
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
                          FluentIcons.verified_brand,
                          size: 14,
                          color: palette.success,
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
                            color: accent,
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
                              FluentIcons.location,
                              size: 16,
                              color: palette.successText,
                            ),
                          ),
                        ),
                      if (account['type_code'] != 'personal')
                        _AccountMenuButton(
                          tooltip: l10n.businessSettings,
                          items: [
                            if (account['is_active'] == false)
                              _MenuEntry(
                                icon: const Icon(FluentIcons.play,
                                    size: 18),
                                label: UiText.t(context, 'Aktifkan'),
                                onPressed: () => _activateAccount(account),
                              ),
                            if (_isDriverAccount(account))
                              _MenuEntry(
                                icon: _businessVerifyIcon(context, account),
                                label: UiText.t(context, 'Verifikasi bisnis'),
                                onPressed: () =>
                                    _openBusinessVerification(account),
                              ),
                            _MenuEntry(
                              icon: const Icon(FluentIcons.settings, size: 18),
                              label: l10n.businessSettings,
                              onPressed: () => _openBusinessSettings(account),
                            ),
                          ],
                        ),
                      if (account['account_id'] == auth.activeAccountId)
                        Icon(
                          FluentIcons.completed,
                          size: 19,
                          color: accent,
                        ),
                    ],
                  ),
                  onPressed: _busy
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
              const Divider(),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.shop, size: 20),
                title: Text(l10n.addBusiness,
                    style: const TextStyle(fontSize: 13)),
                onPressed: () async {
                  final created = await Navigator.of(context).push<bool>(
                    FluentPageRoute(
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
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              AnimatedContainer(
                key: _realtimeKey,
                duration: const Duration(milliseconds: 300),
                color: _realtimeHighlighted
                    ? palette.warningContainer.withValues(alpha: 0.28)
                    : Colors.transparent,
                child: _SwitchRow(
                  value: (_consents['location'] ?? false) &&
                      auth.backgroundLocation,
                  onChanged: _setRealtimeLocation,
                  icon: const Icon(FluentIcons.location, size: 20),
                  title: l10n.backgroundLocation,
                  subtitle: UiText.t(context,
                      'Perbarui lokasi tiap 5 menit saat aplikasi di belakang.'),
                ),
              ),
              _SwitchRow(
                value: _consents['notifications'] ?? false,
                onChanged: (value) => _setConsent('notifications', value),
                icon: const Icon(FluentIcons.ringer, size: 20),
                title: UiText.t(context, 'Notifikasi'),
                subtitle: UiText.t(context,
                    'Terima notifikasi chat, order, dan promo.'),
              ),
              if (auth.pinSet)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  leading: const Icon(FluentIcons.lock, size: 20),
                  title: Text(l10n.changePin,
                      style: const TextStyle(fontSize: 13)),
                  trailing: const Icon(FluentIcons.chevron_right, size: 20),
                  onPressed: () => Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const ChangePinScreen(),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.password_field, size: 20),
                title: Text(l10n.changePassword,
                    style: const TextStyle(fontSize: 13)),
                trailing: const Icon(FluentIcons.chevron_right, size: 20),
                onPressed: () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => const ChangePasswordScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.devices2, size: 20),
                title: Text(
                  UiText.t(context, 'Perangkat & sesi'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(FluentIcons.chevron_right, size: 20),
                onPressed: () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => const SessionDevicesScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.shield, size: 20),
                title: Text(
                  UiText.t(context, 'Autentikasi dua faktor (2FA)'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(FluentIcons.chevron_right, size: 20),
                onPressed: () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => const TwoFactorScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.health, size: 20),
                title: Text(
                  UiText.t(context, 'Keselamatan & darurat'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(FluentIcons.chevron_right, size: 20),
                onPressed: () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => const SafetyScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.shield, size: 20),
                title: Text(
                  UiText.t(context, 'Kebijakan privasi'),
                  style: const TextStyle(fontSize: 13),
                ),
                onPressed: () => launchUrl(
                  Uri.parse(AppConfig.privacyUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.document, size: 20),
                title: Text(
                  UiText.t(context, 'Syarat & Ketentuan'),
                  style: const TextStyle(fontSize: 13),
                ),
                onPressed: () => launchUrl(
                  Uri.parse(AppConfig.termsUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        ),
        _SectionTitle(l10n.sectionOther),
        Card(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.info, size: 20),
                title: Text(
                  UiText.t(context, 'Tentang aplikasi'),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: const Icon(FluentIcons.chevron_right, size: 20),
                onPressed: _showAbout,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.help, size: 20),
                title: Text(
                  UiText.t(context, 'Bantuan'),
                  style: const TextStyle(fontSize: 13),
                ),
                onPressed: _contactSupport,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: const Icon(FluentIcons.cell_phone, size: 20),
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
              HoverButton(
                onPressed: UpdateService.instance.busy
                    ? null
                    : (UpdateService.instance.ready
                        ? _installUpdate
                        : _checkUpdate),
                builder: (context, states) => Container(
                  color: states.isHovered
                      ? theme.resources.subtleFillColorSecondary
                      : Colors.transparent,
                  padding: const EdgeInsetsDirectional.only(
                    start: 28,
                    end: 16,
                    top: 8,
                    bottom: 8,
                  ),
                  child: Row(
                    children: [
                      if (UpdateService.instance.phase == UpdatePhase.queued ||
                          UpdateService.instance.phase ==
                              UpdatePhase.downloading)
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: ProgressRing(
                            strokeWidth: 2.4,
                            value: UpdateService.instance.phase ==
                                    UpdatePhase.downloading
                                ? (UpdateService.instance.progress ?? 0) * 100
                                : null,
                          ),
                        )
                      else
                        const Icon(FluentIcons.download, size: 20),
                      const SizedBox(width: 14),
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
                                    ? palette.danger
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
                  padding: const EdgeInsets.fromLTRB(28, 0, 16, 10),
                  child: ProgressBar(
                    value: UpdateService.instance.phase ==
                            UpdatePhase.downloading
                        ? (UpdateService.instance.progress ?? 0) * 100
                        : null,
                  ),
                ),
              const Divider(),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: Icon(
                  FluentIcons.delete,
                  size: 20,
                  color: palette.danger,
                ),
                title: Text(
                  UiText.t(context, 'Hapus akun'),
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.danger,
                  ),
                ),
                onPressed: _busy ? null : _deleteAccount,
              ),
              const Divider(),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: Icon(
                  FluentIcons.sign_out,
                  size: 20,
                  color: palette.danger,
                ),
                title: Text(
                  l10n.signOut,
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.danger,
                  ),
                ),
                onPressed: _logout,
              ),
            ],
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = constraints.maxWidth >= 640 &&
            constraints.maxWidth > constraints.maxHeight;
        if (!landscape) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              sidePadding,
              8,
              sidePadding,
              24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: children,
          );
        }
        // Split before the "Privasi & izin" section title (index 7).
        final split = 7;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            12,
            8,
            12,
            20 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children.sublist(0, split),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children.sublist(split),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 5),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: FluentTheme.of(context).resources.textFillColorSecondary,
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.value,
    required this.onChanged,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: icon,
      title: Text(title, style: const TextStyle(fontSize: 13)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 10.5)),
      trailing: ToggleSwitch(
        checked: value,
        onChanged: onChanged,
      ),
      onPressed: () => onChanged(!value),
    );
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Widget icon;
  final String label;
  final VoidCallback onPressed;
}

class _AccountMenuButton extends StatefulWidget {
  const _AccountMenuButton({
    required this.tooltip,
    required this.items,
  });

  final String tooltip;
  final List<_MenuEntry> items;

  @override
  State<_AccountMenuButton> createState() => _AccountMenuButtonState();
}

class _AccountMenuButtonState extends State<_AccountMenuButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: FlyoutTarget(
        controller: _controller,
        child: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.more_vertical, size: 19),
          onPressed: () => _controller.showFlyout<void>(
            placementMode: FlyoutPlacementMode.bottomRight,
            builder: (context) => appMenuFlyout(
              items: [
                for (final entry in widget.items)
                  MenuFlyoutItem(
                    leading: entry.icon,
                    text: Text(entry.label),
                    onPressed: () {
                      _controller.forceClose();
                      entry.onPressed();
                    },
                  ),
              ],
            ),
          ),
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
  final palette = context.sekitar;
  if (account['verified'] == true) {
    return Icon(FluentIcons.verified_brand, size: 20, color: palette.success);
  }
  final status = '${account['business_verify_status'] ?? 'none'}';
  if (status == 'pending') {
    return Icon(FluentIcons.clock, size: 20, color: palette.warning);
  }
  if (status == 'rejected') {
    return Icon(FluentIcons.error_badge, size: 20, color: palette.danger);
  }
  return Icon(FluentIcons.shield, size: 20, color: palette.info);
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = context.sekitar;
    final color = active ? palette.successText : palette.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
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
