import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/update_service.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/locale_controller.dart';
import '../../state/theme_controller.dart';
import '../common.dart';
import '../notifications/notifications_screen.dart';
import '../orders/orders_screen.dart';
import '../profile/business_location_screen.dart';
import '../profile/business_verification_screen.dart';
import '../profile/create_account_screen.dart';
import '../../l10n/business_types.dart';
import '../profile/identity_verification_screen.dart';
import '../feed/saved_posts_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../widgets/account_avatar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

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
  bool _expiryRefresh = false;

  @override
  void initState() {
    super.initState();
    _loadConsents();
    UpdateService.instance.addListener(_onUpdateChanged);
    UpdateService.instance.refreshStatus();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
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

  Future<void> _pickLocationUpdate() async {
    final auth = context.read<AuthStore>();
    final l10n = AppLocalizations.of(context);
    final current = auth.backgroundLocation;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(l10n.locationUpdate,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: Text(l10n.locationUpdateForeground),
              trailing: current ? null : const Icon(Icons.check),
              onTap: () => Navigator.of(sheetContext).pop(false),
            ),
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(l10n.locationUpdateAlways),
              subtitle: Text(l10n.backgroundLocationBody),
              trailing: current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || choice == current || !mounted) return;
    final ok = await auth.setBackgroundLocation(choice);
    if (!mounted) return;
    if (!ok) {
      showErrorSnack(
          context, AppLocalizations.of(context).backgroundLocationDenied);
    }
  }

  Future<void> _setConsent(String scope, bool value) async {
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
        return const Icon(Icons.chevron_right, size: 18);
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
      builder: (context) => AlertDialog(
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

  Future<void> _pickLanguage() async {
    final l10n = AppLocalizations.of(context);
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final current = LocaleController.instance.code;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  l10n.language,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: Text(l10n.languageSystem),
                trailing: current == LocaleController.systemCode
                    ? const Icon(Icons.check)
                    : null,
                onTap: () =>
                    Navigator.of(sheetContext).pop(LocaleController.systemCode),
              ),
              const Divider(height: 1),
              for (final entry in LocaleController.languages)
                ListTile(
                  title: Text(entry.$2),
                  trailing:
                      current == entry.$1 ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.of(sheetContext).pop(entry.$1),
                ),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      await LocaleController.instance.select(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final identityVerified = auth.user?['identity_verified'] == true ||
        auth.user?['identity_status'] == 'verified';
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              identityVerified ? Icons.verified : Icons.verified_user_outlined,
              color: identityVerified ? const Color(0xFF16A34A) : null,
            ),
            title: Text(UiText.t(context, 'Verifikasi identitas')),
            subtitle: Text(
              identityVerified
                  ? UiText.t(context, 'Terverifikasi')
                  : UiText.t(context, 'Belum terverifikasi'),
              style: TextStyle(
                fontSize: 11,
                color: identityVerified ? const Color(0xFF16A34A) : null,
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
                      Text(
                        '${auth.user?['email'] ?? ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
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
                    onPressed: () {},
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _SectionTitle(l10n.sectionDisplay),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.theme, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 8),
                AnimatedBuilder(
                  animation: ThemeController.instance,
                  builder: (context, _) => SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text(l10n.themeSystem),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text(l10n.themeLight),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text(l10n.themeDark),
                      ),
                    ],
                    selected: {ThemeController.instance.mode},
                    onSelectionChanged: (values) =>
                        ThemeController.instance.setMode(values.first),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: AnimatedBuilder(
            animation: LocaleController.instance,
            builder: (context, _) {
              final controller = LocaleController.instance;
              final label = controller.followsSystem
                  ? l10n.languageSystem
                  : LocaleController.nativeName(controller.code);
              return ListTile(
                leading: const Icon(Icons.language),
                title: Text(l10n.language),
                subtitle: Text(label),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickLanguage,
              );
            },
          ),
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
                    backgroundColor: typeColor(account['type_code'] as String?)
                        .withValues(alpha: 0.15),
                    foregroundColor: typeColor(account['type_code'] as String?),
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
                        const Icon(
                          Icons.verified,
                          size: 14,
                          color: Color(0xFF16A34A),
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
                            child: const Icon(
                              Icons.gps_fixed,
                              size: 16,
                              color: Color(0xFF047857),
                            ),
                          ),
                        ),
                      if (_isDriverAccount(account))
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: UiText.t(context, 'Verifikasi bisnis'),
                          icon: _businessVerifyIcon(account),
                          onPressed: () async {
                            await Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => BusinessVerificationScreen(
                                  accountId: account['account_id'] as int,
                                ),
                              ),
                            );
                            if (context.mounted) {
                              await context.read<AuthStore>().refresh();
                            }
                          },
                        ),
                      if (account['type_code'] != 'personal')
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: l10n.businessSettings,
                          icon: const Icon(Icons.settings_outlined, size: 19),
                          onPressed: () async {
                            final changed =
                                await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => BusinessLocationScreen(
                                  accountId: account['account_id'] as int,
                                ),
                              ),
                            );
                            if (changed == true && context.mounted) {
                              await context.read<AuthStore>().refresh();
                            }
                          },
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
              SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                value: _consents['location'] ?? false,
                onChanged: (value) => _setConsent('location', value),
                secondary: const Icon(Icons.location_on_outlined, size: 20),
                title: Text(l10n.shareLocation,
                    style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  l10n.shareLocationBody,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              if (_consents['location'] == true)
                ListTile(
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  leading: const Icon(Icons.schedule_outlined, size: 20),
                  title: Text(l10n.locationUpdate,
                      style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    auth.backgroundLocation
                        ? l10n.locationUpdateAlways
                        : l10n.locationUpdateForeground,
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: _pickLocationUpdate,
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
                  l10n.notificationFeedBody,
                  style: const TextStyle(fontSize: 11),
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
                leading: const Icon(Icons.receipt_long_outlined, size: 20),
                title: Text(l10n.orders, style: const TextStyle(fontSize: 13)),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OrdersScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.bookmark_border, size: 20),
                title: Text(
                  UiText.t(context, 'Post disimpan'),
                  style: const TextStyle(fontSize: 13),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SavedPostsScreen(),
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
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                dense: true,
                leading: const Icon(Icons.notifications_none, size: 20),
                title: Text(l10n.notificationFeed,
                    style: const TextStyle(fontSize: 13)),
                trailing: auth.unreadNotifications > 0
                    ? Badge(
                        label: Text('${auth.unreadNotifications}'),
                      )
                    : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsScreen(),
                  ),
                ),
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

Widget _businessVerifyIcon(Map<String, dynamic> account) {
  if (account['verified'] == true) {
    return const Icon(Icons.verified, size: 20, color: Color(0xFF16A34A));
  }
  final status = '${account['business_verify_status'] ?? 'none'}';
  if (status == 'pending') {
    return const Icon(Icons.hourglass_top, size: 20, color: Color(0xFFB45309));
  }
  if (status == 'rejected') {
    return const Icon(Icons.error_outline, size: 20, color: Color(0xFFDC2626));
  }
  return const Icon(Icons.shield_outlined, size: 20, color: Color(0xFF2563EB));
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = active ? const Color(0xFF047857) : Colors.blueGrey;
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
