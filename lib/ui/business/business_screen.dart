import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../chat/chat_room_screen.dart';
import '../profile/business_location_screen.dart';
import '../profile/business_verification_screen.dart';
import '../profile/create_account_screen.dart';
import '../common.dart';
import '../orders/driver_earnings_screen.dart';
import '../../services/direction_service.dart';
import '../map/directions_screen.dart';
import '../orders/order_detail_screen.dart';
import 'order_track_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/type_glyph.dart';
import '../widgets/app_search_field.dart';
import '../widgets/cancel_reason_dialog.dart';
import '../widgets/countdown_text.dart';
import '../widgets/floating_filter_bar.dart';
import '../widgets/price_offer_dialog.dart';
import '../widgets/pulse_price.dart';
import 'broadcast_tab.dart';
import 'business_manage_screen.dart';
import '../../l10n/business_types.dart';
import '../settings/settings_screen.dart';
import '../widgets/app_dialog.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Shared max content width for the business dashboard header and lists so
/// tablets keep a readable column instead of stretching rows edge to edge.
const double _businessMaxWidth = 900;

/// Business dashboard: incoming orders (chat + marketplace) and ratings.
class BusinessScreen extends StatefulWidget {
  const BusinessScreen({super.key, this.active = true});

  final bool active;

  @override
  State<BusinessScreen> createState() => _BusinessScreenState();
}

class _BusinessScreenState extends State<BusinessScreen> {
  int _tab = 0;
  int? _lastUserId;
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic> _summary = {
    'active': 0,
    'today': 0,
    'revenue': 0,
    'rating': 0.0,
    'ratingCount': 0,
    'total': 0,
    'done': 0,
    'cancel': 0,
  };

  @override
  void initState() {
    super.initState();
    if (widget.active) _loadSummary();
    chatOrdersRefreshTick.addListener(_loadSummary);
    broadcastOffersCount.addListener(_onOffersChanged);
  }

  void _onOffersChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    chatOrdersRefreshTick.removeListener(_loadSummary);
    broadcastOffersCount.removeListener(_onOffersChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BusinessScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      // Entering the tab: pick up orders that arrived while it was hidden.
      chatOrdersRefreshTick.value++;
      _loadSummary();
    }
  }

  Future<void> _loadSummary() async {
    if (!mounted) return;
    final auth = context.read<AuthStore>();
    try {
      final data = await auth.api.get(
        'me/chat-orders',
        query: {'role': 'driver', 'limit': '50'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const Iterable<Map>.empty();
      // Marketplace orders (warung/jasa) are a separate table from chat
      // orders; include them so payments and totals appear in the report.
      List<Map<String, dynamic>> marketRows = [];
      try {
        final market = await auth.api.get(
          'orders',
          query: {'role': 'provider', 'all_accounts': '1', 'limit': '50'},
        );
        final raw = market is Map && market['data'] is List
            ? (market['data'] as List).whereType<Map>()
            : const Iterable<Map>.empty();
        marketRows = raw.map((item) {
          final order = Map<String, dynamic>.from(item);
          final status = switch ('${order['status']}') {
            'completed' => 'selesai',
            'cancelled' => 'dibatalkan',
            'pending' => 'terkirim',
            _ => 'disetujui',
          };
          final provider = order['provider'] is Map
              ? Map<String, dynamic>.from(order['provider'] as Map)
              : <String, dynamic>{};
          final customer = order['customer'] is Map
              ? Map<String, dynamic>.from(order['customer'] as Map)
              : <String, dynamic>{};
          return <String, dynamic>{
            ...order,
            'status': status,
            'driver_name': '${provider['display_name'] ?? ''}',
            'customer_name': '${customer['display_name'] ?? ''}',
            'driver_price': order['total'],
            'currency_code': order['currency'] ?? 'IDR',
            'source': 'marketplace',
          };
        }).toList();
      } catch (_) {}
      List<Map<String, dynamic>> broadcastRows = [];
      try {
        final jobs = await auth.api.get('broadcast/mine');
        final raw = jobs is Map && jobs['data'] is List
            ? (jobs['data'] as List).whereType<Map>()
            : const Iterable<Map>.empty();
        broadcastRows = raw
            .map((item) => Map<String, dynamic>.from(item))
            .where((job) => '${job['status']}' != 'ditahan')
            .map((job) {
          final status = switch ('${job['status']}') {
            'selesai' => 'selesai',
            'batal' || 'kedaluwarsa' => 'dibatalkan',
            'mencari' || 'ditahan' => 'terkirim',
            _ => 'disetujui',
          };
          final requester = job['requester'] is Map
              ? Map<String, dynamic>.from(job['requester'] as Map)
              : <String, dynamic>{};
          return <String, dynamic>{
            ...job,
            'status': status,
            'driver_name': '${requester['display_name'] ?? ''}',
            'customer_name': '${requester['display_name'] ?? ''}',
            'driver_price': job['price'],
            'currency_code': job['currency'] ?? 'IDR',
            'source': 'broadcast',
          };
        }).toList();
      } catch (_) {}
      final allRows = [...rows, ...marketRows, ...broadcastRows];
      final today = DateTime.now();
      var active = 0;
      var todayCount = 0;
      num revenue = 0;
      var done = 0;
      var cancel = 0;
      for (final row in allRows) {
        final status = '${row['status']}';
        if (!['selesai', 'dibatalkan'].contains(status)) active++;
        if (status == 'selesai') done++;
        if (status == 'dibatalkan') cancel++;
        final at = DateTime.tryParse('${row['created_at']}')?.toLocal();
        final isToday = at != null &&
            at.year == today.year &&
            at.month == today.month &&
            at.day == today.day;
        if (isToday) todayCount++;
        if (status == 'selesai' && isToday) {
          revenue += (currentOrderPrice(row) ?? 0) -
              ((row['platform_fee'] as num?)?.toInt() ?? 0);
        }
      }

      var ratingTotal = 0;
      var ratingSum = 0.0;
      for (final account in auth.accounts) {
        final id = account['account_id'];
        if (id is! int || '${account['type_code']}' == 'personal') continue;
        try {
          final reviews = await auth.api.get('accounts/$id/reviews');
          if (reviews is Map && reviews['summary'] is Map) {
            final summary = Map<String, dynamic>.from(
              reviews['summary'] as Map,
            );
            final count = summary['count'] as int? ?? 0;
            final average = (summary['average'] as num? ?? 0).toDouble();
            ratingTotal += count;
            ratingSum += average * count;
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _summary = {
          'active': active,
          'today': todayCount,
          'revenue': revenue,
          'rating': ratingTotal == 0 ? 0.0 : ratingSum / ratingTotal,
          'ratingCount': ratingTotal,
          'total': allRows.length,
          'done': done,
          'cancel': cancel,
        };
        _orders = allRows
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      });
    } catch (_) {}
  }

  Future<void> _activateBusiness(int accountId) async {
    final auth = context.read<AuthStore>();
    try {
      await auth.api.patch('accounts/$accountId', {'is_active': true});
      await auth.refresh();
      if (mounted) {
        showAppToast(context, AppLocalizations.of(context).businessActivated);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openRealtimeSettings() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => AppScaffold(
          appBar: AppBar(
            leading: businessBackButton(context),
            title: Text(
              AppLocalizations.of(context).settingsTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: const SettingsScreen(highlightRealtimeLocation: true),
        ),
      ),
    );
  }

  Widget _businessAlertPanel({
    required String title,
    required String body,
    required String action,
    required VoidCallback onPressed,
  }) {
    final tone = warningTone(context);
    final landscape = MediaQuery.sizeOf(context).height < 500;
    final actionButton = SizedBox(
      height: 44,
      child: Button(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(tone.icon),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
        ),
        child: Text(action),
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: landscape
          ? const EdgeInsets.fromLTRB(10, 6, 8, 6)
          : const EdgeInsets.fromLTRB(10, 8, 8, 6),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: tone.border),
      ),
      child: landscape
          ? Row(
              children: [
                Icon(FluentIcons.warning, size: 18, color: tone.icon),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: tone.title,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.25,
                      color: tone.body,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                actionButton,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(FluentIcons.warning, size: 20, color: tone.icon),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: tone.title,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: tone.body,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                actionButton,
              ],
            ),
    );
  }

  Widget _businessAlerts(AuthStore auth) {
    final l10n = AppLocalizations.of(context);
    final realtimeOn = auth.backgroundLocation && auth.locationConsent;
    final panels = <Widget>[];
    for (final account in auth.accounts) {
      if ('${account['type_code']}' == 'personal') continue;
      final name = '${account['display_name'] ?? ''}';
      final active = account['is_active'] != false;
      final until = DateTime.tryParse('${account['active_until'] ?? ''}')
          ?.toLocal();
      final expired = until != null && !until.isAfter(DateTime.now());
      final accountId = account['account_id'];
      if (accountId is! int) continue;
      if (!active || expired) {
        panels.add(_businessAlertPanel(
          title: l10n.businessInactiveTitle(name),
          body: l10n.businessInactiveBody,
          action: l10n.activateBusiness,
          onPressed: () => _activateBusiness(accountId),
        ));
      } else if ('${account['location_mode']}' != 'fixed' && !realtimeOn) {
        panels.add(_businessAlertPanel(
          title: l10n.businessNeedsRealtime,
          body: l10n.backgroundLocationBody,
          action: l10n.openSettings,
          onPressed: _openRealtimeSettings,
        ));
      }
    }
    if (panels.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(children: panels),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final userId = auth.user?['user_id'] as int?;
    if (_lastUserId != null && _lastUserId != userId) {
      // Another user signed in on this device: drop the previous user's orders.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        chatOrdersRefreshTick.value++;
        _loadSummary();
      });
    }
    _lastUserId = userId;
    final active = auth.activeAccount;
    final activeType = '${active?['type_code'] ?? ''}';
    int? accountId = activeType.isNotEmpty && activeType != 'personal'
        ? (active?['account_id'] as int?)
        : null;
    if (accountId == null) {
      for (final candidate in auth.accounts) {
        if ('${candidate['type_code']}' != 'personal' &&
            candidate['account_id'] is int) {
          accountId = candidate['account_id'] as int;
          break;
        }
      }
    }
    final businessAccountIds = auth.accounts
        .where((a) => '${a['type_code']}' != 'personal')
        .map((a) => a['account_id'])
        .whereType<int>()
        .toList();
    const driverTypes = {'driver_mobil', 'driver_motor', 'kurir_makanan'};
    // Offers must use the *active* driver account, otherwise a user who owns
    // both a car and a motorbike account would only ever see one type.
    final activeIsDriver =
        active != null && driverTypes.contains(activeType);
    final driverAccount = activeIsDriver
        ? active
        : auth.accounts.firstWhere(
            (a) =>
                driverTypes.contains('${a['type_code']}') &&
                a['account_id'] is int,
            orElse: () => const <String, dynamic>{},
          );
    final driverAccountId = driverAccount['account_id'] as int?;
    final hasBroadcast = driverAccountId != null;
    final accountsTab = hasBroadcast ? 2 : 1;
    final reportTab = hasBroadcast ? 3 : 2;
    final ratingTab = hasBroadcast ? 4 : 3;
    final scheme = _Scheme(context);
    return Stack(
      children: [
        Positioned.fill(
          child: IndexedStack(
            index: _tab,
            children: [
              _BusinessChatOrders(active: widget.active, header: _businessAlerts(auth)),
              if (hasBroadcast) const BroadcastTab(),
              const _BusinessAccounts(),
              _BusinessReport(
                summary: _summary,
                orders: _orders,
                onRefresh: _loadSummary,
              ),
              if (businessAccountIds.isNotEmpty)
                _BusinessReviews(accountIds: businessAccountIds)
              else
                const SizedBox.shrink(),
            ],
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 56,
          child: IgnorePointer(
            child: Container(color: scheme.surface.withValues(alpha: 0.30)),
          ),
        ),
        Positioned(
          top: 6,
          left: 12,
          right: 12,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _businessMaxWidth),
              child: ValueListenableBuilder<bool>(
            valueListenable: businessListScrolled,
            builder: (context, scrolled, _) => Container(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
                boxShadow: scrolled
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.all(2),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tabs = <Widget>[
                    _BusinessTab(
                      icon: FluentIcons.receipt_check,
                      label: UiText.t(context, 'Pesanan'),
                      badge: (_summary['active'] as int?) ?? 0,
                      selected: _tab == 0,
                      onTap: () {
                        businessListScrolled.value = false;
                        setState(() => _tab = 0);
                        chatOrdersRefreshTick.value++;
                      },
                    ),
                    if (hasBroadcast)
                      _BusinessTab(
                        icon: FluentIcons.campaign_template,
                        label: AppLocalizations.of(context).broadcastTab,
                        badge: broadcastOffersCount.value,
                        selected: _tab == 1,
                        onTap: () {
                          businessListScrolled.value = false;
                          setState(() => _tab = 1);
                          broadcastRefreshTick.value++;
                        },
                      ),
                    _BusinessTab(
                      icon: FluentIcons.shop,
                      label: AppLocalizations.of(context).sectionAccount,
                      selected: _tab == accountsTab,
                      onTap: () {
                        businessListScrolled.value = false;
                        setState(() => _tab = accountsTab);
                      },
                    ),
                    _BusinessTab(
                      icon: FluentIcons.bar_chart4,
                      label: UiText.t(context, 'Laporan'),
                      selected: _tab == reportTab,
                      onTap: () {
                        businessListScrolled.value = false;
                        setState(() => _tab = reportTab);
                      },
                    ),
                    _BusinessTab(
                      icon: FluentIcons.favorite_star,
                      label: UiText.t(context, 'Rating'),
                      selected: _tab == ratingTab,
                      onTap: () {
                        businessListScrolled.value = false;
                        setState(() => _tab = ratingTab);
                        chatOrdersRefreshTick.value++;
                      },
                    ),
                  ];
                  return Row(
                    children: [
                      for (final tab in tabs) Expanded(child: tab),
                    ],
                  );
                },
              ),
            ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BusinessAccounts extends StatefulWidget {
  const _BusinessAccounts();

  @override
  State<_BusinessAccounts> createState() => _BusinessAccountsState();
}

class _BusinessAccountsState extends State<_BusinessAccounts> {
  final Set<int> _busy = {};
  String _filter = 'all';

  Future<void> _setActive(int accountId, bool active) async {
    if (_busy.contains(accountId)) return;
    setState(() => _busy.add(accountId));
    final auth = context.read<AuthStore>();
    final l10n = AppLocalizations.of(context);
    try {
      await auth.api.patch('accounts/$accountId', {'is_active': active});
      await auth.refresh();
      if (mounted) {
        showAppToast(
          context,
          active ? l10n.businessActivated : l10n.businessDeactivated,
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(accountId));
    }
  }

  Future<void> _confirmToggle(
    Map<String, dynamic> account,
    bool active,
  ) async {
    final accountId = account['account_id'];
    if (accountId is! int || _busy.contains(accountId)) return;
    final l10n = AppLocalizations.of(context);
    final name = '${account['display_name'] ?? ''}';
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(
          active ? l10n.businessToggleOnTitle : l10n.businessToggleOffTitle,
        ),
        content: Text(
          active
              ? l10n.businessToggleOnBody(name)
              : l10n.businessToggleOffBody(name),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(active ? l10n.activateBusiness : l10n.deactivate),
          ),
        ],
      ),
    );
    if (confirmed == true) await _setActive(accountId, active);
  }

  Widget _accountRow(
    BuildContext context,
    Map<String, dynamic> account,
    String? token, {
    bool card = false,
  }) {
    final l10n = AppLocalizations.of(context);
    final scheme = _Scheme(context);
    final active = account['is_active'] != false;
    final accountId = account['account_id'];
    final busy = accountId is int && _busy.contains(accountId);
    final activeUntil = account['active_until'];
    final verified = account['verified'] == true;
    final fixed = '${account['location_mode']}' == 'fixed';
    final theme = FluentTheme.of(context);
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final statusColor = active
        ? context.sekitar.success
        : context.sekitar.danger;
    final typeLabel = businessTypeName(
      context,
      account['type_code'] as String?,
      '${account['type_label'] ?? ''}',
    );
    final address = '${account['address'] ?? ''}'.trim();
    final modeLabel =
        fixed ? UiText.t(context, 'Tetap') : UiText.t(context, 'Realtime');
    final metaStyle = TextStyle(
      fontSize: 10.5,
      color: scheme.onSurfaceVariant,
    );
    final content = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
          card ? 10 : 14, card ? 8 : 7, card ? 4 : 2, card ? 8 : 7),
      child: Row(
        children: [
          AccountTypeAvatar(
            account: account,
            radius: 18,
            token: token,
            showBadge: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${account['display_name'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 3),
                      Icon(FluentIcons.verified_brand,
                          size: 13, color: context.sekitar.success),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 7,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            active ? l10n.active : l10n.inactive,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                          if (active && activeUntil != null) ...[
                            Text(
                              ' · ',
                              style: TextStyle(
                                  fontSize: 9.5, color: statusColor),
                            ),
                            Icon(FluentIcons.clock, size: 10, color: statusColor),
                            const SizedBox(width: 2),
                            LiveTimeRemaining(
                              expiresAt: activeUntil,
                              compact: true,
                              prefix: false,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                              onExpired: () =>
                                  context.read<AuthStore>().refresh(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text('@${account['handle'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: metaStyle),
                    if (address.isEmpty)
                      Text(typeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: metaStyle),
                    Tooltip(
                      message: address.isEmpty
                          ? typeLabel
                          : '$typeLabel · '
                              '${fixed ? l10n.fixedLocation : l10n.realtimeLocation}'
                              ' · $address',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            fixed
                                ? FluentIcons.location
                                : FluentIcons.location_fill,
                            size: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          ConstrainedBox(
                            constraints:
                                BoxConstraints(maxWidth: address.isEmpty ? 90 : 140),
                            child: Text(
                              address.isEmpty ? modeLabel : address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: metaStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: ProgressRing(strokeWidth: 2),
              ),
            )
          else
            Transform.scale(
              scale: 0.75,
              child: ToggleSwitch(
                checked: active,
                onChanged: accountId is int
                    ? (value) => _confirmToggle(account, value)
                    : null,
              ),
            ),
          Tooltip(
            message: l10n.businessSettings,
            child: SizedBox(
              width: 34,
              height: 34,
              child: IconButton(
              iconButtonMode: IconButtonMode.small,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              icon: const Icon(FluentIcons.more_vertical, size: 18),
              onPressed: () async {
                final value = await _showActionMenu<String>(
                  context,
                  [
                  (
                    value: 'manage',
                    child: Row(
                      children: [
                        const Icon(FluentIcons.package, size: 18),
                        const SizedBox(width: 10),
                        Text(l10n.manageCatalog),
                      ],
                    ),
                  ),
                  (
                    value: 'settings',
                    child: Row(
                      children: [
                        const Icon(FluentIcons.location, size: 18),
                        const SizedBox(width: 10),
                        Text(l10n.businessSettings),
                      ],
                    ),
                  ),
                  (
                    value: 'verify',
                    child: Row(
                      children: [
                        const Icon(FluentIcons.shield, size: 18),
                        const SizedBox(width: 10),
                        Text(UiText.t(context, 'Verifikasi bisnis')),
                      ],
                    ),
                  ),
                ],
                  title: '${account['display_name'] ?? ''}',
                  subtitle: '@${account['handle'] ?? ''} · $typeLabel',
                  typeCode: '${account['type_code'] ?? ''}',
                );
                if (value == null || accountId is! int) return;
                switch (value) {
                  case 'manage':
                    _openManage(accountId);
                    break;
                  case 'settings':
                    _openSettings(accountId);
                    break;
                  case 'verify':
                    _openVerification(accountId);
                    break;
                }
              },
            ),
            ),
          ),
          Icon(
            FluentIcons.chevron_right,
            size: 14,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(8),
        border:
            Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: accountId is int ? () => _openManage(accountId) : null,
        child: content,
      ),
    );
  }

  Future<void> _openSettings(int accountId) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessLocationScreen(accountId: accountId),
      ),
    );
    if (mounted) await context.read<AuthStore>().refresh();
  }

  Future<void> _openVerification(int accountId) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessVerificationScreen(accountId: accountId),
      ),
    );
    if (mounted) await context.read<AuthStore>().refresh();
  }

  Future<void> _addBusiness() async {
    final created = await Navigator.of(context).push<bool>(
      FluentPageRoute(builder: (_) => const CreateAccountScreen()),
    );
    if (created == true && mounted) await context.read<AuthStore>().refresh();
  }

  Future<void> _openManage(int accountId) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessManageScreen(accountId: accountId),
      ),
    );
    if (mounted) await context.read<AuthStore>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final token = auth.api.accessToken;
    final businesses = auth.accounts
        .where((account) => '${account['type_code']}' != 'personal')
        .toList();
    final visible = businesses.where((account) {
      final active = account['is_active'] != false;
      if (_filter == 'active') return active;
      if (_filter == 'inactive') return !active;
      return true;
    }).toList();
    final activeCount =
        businesses.where((account) => account['is_active'] != false).length;
    Widget filterChip(String value, String label) {
      return ToggleButton(
        checked: _filter == value,
        onChanged: (_) => setState(() => _filter = value),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      );
    }

    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 2),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${l10n.sectionAccount} (${businesses.length}) · '
            '$activeCount ${l10n.active}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          SizedBox(
            height: 34,
            child: OutlinedButton(
              onPressed: _addBusiness,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 9),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.shop, size: 16),
                  const SizedBox(width: 5),
                  Text(
                    l10n.addBusiness,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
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
    final filters = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          filterChip('all', UiText.t(context, 'Semua')),
          filterChip('active', l10n.active),
          filterChip('inactive', l10n.inactive),
        ],
      ),
    );
    final empty = Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  businesses.isEmpty
                      ? FluentIcons.shop
                      : FluentIcons.filter,
                  size: 22,
                  color: accent,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                businesses.isEmpty
                    ? UiText.t(context, 'Belum ada akun bisnis')
                    : UiText.t(context, 'Tidak ada usaha yang cocok.'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: OutlinedButton(
                  onPressed: businesses.isEmpty
                      ? _addBusiness
                      : () => setState(() => _filter = 'all'),
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        businesses.isEmpty
                            ? FluentIcons.add
                            : FluentIcons.clear,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        businesses.isEmpty
                            ? l10n.addBusiness
                            : UiText.t(context, 'Hapus filter'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return ListView(
          // The Akun tab has no floating filter row, so the list starts just
          // below the tab bar instead of using the 102 dp order-list inset.
          padding: EdgeInsets.only(
            top: 52,
            bottom: 150 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    filters,
                    if (visible.isEmpty)
                      empty
                    else if (wide)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                        child: LayoutBuilder(
                          builder: (context, gridConstraints) {
                            const gap = 12.0;
                            final width =
                                (gridConstraints.maxWidth - gap) / 2;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final account in visible)
                                  SizedBox(
                                    width: width,
                                    child: _accountRow(
                                      context,
                                      account,
                                      token,
                                      card: true,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                        child: Column(
                          children: [
                            for (final account in visible)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _accountRow(
                                  context,
                                  account,
                                  token,
                                  card: true,
                                ),
                              ),
                          ],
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

class _BusinessTab extends StatelessWidget {
  const _BusinessTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    final iconWidget = Icon(icon, size: 15, color: fg);
    return Semantics(
      button: true,
      selected: selected,
      label: badge > 0 ? '$label, $badge' : label,
      onTap: onTap,
      excludeSemantics: true,
      child: Container(
        color: Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary.withValues(alpha: 0.14)
                        : Colors.transparent,
                    border: selected
                        ? Border.all(
                            color: scheme.primary.withValues(alpha: 0.35),
                            width: 0.5,
                          )
                        : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      iconWidget,
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.1,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (badge > 0)
                  PositionedDirectional(
                    top: 2,
                    end: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3.5,
                        vertical: 0.5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.error,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: scheme.onError,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact payout balance shown at the top of the report tab.
class _PayoutBalanceCard extends StatefulWidget {
  const _PayoutBalanceCard({super.key, this.accountId});

  final int? accountId;

  @override
  State<_PayoutBalanceCard> createState() => _PayoutBalanceCardState();
}

class _PayoutBalanceCardState extends State<_PayoutBalanceCard> {
  bool _loading = true;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, dynamic>> _entries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data =
          await context.read<AuthStore>().api.get('me/earnings');
      if (!mounted) return;
      setState(() {
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : {};
        _accounts = (data['accounts'] as List? ?? const [])
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _entries = (data['orders'] as List? ?? const [])
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _money(num value) => formatMoney('IDR', value);

  Future<void> _openEarnings() async {
    await Navigator.of(context).push<void>(
      FluentPageRoute(builder: (_) => const DriverEarningsScreen()),
    );
    if (mounted) _load();
  }

  String _entryKindLabel(String kind) {
    switch (kind) {
      case 'cash_commission':
        return UiText.t(context, 'Komisi cash');
      case 'earning':
      case 'market_earning':
        return UiText.t(context, 'Pendapatan order');
      default:
        return UiText.t(context, 'Saldo');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final filtered = widget.accountId == null
        ? null
        : _accounts.firstWhere(
            (row) => row['account_id'] == widget.accountId,
            orElse: () => const <String, dynamic>{},
          );
    final available = filtered != null
        ? (filtered['available'] as num?)?.toInt() ?? 0
        : (_summary['available'] as num?)?.toInt() ?? 0;
    final processing = (_summary['processing'] as num?)?.toInt() ?? 0;
    final paid = (_summary['paid'] as num?)?.toInt() ?? 0;
    final entries = _entries.take(5).toList();
    return Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(UiText.t(context, 'Saldo siap cair'),
                          style: TextStyle(
                              fontSize: 11, color: scheme.onSurfaceVariant)),
                      Text(
                        _loading ? '…' : _money(available),
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      if (filtered == null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${UiText.t(context, 'Sedang diproses')}: ${_money(processing)}'
                          ' · ${UiText.t(context, 'Sudah dicairkan')}: ${_money(paid)}',
                          maxLines: 2,
                          style: TextStyle(
                              fontSize: 10, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _openEarnings,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 12),
                    ),
                    textStyle: WidgetStatePropertyAll(
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.chevron_right, size: 16),
                      const SizedBox(width: 6),
                      Text(UiText.t(context, 'Tarik saldo')),
                    ],
                  ),
                ),
              ],
            ),
            if (!_loading && entries.isNotEmpty) ...[
              const SizedBox(height: 5),
              const Divider(),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Riwayat saldo'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Button(
                    onPressed: _openEarnings,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                    child: Text(
                      UiText.t(context, 'Lihat semua'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(right: 4, bottom: 3),
                  child: Row(
                    children: [
                      Icon(
                        (entry['net'] as num? ?? 0) < 0
                            ? FluentIcons.remove
                            : FluentIcons.add,
                        size: 15,
                        color: (entry['net'] as num? ?? 0) < 0
                            ? scheme.error
                            : context.sekitar.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${entry['label'] ?? _entryKindLabel('${entry['kind'] ?? ''}')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${_entryKindLabel('${entry['kind'] ?? ''}')}'
                              '${'${entry['finished_at'] ?? ''}'.isEmpty ? '' : ' · ${chatMessageTime(entry['finished_at'])}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${(entry['net'] as num? ?? 0) > 0 ? '+' : ''}'
                        '${_money((entry['net'] as num?) ?? 0)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: (entry['net'] as num? ?? 0) < 0
                              ? scheme.error
                              : context.sekitar.success,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_entries.length > entries.length)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Button(
                    onPressed: _openEarnings,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                    child: Text(
                      UiText.t(context, 'Lihat semua'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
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

/// Business report tab: order/revenue summary, breakdown and PDF export.
class _BusinessReport extends StatefulWidget {
  const _BusinessReport({
    required this.summary,
    required this.orders,
    required this.onRefresh,
  });

  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> orders;
  final Future<void> Function() onRefresh;

  @override
  State<_BusinessReport> createState() => _BusinessReportState();
}

class _BusinessReportState extends State<_BusinessReport> {
  String _period = '7d';
  int? _accountFilter;
  Map<String, dynamic> _accountRating = {};
  int _target = 0;
  int _expense = 0;

  String get _prefScope {
    final user = context.read<AuthStore>().user;
    final userId = user?['user_id'] ?? user?['id'] ?? 0;
    return '${userId}_${_accountFilter ?? 'all'}';
  }

  String get _monthKey {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPrefs());
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _target = prefs.getInt('sek_report_target_$_prefScope') ?? 0;
      _expense =
          prefs.getInt('sek_report_expense_${_prefScope}_$_monthKey') ?? 0;
    });
  }

  Future<int?> _askAmount(String title, int current) async {
    final controller = TextEditingController(
      text: current > 0 ? '$current' : '',
    );
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(title),
        content: TextBox(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          prefix: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              _currencyOf(null) == 'IDR'
                  ? 'Rp '
                  : '${_currencyOf(null)} ',
            ),
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    controller.dispose();
    if (result == null) return null;
    final digits = result.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  Future<void> _editTarget() async {
    final value = await _askAmount(
        UiText.t(context, 'Target bulan ini'), _target);
    if (value == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sek_report_target_$_prefScope', value);
    if (mounted) setState(() => _target = value);
  }

  Future<void> _editExpense() async {
    final value = await _askAmount(
        UiText.t(context, 'Biaya bulan ini'), _expense);
    if (value == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sek_report_expense_${_prefScope}_$_monthKey', value);
    if (mounted) setState(() => _expense = value);
  }

  Map<String, dynamic> get summary => widget.summary;

  int? _accountOf(Map<String, dynamic> order) {
    final direct = order['driver_account_id'] ?? order['provider_account_id'];
    if (direct is int) return direct;
    final provider = order['provider'];
    if (provider is Map && provider['account_id'] is int) {
      return provider['account_id'] as int;
    }
    final account = order['account_id'];
    if (account is int) return account;
    return null;
  }

  List<Map<String, dynamic>> get orders {
    final all = widget.orders;
    if (_accountFilter == null) return all;
    return all
        .where((order) => _accountOf(order) == _accountFilter)
        .toList();
  }

  List<DateTime> get _periodDays {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case 'today':
        return [today];
      case '30d':
        return [for (var i = 0; i < 30; i++) today.subtract(Duration(days: i))];
      case 'month':
        return [
          for (var day = today;
              day.month == today.month;
              day = day.subtract(const Duration(days: 1)))
            day,
        ];
      default:
        return [for (var i = 0; i < 7; i++) today.subtract(Duration(days: i))];
    }
  }

  String get _periodLabel => switch (_period) {
        'today' => UiText.t(context, 'Hari ini'),
        '30d' => UiText.t(context, '30 hari terakhir'),
        'month' => UiText.t(context, 'Bulan ini'),
        _ => UiText.t(context, '7 hari terakhir'),
      };

  Future<void> _selectAccount(int? id) async {
    setState(() {
      _accountFilter = id;
      _accountRating = {};
    });
    _loadPrefs();
    if (id == null) return;
    try {
      final data =
          await context.read<AuthStore>().api.get('accounts/$id/reviews');
      if (!mounted) return;
      setState(() {
        _accountRating = data is Map && data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : {};
      });
    } catch (_) {}
  }
  Future<void> Function() get onRefresh => widget.onRefresh;

  static DateTime? _dayOf(dynamic iso) {
    final parsed = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  Map<DateTime, List<Map<String, dynamic>>> _groupByDay() {
    final grouped = <DateTime, List<Map<String, dynamic>>>{};
    for (final order in orders) {
      final day = _dayOf(order['created_at']);
      if (day == null) continue;
      grouped.putIfAbsent(day, () => []).add(order);
    }
    return grouped;
  }

  num _revenueOf(Iterable<Map<String, dynamic>> rows) {
    num total = 0;
    for (final row in rows) {
      if ('${row['status']}' != 'selesai') continue;
      total += (currentOrderPrice(row) ?? 0);
    }
    return total;
  }

  String _currencyOf(String? code) {
    for (final order in orders) {
      final currency = '${order['currency'] ?? ''}';
      if (currency.isNotEmpty) return currency;
    }
    return code ?? 'IDR';
  }

  Future<void> _downloadPdf(BuildContext context) async {
    String t(String key, [List<String>? args]) => UiText.t(context, key, args);
    final grouped = _groupByDay();
    final now = DateTime.now();
    final currency = _currencyOf(null);
    const teal = PdfColor.fromInt(0xFF0F766E);
    const tealLight = PdfColor.fromInt(0xFFE6F4F1);
    final days = _periodDays.reversed.toList();
    final periodStart = days.first;
    final periodRevenue = days.fold<num>(
      0,
      (sum, day) => sum + _revenueOf(grouped[day] ?? const []),
    );
    final periodOrders =
        days.fold<int>(0, (sum, day) => sum + (grouped[day]?.length ?? 0));
    final periodAverage =
        periodOrders == 0 ? 0 : (periodRevenue / periodOrders).round();
    final customers = <String>{
      for (final day in days)
        for (final order in (grouped[day] ?? const []))
          if ('${order['requester_name'] ?? order['customer_name'] ?? ''}'
                  .trim()
              .isNotEmpty)
            '${order['requester_name'] ?? order['customer_name']}'.trim(),
    }.length;
    final businessNames = <int, String>{};
    for (final account in context.read<AuthStore>().accounts) {
      final id = account['account_id'];
      if (id is int && '${account['type_code']}' != 'personal') {
        businessNames[id] = '${account['display_name'] ?? ''}';
      }
    }
    String customerOf(Map<String, dynamic> order) {
      for (final key in ['requester_name', 'customer_name', 'driver_name']) {
        final value = '${order[key] ?? ''}'.trim();
        if (value.isNotEmpty) return value;
      }
      return '-';
    }

    String businessOf(Map<String, dynamic> order) {
      final id = order['driver_account_id'] ?? order['provider_account_id'];
      if (id is int && businessNames.containsKey(id)) {
        return businessNames[id]!;
      }
      return '${order['driver_name'] ?? ''}';
    }

    String channelName(String code) {
      switch (code) {
        case 'BC':
          return 'BCA VA';
        case 'BN':
          return 'BNI VA';
        case 'BR':
          return 'BRI VA';
        case 'M2':
          return 'Mandiri VA';
        case 'QR':
        case 'NQ':
          return 'QRIS';
        case 'OV':
          return 'OVO';
        case 'DA':
          return 'DANA';
        case 'SP':
          return 'ShopeePay';
        case 'LA':
          return 'LinkAja';
        default:
          return code;
      }
    }

    String paymentOf(Map<String, dynamic> order) {
      final paymentStatus =
          '${order['payment_status'] ?? order['payment_record_status'] ?? ''}';
      final channel = '${order['payment_channel'] ?? ''}'.trim();
      if (paymentStatus == 'paid') {
        return '${t('Lunas')}${channel.isEmpty ? '' : ' · ${channelName(channel)}'}';
      }
      if (paymentStatus == 'failed') return t('Gagal');
      if (channel.isNotEmpty) {
        return '${t('Menunggu')} · ${channelName(channel)}';
      }
      return '${order['status']}' == 'selesai'
          ? t('Tunai')
          : t('Belum dibayar');
    }

    final sorted = [...orders]..sort(
        (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
      );
    bool isInPeriod(Map<String, dynamic> order) {
      final date = DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
      if (date == null) return false;
      return days.any((day) =>
          day.year == date.year &&
          day.month == date.month &&
          day.day == date.day);
    }

    final periodRows = sorted.where(isInPeriod).toList();
    final recentOrders = periodRows.take(100).toList();
    final listedTotal = recentOrders.fold<num>(
      0,
      (sum, order) => sum + (currentOrderPrice(order) ?? 0),
    );
    final periodCompleted = periodRows
        .where((order) => '${order['status']}' == 'selesai')
        .toList();
    num grossPdf = 0;
    num commissionPdf = 0;
    var cashPdf = 0;
    var transferPdf = 0;
    var unpaidPdf = 0;
    for (final order in periodCompleted) {
      grossPdf += currentOrderPrice(order) ?? 0;
      commissionPdf += (order['platform_fee'] as num?)?.toInt() ?? 0;
      final paid =
          '${order['payment_status'] ?? order['payment_record_status'] ?? ''}' ==
              'paid';
      if (!paid) {
        unpaidPdf++;
      } else if ('${order['payment_channel'] ?? ''}'.trim().isNotEmpty) {
        transferPdf++;
      } else {
        cashPdf++;
      }
    }
    final netPdf = grossPdf - commissionPdf;
    final today = DateTime.now();
    final activePdf = orders
        .where((order) =>
            !['selesai', 'dibatalkan'].contains('${order['status']}'))
        .length;
    final todayPdf = orders.where((order) {
      final date =
          DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
      return date != null &&
          date.year == today.year &&
          date.month == today.month &&
          date.day == today.day;
    }).length;
    final todayRevenuePdf = orders
        .where((order) {
          final date =
              DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
          return date != null &&
              date.year == today.year &&
              date.month == today.month &&
              date.day == today.day &&
              '${order['status']}' == 'selesai';
        })
        .fold<num>(
          0,
          (sum, order) =>
              sum +
              (currentOrderPrice(order) ?? 0) -
              ((order['platform_fee'] as num?)?.toInt() ?? 0),
        );
    final ratingPdf = _accountFilter == null
        ? ((summary['rating'] as num?) ?? 0).toDouble()
        : ((_accountRating['average'] as num?) ?? 0).toDouble();
    final ratingCountPdf = _accountFilter == null
        ? (summary['ratingCount'] as int? ?? 0)
        : (_accountRating['count'] as int? ?? 0);
    final topItemsPdf = <String, int>{};
    for (final order in periodCompleted) {
      final items = order['items'];
      if (items is! List) continue;
      for (final item in items.whereType<Map>()) {
        final name = '${item['name'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        topItemsPdf[name] = (topItemsPdf[name] ?? 0) +
            ((item['quantity'] as num?)?.toInt() ?? 1);
      }
    }
    final topPdf = topItemsPdf.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final headerBusiness = _accountFilter == null
        ? businessNames.values.join(' · ')
        : (businessNames[_accountFilter] ?? '');
    final regularFont =
        pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
    final boldFont =
        pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    final symbolFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansSymbols2-Regular.ttf'));
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: regularFont,
        bold: boldFont,
        fontFallback: [symbolFont],
      ),
    );
    final periodLabel = _period == 'today'
        ? '${_periodLabel} · ${chatDateLabel(now.toIso8601String())}'
        : '${_periodLabel} · '
            '${chatDateLabel(periodStart.toIso8601String())} - '
            '${chatDateLabel(now.toIso8601String())}';
    final statusRows = <List<String>>[
      [t('Baru'), '${_countStatus('terkirim') + _countStatus('ditawar')}'],
      [
        t('Aktif'),
        '${_countStatus('disetujui') + _countStatus('batal_diminta')}'
      ],
      [t('Selesai'), '${_countStatus('selesai')}'],
      [t('Batal'), '${_countStatus('dibatalkan')}'],
    ];
    final maxRevenue = days.fold<num>(
      0,
      (max, day) =>
          _revenueOf(grouped[day] ?? const []) > max
              ? _revenueOf(grouped[day] ?? const [])
              : max,
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 30),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            t('Halaman {0}/{1}', ['${context.pageNumber}', '${context.pagesCount}']),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: pw.BoxDecoration(
              color: teal,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'ByDerr',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        t('Laporan Bisnis'),
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        headerBusiness,
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 8.5,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      periodLabel,
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8.5,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      '${t('Dibuat')} ${chatDateLabel(now.toIso8601String())} '
                      '${now.hour.toString().padLeft(2, '0')}:'
                      '${now.minute.toString().padLeft(2, '0')}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            t('Ringkasan'),
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: [t('Keterangan'), t('Nilai')],
            data: [
              [t('Order aktif'), '$activePdf'],
              [t('Order hari ini'), '$todayPdf'],
              [
                t('Pendapatan hari ini'),
                formatMoney(currency, todayRevenuePdf)
              ],
              [
                t('Pendapatan periode'),
                formatMoney(currency, periodRevenue)
              ],
              [t('Kotor'), formatMoney(currency, grossPdf)],
              [t('Komisi'), formatMoney(currency, commissionPdf)],
              [t('Bersih'), formatMoney(currency, netPdf)],
              [
                t('Rata-rata/order'),
                formatMoney(currency, periodAverage)
              ],
              [t('Pelanggan'), '$customers'],
              [
                t('Rating'),
                '${ratingPdf.toStringAsFixed(1)}'
                    ' ($ratingCountPdf ${t('orang')})'
              ],
              [t('Total order'), '${orders.length}'],
              [t('Tunai'), '$cashPdf'],
              [t('Transfer'), '$transferPdf'],
              [t('Belum dibayar'), '$unpaidPdf'],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: tealLight),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
            headerAlignment: pw.Alignment.centerLeft,
            headerAlignments: {1: pw.Alignment.centerRight},
            cellAlignments: {1: pw.Alignment.centerRight},
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(1.4),
            },
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            t('Pendapatan'),
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(8, 8, 8, 4),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  formatMoney(currency, periodRevenue),
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: teal,
                  ),
                ),
                pw.SizedBox(height: 6),
                if (periodRows.isEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 14),
                    child: pw.Center(
                      child: pw.Text(
                        t('Belum ada pendapatan pada periode ini.'),
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ),
                  )
                else
                pw.SizedBox(
                  height: 62,
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      for (final day in days)
                        pw.Expanded(
                          child: pw.Padding(
                            padding:
                                const pw.EdgeInsets.symmetric(horizontal: 2),
                            child: pw.Column(
                              mainAxisAlignment: pw.MainAxisAlignment.end,
                              children: [
                                pw.Container(
                                  height: maxRevenue == 0
                                      ? 1
                                      : (_revenueOf(grouped[day] ?? const []) /
                                              maxRevenue *
                                              46)
                                          .clamp(1, 46),
                                  decoration: pw.BoxDecoration(
                                    color: teal,
                                    borderRadius: const pw.BorderRadius
                                        .vertical(top: pw.Radius.circular(2)),
                                  ),
                                ),
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  '${day.day}',
                                  style: const pw.TextStyle(
                                    fontSize: 6,
                                    color: PdfColors.grey700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            '${t('Rincian status')}: '
            '${statusRows.map((row) => '${row[0]} ${row[1]}').join(' · ')}',
            style: const pw.TextStyle(
              fontSize: 8.5,
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            _periodLabel,
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: [t('Tanggal'), t('Order'), t('Pendapatan')],
            data: [
              for (final day in days.reversed)
                [
                  chatDateLabel(day.toIso8601String()),
                  '${grouped[day]?.length ?? 0}',
                  formatMoney(currency, _revenueOf(grouped[day] ?? const [])),
                ],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: tealLight),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            headerAlignment: pw.Alignment.centerLeft,
            headerAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
            },
            cellAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(2.4),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(1.8),
            },
          ),
          pw.SizedBox(height: 12),
          if (topPdf.isNotEmpty) ...[
            pw.Text(
              t('Produk terlaris'),
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: teal,
              ),
            ),
            pw.SizedBox(height: 4),
            for (final entry in topPdf.take(5))
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        entry.key,
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ),
                    pw.Text(
                      '${entry.value}x',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            pw.SizedBox(height: 12),
          ],
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  t('Daftar order'),
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: teal,
                  ),
                ),
              ),
              pw.Text(
                '${t('Total')} (${recentOrders.length} ${t('Order')}): '
                '${formatMoney(currency, listedTotal)}',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: teal,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: [
              t('Tanggal'),
              '#',
              t('Pemesan'),
              t('Bisnis'),
              t('Status'),
              t('Bayar'),
              t('Nilai'),
            ],
            data: [
              for (final order in recentOrders)
                [
                  '${chatDateLabel(order['created_at'])} '
                      '${_pdfTime(order['created_at'])}',
                  '${order['order_id'] ?? order['job_id'] ?? order['chat_order_id'] ?? '-'}',
                  customerOf(order),
                  businessOf(order),
                  _statusText(t, '${order['status'] ?? ''}'),
                  paymentOf(order),
                  formatMoney(currency, currentOrderPrice(order)),
                ],
            ],
            headerStyle: pw.TextStyle(
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
              color: teal,
            ),
            cellStyle: const pw.TextStyle(fontSize: 7.5),
            headerDecoration: const pw.BoxDecoration(color: tealLight),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            headerAlignment: pw.Alignment.centerLeft,
            headerAlignments: {
              1: pw.Alignment.centerRight,
              6: pw.Alignment.centerRight,
            },
            cellAlignments: {
              1: pw.Alignment.centerRight,
              6: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(1.5),
              1: const pw.FlexColumnWidth(0.7),
              2: const pw.FlexColumnWidth(1.5),
              3: const pw.FlexColumnWidth(1.5),
              4: const pw.FlexColumnWidth(1.1),
              5: const pw.FlexColumnWidth(1.6),
              6: const pw.FlexColumnWidth(1.4),
            },
          ),
          if (recentOrders.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                t('Tidak ada order pada periode ini.'),
                style: const pw.TextStyle(
                  fontSize: 8.5,
                  color: PdfColors.grey700,
                ),
              ),
            ),
        ],
      ),
    );
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/laporan-bisnis-${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await doc.save(), flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/pdf')],
        subject: UiText.t(context, 'Laporan Bisnis'),
      );
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  int _countStatus(String status) =>
      orders.where((order) => '${order['status']}' == status).length;

  String _pdfTime(dynamic iso) {
    final parsed = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (parsed == null) return '';
    return DateFormat('HH:mm').format(parsed);
  }

  String _statusText(
      String Function(String, [List<String>?]) t, String status) {
    const labels = {
      'mengirim': 'Mengirim',
      'terkirim': 'Terkirim',
      'ditawar': 'Ditawar',
      'disetujui': 'Disetujui',
      'batal_diminta': 'Minta batal',
      'dibatalkan': 'Dibatalkan',
      'selesai': 'Selesai',
    };
    return t(labels[status] ?? 'Order');
  }

  Widget _statusPill(
    BuildContext context,
    String label,
    int count,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 4.5,
            height: 4.5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodBar(BuildContext context) {
    final scheme = _Scheme(context);
    final items = [
      ('today', UiText.t(context, 'Hari ini')),
      ('7d', UiText.t(context, '{0} h', ['7'])),
      ('30d', UiText.t(context, '{0} h', ['30'])),
      ('month', UiText.t(context, 'Bulan ini')),
    ];
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Semantics(
                button: true,
                selected: _period == item.$1,
                label: item.$2,
                excludeSemantics: true,
                child: SizedBox(
                  height: 32,
                  child: Button(
                    onPressed: () => setState(() => _period = item.$1),
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 7),
                      ),
                      backgroundColor: WidgetStatePropertyAll(
                        _period == item.$1
                            ? scheme.primary.withValues(alpha: 0.14)
                            : Colors.transparent,
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    child: Text(
                      item.$2,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: _period == item.$1
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _period == item.$1
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _revenueChart(
    BuildContext context,
    _Scheme scheme,
    List<DateTime> days,
    Map<DateTime, List<Map<String, dynamic>>> grouped,
    String currency,
  ) {
    final weekdays = [
      UiText.t(context, 'Min'),
      UiText.t(context, 'Sen'),
      UiText.t(context, 'Sel'),
      UiText.t(context, 'Rab'),
      UiText.t(context, 'Kam'),
      UiText.t(context, 'Jum'),
      UiText.t(context, 'Sab'),
    ];
    final today = DateTime.now();
    final entries = <({DateTime day, int count, num revenue})>[];
    for (final day in days.reversed) {
      final rows = grouped[day] ?? const <Map<String, dynamic>>[];
      entries.add((day: day, count: rows.length, revenue: _revenueOf(rows)));
    }
    final maxRevenue =
        entries.fold<num>(0, (m, e) => e.revenue > m ? e.revenue : m);
    final totalRevenue = entries.fold<num>(0, (s, e) => s + e.revenue);
    final totalOrders = entries.fold<int>(0, (s, e) => s + e.count);
    final customers = <int>{
      for (final entry in entries)
        for (final order in (grouped[entry.day] ?? const []))
          if (order['requester_account_id'] is int)
            order['requester_account_id'] as int,
    }.length;
    final average =
        totalOrders == 0 ? 0 : (totalRevenue / totalOrders).round();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  formatMoney(currency, totalRevenue),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${UiText.t(context, 'Rata-rata/order')} '
                    '${formatMoney(currency, average)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${UiText.t(context, '{0} pelanggan', ['$customers'])} · '
                    '$totalOrders ${UiText.t(context, 'Order')}',
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (totalOrders == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Column(
                  children: [
                    Icon(FluentIcons.bar_chart4,
                        size: 30, color: scheme.onSurfaceVariant),
                    const SizedBox(height: 4),
                    Text(
                      UiText.t(
                          context, 'Belum ada pendapatan pada periode ini.'),
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          else ...[
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final entry in entries)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _showDayDetail(
                          context, entry.day, grouped, currency),
                      child: Tooltip(
                      message:
                          '${chatDateLabel(entry.day.toIso8601String())} · '
                          '${formatMoney(currency, entry.revenue)} · '
                          '${entry.count} ${UiText.t(context, 'Order')}',
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: _periodDays.length > 7 ? 0.8 : 3),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height: maxRevenue == 0
                                ? 2
                                : (entry.revenue / maxRevenue * 62)
                                    .clamp(2.0, 62.0),
                            decoration: BoxDecoration(
                              color: entry.day.year == today.year &&
                                      entry.day.month == today.month &&
                                      entry.day.day == today.day
                                  ? scheme.primary
                                  : scheme.primary.withValues(alpha: 0.45),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3)),
                            ),
                          ),
                        ),
                      ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              for (var i = 0; i < entries.length; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      _periodDays.length <= 7
                          ? weekdays[entries[i].day.weekday % 7]
                          : (i % 5 == 0 || i == entries.length - 1
                              ? '${entries[i].day.day}'
                              : ''),
                      style: TextStyle(
                        fontSize: 8.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          ],
        ],
      ),
    );
  }

  String _customerOf(Map<String, dynamic> order) {
    for (final key in ['requester_name', 'customer_name', 'driver_name']) {
      final value = '${order[key] ?? ''}'.trim();
      if (value.isNotEmpty) return value;
    }
    return '-';
  }

  bool _inPeriod(Map<String, dynamic> order, List<DateTime> daysNow) {
    final date = DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
    if (date == null) return false;
    return daysNow.any((day) =>
        day.year == date.year &&
        day.month == date.month &&
        day.day == date.day);
  }

  Future<void> _showDayDetail(
    BuildContext context,
    DateTime day,
    Map<DateTime, List<Map<String, dynamic>>> grouped,
    String currency,
  ) async {
    final rows = grouped[day] ?? const <Map<String, dynamic>>[];
    final completed =
        rows.where((row) => '${row['status']}' == 'selesai').toList();
    num gross = 0;
    num fee = 0;
    var cash = 0;
    var transfer = 0;
    var unpaid = 0;
    for (final row in completed) {
      gross += currentOrderPrice(row) ?? 0;
      fee += (row['platform_fee'] as num?)?.toInt() ?? 0;
      final paid =
          '${row['payment_status'] ?? row['payment_record_status'] ?? ''}' ==
              'paid';
      if (!paid) {
        unpaid++;
      } else if ('${row['payment_channel'] ?? ''}'.trim().isNotEmpty) {
        transfer++;
      } else {
        cash++;
      }
    }
    final net = gross - fee;
    final customers = {
      for (final row in rows)
        if (_customerOf(row) != '-') _customerOf(row),
    };
    final scheme = _Scheme(context);
    if (!mounted) return;
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                chatDateLabel(day.toIso8601String()),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800),
              ),
              Text(
                '${rows.length} ${UiText.t(sheetContext, 'Order')} · '
                '${customers.length} ${UiText.t(sheetContext, 'Pelanggan')}',
                style: TextStyle(
                    fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _dayStat(sheetContext, 'Kotor',
                        formatMoney(currency, gross), scheme.onSurface),
                  ),
                  Expanded(
                    child: _dayStat(sheetContext, 'Komisi',
                        formatMoney(currency, fee), scheme.error),
                  ),
                  Expanded(
                    child: _dayStat(sheetContext, 'Bersih',
                        formatMoney(currency, net), context.sekitar.success),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _statusPill(sheetContext, UiText.t(sheetContext, 'Tunai'),
                      cash,
                      FluentTheme.of(sheetContext).brightness == Brightness.dark
                          ? context.sekitar.success
                          : context.sekitar.successText),
                  _statusPill(sheetContext,
                      UiText.t(sheetContext, 'Transfer'), transfer, scheme.primary),
                  _statusPill(
                      sheetContext,
                      UiText.t(sheetContext, 'Belum dibayar'),
                      unpaid,
                      FluentTheme.of(sheetContext).brightness == Brightness.dark
                          ? context.sekitar.warningBright
                          : context.sekitar.warning),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dayStat(
      BuildContext context, String label, String value, Color color) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }

  Future<void> _downloadCsv(BuildContext context) async {
    final daysNow = _periodDays;
    final rows = orders.where((order) => _inPeriod(order, daysNow)).toList()
      ..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    String esc(String value) => '"${value.replaceAll('"', '""')}"';
    final buffer = StringBuffer();
    String channelName(String code) {
      switch (code) {
        case 'BC':
          return 'BCA VA';
        case 'BN':
          return 'BNI VA';
        case 'BR':
          return 'BRI VA';
        case 'M2':
          return 'Mandiri VA';
        case 'QR':
        case 'NQ':
          return 'QRIS';
        case 'OV':
          return 'OVO';
        case 'DA':
          return 'DANA';
        case 'SP':
          return 'ShopeePay';
        case 'LA':
          return 'LinkAja';
        default:
          return code;
      }
    }

    buffer.writeln([
      UiText.t(context, 'Tanggal'),
      'ID',
      UiText.t(context, 'Pemesan'),
      UiText.t(context, 'Status'),
      UiText.t(context, 'Bayar'),
      UiText.t(context, 'Kotor'),
      UiText.t(context, 'Komisi'),
      UiText.t(context, 'Bersih'),
    ].map(esc).join(','));
    for (final order in rows) {
      final gross = currentOrderPrice(order) ?? 0;
      final fee = (order['platform_fee'] as num?)?.toInt() ?? 0;
      final channel = '${order['payment_channel'] ?? ''}'.trim();
      final paid =
          '${order['payment_status'] ?? order['payment_record_status'] ?? ''}' ==
              'paid';
      buffer.writeln([
        '${chatDateLabel(order['created_at'])} ${_pdfTime(order['created_at'])}',
        '${order['order_id'] ?? order['job_id'] ?? order['chat_order_id'] ?? '-'}',
        _customerOf(order),
        _statusText(
            (key, [args]) => UiText.t(context, key, args), '${order['status'] ?? ''}'),
        paid
            ? (channel.isEmpty
                ? UiText.t(context, 'Tunai')
                : '${UiText.t(context, 'Transfer')} ${channelName(channel)}')
            : UiText.t(context, 'Belum dibayar'),
        '$gross',
        '$fee',
        '${gross - fee}',
      ].map(esc).join(','));
    }
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/laporan-bisnis-${DateTime.now().millisecondsSinceEpoch}.csv',
      );
      await file.writeAsString(buffer.toString(), flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: UiText.t(context, 'Laporan Bisnis'),
      );
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  Widget _reportIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final scheme = _Scheme(context);
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Button(
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              scheme.cardSolid,
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: scheme.outlineVariant,
                ),
              ),
            ),
          ),
          child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }

  Widget _accountSelector(BuildContext context, _Scheme scheme) {
    final accounts = context
        .read<AuthStore>()
        .accounts
        .where((account) =>
            '${account['type_code']}' != 'personal' &&
            account['account_id'] is int)
        .toList();
    if (accounts.length < 2) return const SizedBox.shrink();
    final selected = _accountFilter == null
        ? null
        : accounts.firstWhere(
            (account) => account['account_id'] == _accountFilter,
            orElse: () => const <String, dynamic>{},
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Tooltip(
          message: UiText.t(context, 'Bisnis'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final value = await _showActionMenu<int>(context, [
                (
                  value: 0,
                  child: Text(UiText.t(context, 'Semua bisnis')),
                ),
                for (final account in accounts)
                  (
                    value: account['account_id'] as int,
                    child: Text('${account['display_name'] ?? ''}'),
                  ),
              ]);
              if (value != null) {
                _selectAccount(value == 0 ? null : value);
              }
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _accountFilter != null
                    ? scheme.primary.withValues(alpha: 0.14)
                    : scheme.cardSolid,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _accountFilter != null
                      ? scheme.primary.withValues(alpha: 0.35)
                      : scheme.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(FluentIcons.shop,
                      size: 15,
                      color: _accountFilter != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        selected == null
                            ? UiText.t(context, 'Semua bisnis')
                            : '${selected['display_name'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _accountFilter != null
                              ? scheme.primary
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  Icon(FluentIcons.chevron_down,
                      size: 16,
                      color: _accountFilter != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final rows = orders;
    final grouped = _groupByDay();
    final now = DateTime.now();
    final days = _periodDays;
    final currency = _currencyOf(null);
    final ratingCount = _accountFilter == null
        ? summary['ratingCount'] as int? ?? 0
        : _accountRating['count'] as int? ?? 0;
    final ratingValue = _accountFilter == null
        ? ((summary['rating'] as num?) ?? 0).toDouble()
        : ((_accountRating['average'] as num?) ?? 0).toDouble();
    bool isToday(DateTime? date) =>
        date != null &&
        date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
    DateTime? createdAt(Map<String, dynamic> order) =>
        DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
    bool inPeriod(Map<String, dynamic> order) {
      final date = createdAt(order);
      if (date == null) return false;
      return days.any((day) =>
          day.year == date.year &&
          day.month == date.month &&
          day.day == date.day);
    }

    final activeCount = rows
        .where((row) => !['selesai', 'dibatalkan'].contains('${row['status']}'))
        .length;
    final todayCount = rows.where((row) => isToday(createdAt(row))).length;
    final todayRevenue = rows
        .where((row) =>
            isToday(createdAt(row)) && '${row['status']}' == 'selesai')
        .fold<num>(
          0,
          (sum, row) =>
              sum +
              (currentOrderPrice(row) ?? 0) -
              ((row['platform_fee'] as num?)?.toInt() ?? 0),
        );
    final periodRows = rows.where(inPeriod).toList();
    final periodCompleted =
        periodRows.where((row) => '${row['status']}' == 'selesai').toList();
    num grossRevenue = 0;
    num commission = 0;
    var transferCount = 0;
    var cashCount = 0;
    var unpaidCount = 0;
    for (final row in periodCompleted) {
      final price = currentOrderPrice(row) ?? 0;
      final fee = (row['platform_fee'] as num?)?.toInt() ?? 0;
      grossRevenue += price;
      commission += fee;
      final paid = '${row['payment_status'] ?? row['payment_record_status'] ?? ''}' ==
          'paid';
      if (!paid) {
        unpaidCount++;
      } else if ('${row['payment_channel'] ?? ''}'.trim().isNotEmpty) {
        transferCount++;
      } else {
        cashCount++;
      }
    }
    final netRevenue = grossRevenue - commission;
    final previousDays = days
        .map((day) => day.subtract(Duration(days: days.length)))
        .toSet();
    final previousRevenue = rows
        .where((row) {
          final date = createdAt(row);
          if (date == null || '${row['status']}' != 'selesai') return false;
          return previousDays.any((day) =>
              day.year == date.year &&
              day.month == date.month &&
              day.day == date.day);
        })
        .fold<num>(
          0,
          (sum, row) =>
              sum +
              (currentOrderPrice(row) ?? 0) -
              ((row['platform_fee'] as num?)?.toInt() ?? 0),
        );
    final revenueDelta = previousRevenue == 0
        ? null
        : ((netRevenue - previousRevenue) / previousRevenue * 100).round();
    final hourCounts = <int, int>{};
    for (final row in periodRows) {
      final date = createdAt(row);
      if (date == null) continue;
      hourCounts[date.hour] = (hourCounts[date.hour] ?? 0) + 1;
    }
    final peakHours = hourCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final currentCustomers = <String>{
      for (final row in periodRows)
        if (_customerOf(row) != '-') _customerOf(row),
    };
    final oldestDay = days.last;
    final previousCustomers = <String>{
      for (final row in rows)
        if ((createdAt(row)?.isBefore(oldestDay) ?? false) &&
            _customerOf(row) != '-')
          _customerOf(row),
    };
    final newCustomers =
        currentCustomers.difference(previousCustomers).length;
    final returningCustomers =
        currentCustomers.intersection(previousCustomers).length;
    final heat = List.generate(7, (_) => List<int>.filled(24, 0));
    for (final row in periodRows) {
      final date = createdAt(row);
      if (date == null) continue;
      heat[(date.weekday - 1) % 7][date.hour]++;
    }
    final heatMax = heat
        .expand((row) => row)
        .fold<int>(0, (max, value) => value > max ? value : max);
    final weekdayShort = [
      UiText.t(context, 'Sen'),
      UiText.t(context, 'Sel'),
      UiText.t(context, 'Rab'),
      UiText.t(context, 'Kam'),
      UiText.t(context, 'Jum'),
      UiText.t(context, 'Sab'),
      UiText.t(context, 'Min'),
    ];
    Widget reportCard({
      required Widget child,
      EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(10, 6, 10, 6),
    }) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: scheme.cardSolid,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant,
          ),
        ),
        child: child,
      );
    }
    final heatmapCard = reportCard(
      child: Column(
        children: [
          for (var day = 0; day < 7; day++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 0.5),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      weekdayShort[day],
                      style: TextStyle(
                          fontSize: 9, color: scheme.onSurfaceVariant),
                    ),
                  ),
                  for (var hour = 0; hour < 24; hour++)
                    Expanded(
                      child: Tooltip(
                        message: '${weekdayShort[day]} ${hour.toString().padLeft(2, '0')}:00 · ${heat[day][hour]}',
                        child: Container(
                          height: 8,
                          margin: const EdgeInsets.symmetric(horizontal: 0.6),
                          decoration: BoxDecoration(
                            color: heat[day][hour] == 0 || heatMax == 0
                                ? scheme.onSurfaceVariant.withValues(alpha: 0.08)
                                : scheme.primary.withValues(
                                    alpha: 0.2 +
                                        0.8 * (heat[day][hour] / heatMax),
                                  ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    final topItems = <String, int>{};
    for (final row in periodCompleted) {
      final items = row['items'];
      if (items is! List) continue;
      for (final item in items.whereType<Map>()) {
        final name = '${item['name'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        final qty = (item['quantity'] as num?)?.toInt() ?? 1;
        topItems[name] = (topItems[name] ?? 0) + qty;
      }
    }
    final topList = topItems.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final cards = <Widget>[
      _SummaryCard(
        icon: FluentIcons.task_list,
        label: UiText.t(context, 'Order aktif'),
        value: '$activeCount',
      ),
      _SummaryCard(
        icon: FluentIcons.calendar,
        label: UiText.t(context, 'Hari ini'),
        value: '$todayCount',
      ),
      _SummaryCard(
        icon: FluentIcons.money,
        label: UiText.t(context, 'Pendapatan'),
        value: formatMoney(currency, todayRevenue),
        hint: UiText.t(context, 'Hari ini'),
      ),
      _SummaryCard(
        icon: FluentIcons.favorite_star,
        label: UiText.t(context, 'Rating'),
        value: ratingValue.toStringAsFixed(1),
        hint: ratingCount > 0
            ? UiText.t(context, '{0} orang', ['$ratingCount'])
            : null,
      ),
    ];
    Widget sectionTitle(String text, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(left: 2, top: 4, bottom: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        );
    Widget rowLine(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 13))),
              Text(value,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
        );
    Widget summaryGrid(int columns) => LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 5.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in cards)
                  SizedBox(width: width, child: card),
              ],
            );
          },
        );
    final statusCard = reportCard(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              UiText.t(context, 'Status'),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Wrap(
                spacing: 4,
                runSpacing: 3,
                children: [
                  _statusPill(
                    context,
                    UiText.t(context, 'Total'),
                    rows.length,
                    scheme.onSurfaceVariant,
                  ),
                  _statusPill(
                    context,
                    UiText.t(context, 'Baru'),
                    _countStatus('terkirim') + _countStatus('ditawar'),
                    scheme.brightness == Brightness.dark
                        ? context.sekitar.warningBright
                        : context.sekitar.warning,
                  ),
                  _statusPill(
                    context,
                    UiText.t(context, 'Aktif'),
                    _countStatus('disetujui') + _countStatus('batal_diminta'),
                    scheme.primary,
                  ),
                  _statusPill(
                    context,
                    UiText.t(context, 'Selesai'),
                    _countStatus('selesai'),
                    scheme.brightness == Brightness.dark
                        ? context.sekitar.success
                        : context.sekitar.success,
                  ),
                  _statusPill(
                    context,
                    UiText.t(context, 'Batal'),
                    _countStatus('dibatalkan'),
                    scheme.error,
                  ),
                ],
              ),
            ),
          ],
        ),
    );
    final chart = _revenueChart(context, scheme, days, grouped, currency);
    Widget financeCell(String label, String value, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 10, color: scheme.onSurfaceVariant)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ],
          ),
        );
    Widget payChip(IconData icon, String label, int count, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              '$label $count',
              style:
                  TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      );
    }

    final monthNet = rows
        .where((row) {
          final date = createdAt(row);
          return date != null &&
              date.month == now.month &&
              date.year == now.year &&
              '${row['status']}' == 'selesai';
        })
        .fold<num>(
          0,
          (sum, row) =>
              sum +
              (currentOrderPrice(row) ?? 0) -
              ((row['platform_fee'] as num?)?.toInt() ?? 0),
        );
    final profit = monthNet - _expense;
    final targetProgress =
        _target <= 0 ? 0.0 : (monthNet / _target).clamp(0.0, 1.0);
    final monthlyCard = Container(
      padding: const EdgeInsets.fromLTRB(10, 2, 6, 4),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                UiText.t(context, 'Bulan ini'),
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 6),
              if (_target <= 0)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      height: 36,
                      child: Button(
                        onPressed: _editTarget,
                        style: ButtonStyle(
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8),
                          ),
                          backgroundColor: WidgetStatePropertyAll(
                            scheme.primary.withValues(alpha: 0.10),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: scheme.primary.withValues(alpha: 0.30),
                              ),
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FluentIcons.add,
                              size: 14,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                UiText.t(context, 'Belum ada target'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
              Tooltip(
                message: UiText.t(context, 'Atur target'),
                child: SizedBox(
                  width: 32,
                  height: 36,
                  child: IconButton(
                    icon: const Icon(FluentIcons.flag, size: 17),
                    onPressed: _editTarget,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(EdgeInsets.zero),
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: UiText.t(context, 'Atur biaya'),
                child: SizedBox(
                  width: 32,
                  height: 36,
                  child: IconButton(
                    icon: const Icon(FluentIcons.receipt_check, size: 17),
                    onPressed: _editExpense,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(EdgeInsets.zero),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_target > 0) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatMoney(currency, monthNet)} / '
                    '${formatMoney(currency, _target)}',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  UiText.t(context, '{0}% dari target',
                      ['${(targetProgress * 100).round()}']),
                  style: TextStyle(
                      fontSize: 10, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: ProgressBar(
                value: targetProgress * 100,
                strokeWidth: 6,
                backgroundColor:
                    scheme.onSurfaceVariant.withValues(alpha: 0.15),
                activeColor: scheme.primary,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  '${UiText.t(context, 'Biaya bulan ini')}: '
                  '${formatMoney(currency, _expense)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 9.5, color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${UiText.t(context, 'Laba bulan ini')}: '
                  '${formatMoney(currency, profit)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: profit >= 0
                        ? context.sekitar.success
                        : scheme.error,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final financeCard = Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              financeCell(UiText.t(context, 'Kotor'),
                  formatMoney(currency, grossRevenue), scheme.onSurface),
              financeCell(UiText.t(context, 'Komisi'),
                  formatMoney(currency, commission), scheme.error),
              financeCell(UiText.t(context, 'Bersih'),
                  formatMoney(currency, netRevenue), context.sekitar.success),
            ],
          ),
          if (revenueDelta != null) ...[
            const SizedBox(height: 4),
            Text(
              '${revenueDelta > 0 ? '+' : ''}$revenueDelta% '
              '${UiText.t(context, 'vs periode lalu')}',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: revenueDelta >= 0
                    ? context.sekitar.success
                    : scheme.error,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            UiText.t(context, 'Metode pembayaran'),
            style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              payChip(FluentIcons.money, UiText.t(context, 'Tunai'),
                  cashCount,
                  scheme.brightness == Brightness.dark
                      ? context.sekitar.success
                      : context.sekitar.successText),
              payChip(FluentIcons.bank,
                  UiText.t(context, 'Transfer'), transferCount, scheme.primary),
              payChip(
                  FluentIcons.clock,
                  UiText.t(context, 'Belum dibayar'),
                  unpaidCount,
                  scheme.brightness == Brightness.dark
                      ? context.sekitar.warningBright
                      : context.sekitar.warning),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            UiText.t(context, '{0} baru · {1} berulang',
                ['$newCustomers', '$returningCustomers']),
            style:
                TextStyle(fontSize: 9.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
    final peakCard = reportCard(
      child: peakHours.isEmpty
          ? Text(
              UiText.t(context, 'Belum ada order pada periode ini.'),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final entry in peakHours.take(3))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            '${entry.key.toString().padLeft(2, '0')}:00',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: ProgressBar(
                              value: (entry.value /
                                      (peakHours.first.value == 0
                                          ? 1
                                          : peakHours.first.value)) *
                                  100,
                              strokeWidth: 6,
                              backgroundColor: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.15),
                              activeColor: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${entry.value}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
    final topProducts = reportCard(
      child: topList.isEmpty
          ? Text(
              UiText.t(context, 'Tidak ada data produk.'),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final entry in topList.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          '${entry.value}×',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
    final accountSelector = _accountSelector(context, scheme);
    final driverAccounts = context
        .read<AuthStore>()
        .accounts
        .where((account) {
          final type = '${account['type_code'] ?? ''}';
          return type.startsWith('driver_') ||
              type == 'kurir_makanan' ||
              type == 'kurir_barang' ||
              type == 'courier';
        })
        .toList();
    final showBalance = _accountFilter == null
        ? driverAccounts.isNotEmpty
        : driverAccounts.any((account) => account['account_id'] == _accountFilter);
    final balanceCard = showBalance
        ? _PayoutBalanceCard(
            key: ValueKey(_accountFilter),
            accountId: _accountFilter,
          )
        : const SizedBox.shrink();
    final tableTitle = _periodLabel;
    final tableCard = reportCard(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        children: [
          for (var index = 0; index < days.length; index++) ...[
            rowLine(
              chatDateLabel(days[index].toIso8601String()),
              '${grouped[days[index]]?.length ?? 0} · '
              '${formatMoney(currency, _revenueOf(grouped[days[index]] ?? const []))}',
            ),
            if (index < days.length - 1) const Divider(),
          ],
        ],
      ),
    );
    final periodChips = _periodBar(context);
    final exportButtons = Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => _downloadPdf(context),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.pdf, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      UiText.t(context, 'Unduh PDF'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => _downloadCsv(context),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.table, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      UiText.t(context, 'Unduh CSV'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth != 0) return false;
        businessListScrolled.value = notification.metrics.pixels > 4;
        return false;
      },
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 540 &&
            constraints.maxWidth > constraints.maxHeight;
        final bottomPad = 88.0 + MediaQuery.viewPaddingOf(context).bottom;
        if (wide) {
          return ListView(
            padding: EdgeInsets.fromLTRB(8, 50, 8, bottomPad),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: accountSelector),
                                const SizedBox(width: 4),
                                _reportIconButton(
                                  tooltip: UiText.t(context, 'Muat ulang'),
                                  icon: FluentIcons.refresh,
                                  onPressed: onRefresh,
                                ),
                              ],
                            ),
                            balanceCard,
                            const SizedBox(height: 6),
                            monthlyCard,
                            const SizedBox(height: 6),
                            summaryGrid(2),
                            const SizedBox(height: 4),
                            statusCard,
                            const SizedBox(height: 6),
                            exportButtons,
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            sectionTitle(
                              UiText.t(context, 'Pendapatan'),
                              trailing: periodChips,
                            ),
                            chart,
                            const SizedBox(height: 6),
                            financeCard,
                            sectionTitle(UiText.t(context, 'Jam sibuk')),
                            peakCard,
                            sectionTitle(UiText.t(context, 'Peta jam')),
                            heatmapCard,
                            sectionTitle(
                                UiText.t(context, 'Produk terlaris')),
                            topProducts,
                            sectionTitle(tableTitle),
                            tableCard,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: EdgeInsets.fromLTRB(10, 50, 10, bottomPad),
          children: [
            accountSelector,
            balanceCard,
            const SizedBox(height: 6),
            monthlyCard,
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Text(
                      UiText.t(context, 'Ringkasan'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                _reportIconButton(
                  tooltip: UiText.t(context, 'Muat ulang'),
                  icon: FluentIcons.refresh,
                  onPressed: onRefresh,
                ),
                const SizedBox(width: 4),
                _reportIconButton(
                  tooltip: UiText.t(context, 'Unduh CSV'),
                  icon: FluentIcons.table,
                  onPressed: () => _downloadCsv(context),
                ),
                const SizedBox(width: 4),
                _reportIconButton(
                  tooltip: UiText.t(context, 'Unduh PDF'),
                  icon: FluentIcons.pdf,
                  onPressed: () => _downloadPdf(context),
                ),
              ],
            ),
            const SizedBox(height: 4),
            summaryGrid(4),
            const SizedBox(height: 5),
            statusCard,
            sectionTitle(
              UiText.t(context, 'Pendapatan'),
              trailing: periodChips,
            ),
            chart,
            const SizedBox(height: 6),
            financeCard,
            sectionTitle(UiText.t(context, 'Jam sibuk')),
            peakCard,
            sectionTitle(UiText.t(context, 'Peta jam')),
            heatmapCard,
            sectionTitle(UiText.t(context, 'Produk terlaris')),
            topProducts,
            sectionTitle(tableTitle),
            tableCard,
          ],
        );
      }),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    this.hint,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: scheme.primary),
              const SizedBox(width: 3),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 9.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                if (hint != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 3, bottom: 2),
                    child: Text(
                      hint!,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 8.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessChatOrders extends StatefulWidget {
  const _BusinessChatOrders({this.header, this.active = true});

  final Widget? header;
  final bool active;

  @override
  State<_BusinessChatOrders> createState() => _BusinessChatOrdersState();
}

class _BusinessChatOrdersState extends State<_BusinessChatOrders>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Only animate while an order is actually active; a permanently repeating
  /// controller keeps the whole app at 60 fps in the background.
  void _syncBlink() {
    final hasActive = widget.active && _orders.any(_isOngoing);
    if (hasActive && !_blink.isAnimating) {
      _blink.repeat(reverse: true);
    } else if (!hasActive && _blink.isAnimating) {
      _blink.stop();
    }
  }
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _loadingMore = false;
  bool _chatMore = false;
  bool _marketMore = false;
  bool _suppressReload = false;
  bool _filterElevated = false;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _expiryTimer;
  Timer? _searchDebounce;
  int _chatCursor = 0;
  int _marketCursor = 0;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'all';
  String _query = '';
  int? _businessFilter;

  @override
  void initState() {
    super.initState();
    chatOrdersRefreshTick.addListener(_loadSilently);
    _wsSub = context.read<AuthStore>().ws.events.listen(_onRealtime);
    _expiryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !widget.active) return;
      var expired = false;
      for (final order in _orders) {
        if (!['terkirim', 'ditawar'].contains('${order['status']}')) continue;
        if ('${order['expires_at'] ?? ''}'.isEmpty) continue;
        if (negotiationCountdown(order['expires_at']) == '00:00') {
          expired = true;
        }
      }
      if (expired) {
        _load(force: true, silent: true, notify: false);
        chatOrdersRefreshTick.value++;
      }
    });
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
        _loadMore();
      }
      final elevated = _scroll.position.pixels > 4;
      if (elevated != _filterElevated) {
        setState(() => _filterElevated = elevated);
      }
      businessListScrolled.value = elevated;
    });
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant _BusinessChatOrders oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _syncBlink();
      if (widget.active && _orders.isEmpty) _load();
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _wsSub?.cancel();
    _blink.dispose();
    _scroll.dispose();
    chatOrdersRefreshTick.removeListener(_loadSilently);
    super.dispose();
  }

  List<Map<String, dynamic>> _businessAccounts(BuildContext context) {
    return context
        .read<AuthStore>()
        .accounts
        .where((account) =>
            '${account['type_code']}' != 'personal' &&
            account['account_id'] is int)
        .toList();
  }

  Map<String, dynamic>? _businessById(BuildContext context, Object? id) {
    if (id is! int) return null;
    for (final account in _businessAccounts(context)) {
      if (account['account_id'] == id) return account;
    }
    return null;
  }

  Map<String, dynamic> _businessAccountMap(
    BuildContext context, {
    required Object? accountId,
    Map<String, dynamic>? fallback,
  }) {
    final own = _businessById(context, accountId);
    final source = <String, dynamic>{
      if (fallback != null) ...fallback,
      if (own != null) ...own,
    };
    final type = '${source['type_code'] ?? ''}';
    return {
      ...source,
      'account_id': accountId,
      'display_name': '${source['display_name'] ?? ''}',
      'handle': '${source['handle'] ?? ''}',
      'type_code': type.isEmpty || type == 'personal' ? 'business' : type,
      'is_active': source['is_active'] != false,
      'verified': source['verified'] == true,
    };
  }

  int? _orderBusinessId(Map<String, dynamic> order) {
    final kind = '${order['_kind']}';
    if (kind == 'market') {
      final provider = order['provider'];
      if (provider is Map && provider['account_id'] is int) {
        return provider['account_id'] as int;
      }
      final id = order['provider_account_id'];
      return id is int ? id : null;
    }
    final id = order['driver_account_id'];
    return id is int ? id : null;
  }

  void _onRealtime(Map<String, dynamic> event) {
    if (!mounted) return;
    final name = '${event['event']}';
    if (name == 'reconnected') {
      _load(force: true, silent: true, notify: false);
      return;
    }
    if (name == 'order.updated') {
      final payload = event['payload'];
      if (payload is! Map) {
        _load(force: true, silent: true, notify: false);
        chatOrdersRefreshTick.value++;
        return;
      }
      final update = Map<String, dynamic>.from(payload);
      final orderId = update['order_id'];
      final myBusinesses = _businessAccounts(context);
      final myIds = myBusinesses
          .map((account) => account['account_id'])
          .whereType<int>()
          .toSet();
      final myNames = myBusinesses
          .map((account) => '${account['display_name'] ?? ''}'.trim())
          .where((name) => name.isNotEmpty)
          .toSet();
      final providerName = '${update['provider_name'] ?? ''}'.trim();
      var index = _orders.indexWhere(
        (row) =>
            '${row['_kind']}' == 'market' && row['order_id'] == orderId,
      );
      if (index < 0) {
        // Only refresh for marketplace updates that belong to one of the
        // user's business accounts; customer-side updates are irrelevant here.
        if (myIds.isEmpty ||
            (providerName.isNotEmpty && !myNames.contains(providerName))) {
          return;
        }
        _load(force: true, silent: true, notify: false);
        chatOrdersRefreshTick.value++;
        return;
      }
      final previous = _orders[index];
      final previousPaid = '${previous['payment_status'] ?? ''}' == 'paid';
      final merged = {...previous, ...update, '_kind': 'market'};
      final nextStatus = '${merged['status']}';
      final nextPaid = '${merged['payment_status'] ?? ''}' == 'paid';
      setState(() {
        _orders[index] = merged;
      });
      _syncBlink();
      if (!previousPaid &&
          nextPaid &&
          !['cancelled'].contains(nextStatus) &&
          mounted) {
        showAppToast(context, UiText.t(context, 'Pembayaran diterima'));
      }
      chatOrdersRefreshTick.value++;
      return;
    }
    if (name != 'chat_order.updated') return;
    final payload = event['payload'];
    if (payload is! Map) return;
    final order = Map<String, dynamic>.from(payload);
    final driverId = order['driver_account_id'];
    final myBusinessIds = _businessAccounts(context)
        .map((account) => account['account_id'])
        .toSet();
    if (!myBusinessIds.contains(driverId)) return;
    final updated = {...order, '_kind': 'chat'};
    final index = _orders.indexWhere(
      (row) =>
          '${row['_kind']}' == 'chat' && row['order_id'] == updated['order_id'],
    );
    if (index < 0) {
      // New order: show it immediately, then reload for counterpart details.
      setState(() {
        _orders = [..._orders, updated]..sort(
            (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
          );
      });
      _load(force: true, silent: true);
      chatOrdersRefreshTick.value++;
      return;
    }
    final merged = {..._orders[index], ...updated};
    final nextStatus = '${merged['status']}';
    if (['dibatalkan', 'selesai', 'disetujui'].contains(nextStatus)) {
      // The order no longer needs to ring: dismiss any CallKit notification.
      FlutterCallkitIncoming.endCall('order-${merged['order_id']}');
    }
    final prevPayment = '${_orders[index]['payment_status'] ?? ''}';
    final nextPayment = '${merged['payment_status'] ?? ''}';
    setState(() {
      _orders[index] = merged;
    });
    _syncBlink();
    if (nextPayment != prevPayment &&
        (nextPayment == 'paid' || nextPayment == 'failed')) {
      showAppToast(
        context,
        UiText.t(
            context,
            nextPayment == 'paid'
                ? 'Pembayaran diterima'
                : 'Pembayaran gagal'),
        error: nextPayment != 'paid',
      );
    }
    if ('${merged['requester_name'] ?? ''}'.isEmpty) {
      _load(force: true, silent: true);
      chatOrdersRefreshTick.value++;
      return;
    }
    _suppressReload = true;
    chatOrdersRefreshTick.value++;
  }

  Future<({List<Map<String, dynamic>> rows, bool more, int cursor})> _fetchChat(
      int before) async {
    final data = await context.read<AuthStore>().api.get(
      'me/chat-orders',
      query: {
        'role': 'driver',
        'limit': '30',
        if (before > 0) 'before_id': '$before',
      },
    );
    final rows = data is Map && data['data'] is List
        ? (data['data'] as List)
            .whereType<Map>()
            .map((item) => {
                  ...Map<String, dynamic>.from(item),
                  '_kind': 'chat',
                })
            .toList()
        : <Map<String, dynamic>>[];
    return (
      rows: rows,
      more: data is Map && data['has_more'] == true,
      cursor: rows.isEmpty ? before : (rows.last['order_id'] as int? ?? before),
    );
  }

  Future<({List<Map<String, dynamic>> rows, bool more, int cursor})>
      _fetchMarket(int before) async {
    final data = await context.read<AuthStore>().api.get(
      'orders',
      query: {
        'role': 'provider',
        'limit': '20',
        'all_accounts': '1',
        if (before > 0) 'before_id': '$before',
      },
    );
    final rows = data is Map && data['data'] is List
        ? (data['data'] as List)
            .whereType<Map>()
            .map((item) => {
                  ...Map<String, dynamic>.from(item),
                  '_kind': 'market',
                })
            .toList()
        : <Map<String, dynamic>>[];
    return (
      rows: rows,
      more: data is Map && data['has_more'] == true,
      cursor: rows.isEmpty ? before : (rows.last['order_id'] as int? ?? before),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchBroadcast() async {
    final data = await context.read<AuthStore>().api.get('broadcast/mine');
    final rows = data is Map && data['data'] is List
        ? (data['data'] as List).whereType<Map>()
        : const Iterable<Map>.empty();
    return rows
        .map((item) => Map<String, dynamic>.from(item))
        .where((job) => '${job['status']}' != 'ditahan')
        .map((job) {
      return <String, dynamic>{
        ...job,
        '_kind': 'broadcast',
        'order_id': job['job_id'],
        'code': job['code'] ?? 'DRV-${job['job_id']}',
        'driver_name': job['driver_name'] ?? '',
        'driver_price': job['price'],
        'currency_code': job['currency'] ?? 'IDR',
      };
    }).toList();
  }

  List<Map<String, dynamic>> _merge(
    List<Map<String, dynamic>> base,
    List<Map<String, dynamic>> extra,
  ) {
    final seen = <String>{
      for (final row in base) '${row['_kind']}:${row['order_id']}',
    };
    final merged = <Map<String, dynamic>>[...base];
    for (final row in extra) {
      if (seen.add('${row['_kind']}:${row['order_id']}')) {
        merged.add(row);
      }
    }
    merged.sort(
      (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
    );
    return merged;
  }

  void _loadSilently() {
    _load(silent: true, notify: false);
  }

  Future<void> _refresh() => _load(force: true, silent: true);

  Future<void> _retry() => _load(force: true);

  Future<void> _load({
    bool force = false,
    bool silent = false,
    bool notify = true,
  }) async {
    if (!force && _suppressReload) {
      _suppressReload = false;
      return;
    }
    if (mounted && !silent) setState(() => _loading = true);
    _chatCursor = 0;
    _marketCursor = 0;
    final rows = <Map<String, dynamic>>[];
    var failed = false;
    try {
      final page = await _fetchChat(0);
      rows.addAll(page.rows);
      _chatMore = page.more;
      _chatCursor = page.cursor;
    } catch (_) {
      failed = true;
      // Keep the previously loaded chat orders instead of wiping the list.
      rows.addAll(_orders.where((row) => '${row['_kind']}' == 'chat'));
      _chatMore = false;
    }
    try {
      final page = await _fetchMarket(0);
      rows.addAll(page.rows);
      _marketMore = page.more;
      _marketCursor = page.cursor;
    } catch (_) {
      failed = true;
      rows.addAll(_orders.where((row) => '${row['_kind']}' == 'market'));
      _marketMore = false;
    }
    try {
      rows.addAll(await _fetchBroadcast());
    } catch (_) {
      failed = true;
      rows.addAll(_orders.where((row) => '${row['_kind']}' == 'broadcast'));
    }
    rows.sort(
      (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
    );
    if (!mounted) return;
    setState(() {
      _orders = rows;
      _loading = false;
      _loadFailed = failed;
    });
    _syncBlink();
    if (failed && rows.isNotEmpty && notify && mounted) {
      showAppToast(
        context,
        UiText.t(context, 'Periksa koneksi lalu coba lagi.'),
      );
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !(_chatMore || _marketMore)) return;
    setState(() => _loadingMore = true);
    var merged = _orders;
    if (_chatMore) {
      try {
        final page = await _fetchChat(_chatCursor);
        merged = _merge(merged, page.rows);
        _chatMore = page.more;
        _chatCursor = page.cursor;
      } catch (_) {
        _chatMore = false;
      }
    }
    if (_marketMore) {
      try {
        final page = await _fetchMarket(_marketCursor);
        merged = _merge(merged, page.rows);
        _marketMore = page.more;
        _marketCursor = page.cursor;
      } catch (_) {
        _marketMore = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _orders = merged;
      _loadingMore = false;
    });
    _syncBlink();
  }

  Future<void> _loadRemainingForSearch() async {
    var guard = 0;
    // Search covers the whole history, not just the first loaded page.
    while (mounted &&
        _query.trim().isNotEmpty &&
        (_chatMore || _marketMore) &&
        !_loadingMore &&
        guard < 20) {
      await _loadMore();
      guard++;
    }
  }

  bool _matchesQuery(Map<String, dynamic> order, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : const <String, dynamic>{};
    final customer = order['customer'] is Map
        ? Map<String, dynamic>.from(order['customer'] as Map)
        : const <String, dynamic>{};
    final requester = order['requester'] is Map
        ? Map<String, dynamic>.from(order['requester'] as Map)
        : const <String, dynamic>{};
    final fields = <String>[
      '${order['code'] ?? ''}',
      '${order['requester_name'] ?? ''}',
      '${order['requester_handle'] ?? ''}',
      '${order['driver_name'] ?? ''}',
      '${customer['display_name'] ?? ''}',
      '${provider['display_name'] ?? ''}',
      '${requester['display_name'] ?? ''}',
      '${requester['handle'] ?? ''}',
    ];
    return fields.any((field) => field.toLowerCase().contains(q));
  }

  bool _matchesBusiness(Map<String, dynamic> order, int? accountId) {
    if (accountId == null) return true;
    return _orderBusinessId(order) == accountId;
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) return;
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted && _query.trim().isNotEmpty) {
        _loadRemainingForSearch();
      }
    });
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = 'all';
      _businessFilter = null;
    });
  }

  bool _isOngoing(Map<String, dynamic> order) {
    final status = '${order['status']}';
    if ('${order['_kind']}' == 'broadcast') {
      return !['selesai', 'batal', 'kedaluwarsa'].contains(status);
    }
    if ('${order['_kind']}' == 'market') {
      return !['completed', 'cancelled'].contains(status);
    }
    return !['selesai', 'dibatalkan'].contains(status);
  }

  bool _matchesFilter(Map<String, dynamic> order, String filter) {
    if (filter == 'all') return true;
    final status = '${order['status']}';
    if ('${order['_kind']}' == 'broadcast') {
      if (filter == 'new') return ['mencari', 'ditahan'].contains(status);
      if (filter == 'active') {
        return ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
            .contains(status);
      }
      if (filter == 'done') return status == 'selesai';
      if (filter == 'cancel') return ['batal', 'kedaluwarsa'].contains(status);
      return true;
    }
    if ('${order['_kind']}' == 'market') {
      if (filter == 'new') return status == 'pending';
      if (filter == 'active') {
        return ['accepted', 'in_progress', 'delivering'].contains(status);
      }
      if (filter == 'done') return status == 'completed';
      if (filter == 'cancel') return status == 'cancelled';
      return true;
    }
    if (filter == 'new') return status == 'terkirim' || status == 'ditawar';
    if (filter == 'active') {
      return status == 'disetujui' || status == 'batal_diminta';
    }
    if (filter == 'done') return status == 'selesai';
    if (filter == 'cancel') return status == 'dibatalkan';
    return true;
  }

  List<Map<String, dynamic>> get _visible => _orders
      .where((order) =>
          _matchesFilter(order, _filter) &&
          _matchesBusiness(order, _businessFilter) &&
          _matchesQuery(order, _query))
      .toList();

  int _countFor(String filter) => _orders
      .where((order) =>
          _matchesFilter(order, filter) &&
          _matchesBusiness(order, _businessFilter) &&
          _matchesQuery(order, _query))
      .length;

  String _statusLabel(String status) {
    const labels = {
      'mengirim': 'Mengirim',
      'terkirim': 'Terkirim',
      'ditawar': 'Ditawar',
      'disetujui': 'Disetujui',
      'batal_diminta': 'Minta batal',
      'dibatalkan': 'Dibatalkan',
      'selesai': 'Selesai',
    };
    return UiText.t(context, labels[status] ?? 'Order');
  }

  Widget _orderActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    Color? color,
    Color? backgroundColor,
  }) {
    final scheme = _Scheme(context);
    final fg = color ?? scheme.onSurface;
    final borderColor = backgroundColor != null && color != null
        ? color.withValues(alpha: 0.35)
        : scheme.outlineVariant;
    return SizedBox(
      height: 34,
      child: Button(
        onPressed: onPressed,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9),
          ),
          backgroundColor: WidgetStatePropertyAll(
            backgroundColor ?? scheme.cardSolid,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: borderColor),
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _actionsFor(Map<String, dynamic> order) {
    final scheme = _Scheme(context);
    final status = '${order['status']}';
    final widgets = <Widget>[];
    void icon(String action, IconData data, String label,
        {bool danger = false, bool primary = false}) {
      final color = danger
          ? scheme.error
          : (primary ? scheme.primary : scheme.onSurfaceVariant);
      widgets.add(_orderActionButton(
        icon: data,
        label: UiText.t(context, label),
        onPressed: () => _run(order, action),
        color: color,
        backgroundColor: primary
            ? scheme.primary.withValues(alpha: 0.10)
            : null,
      ));
    }

    final waiting =
        status == 'ditawar' && '${order['last_offer_by']}' == 'driver';
    if (status == 'terkirim' || status == 'ditawar') {
      if (order['requester_price'] != null) {
        icon('accept', FluentIcons.check_mark, 'Setuju', primary: true);
      }
      if (!waiting) {
        icon('offer', FluentIcons.money, 'Tawar');
      }
      icon('cancel', FluentIcons.cancel, 'Batal', danger: true);
    } else if (status == 'disetujui') {
      icon('finish', FluentIcons.flag, 'Selesai', primary: true);
      icon('cancel', FluentIcons.cancel, 'Batal', danger: true);
    }
    final paid = '${order['payment_status'] ?? 'unpaid'}' == 'paid' ||
        '${order['payment_record_status'] ?? ''}' == 'paid';
    final pendingPay = '${order['payment_record_status'] ?? ''}' == 'pending';
    if (!paid && !pendingPay && ['disetujui', 'selesai'].contains(status)) {
      final darkCash = FluentTheme.of(context).brightness == Brightness.dark;
      final cashColor =
          darkCash ? context.sekitar.success : context.sekitar.successText;
      widgets.add(_orderActionButton(
        icon: FluentIcons.money,
        label: UiText.t(context, 'Lunas tunai'),
        onPressed: () => _run(order, 'mark-paid'),
        color: cashColor,
        backgroundColor:
            context.sekitar.success.withValues(alpha: darkCash ? 0.22 : 0.12),
      ));
    }
    return widgets;
  }

  Future<void> _run(Map<String, dynamic> order, String action) async {
    final id = order['order_id'];
    if (id is! int) return;
    if (action == 'map' && '${order['status']}' == 'disetujui') {
      await _openDirections(order);
      return;
    }
    if (action == 'map') {
      final driverId = order['driver_account_id'];
      if (driverId is int) {
        Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => OrderTrackScreen(
              order: order,
              driverAccountId: driverId,
              driverName: '${order['driver_name'] ?? ''}',
            ),
          ),
        );
      }
      return;
    }
    if (action == 'rating') {
      final rating = order['rating'] as int?;
      await showAppDialog<void>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rating')),
          content: Text(
            rating == null
                ? UiText.t(dialogContext, 'Belum ada penilaian')
                : '${'★' * rating}${'☆' * (5 - rating)}\n'
                    '${order['rating_body'] ?? ''}',
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ],
        ),
      );
      return;
    }
    String path = '';
    Map<String, dynamic>? body;
    if (action == 'offer') {
      final result = await showPriceOfferDialog(
        context,
        title: UiText.t(context, 'Tawar harga'),
        initial: currentOrderPrice(order),
        reference: order['requester_price'] as num?,
        currency: '${order['currency'] ?? 'IDR'}',
        allowLock: true,
      );
      if (result == null || result.price == null || result.price! <= 0) return;
      path = 'chat-orders/$id/offer';
      body = {'price': result.price, 'lock_price': result.lock};
    } else if (action == 'cancel') {
      final reason = await showCancelReasonDialog(context, driver: true);
      if (reason == null || reason.isEmpty) return;
      path = 'chat-orders/$id/cancel';
      body = {'reason': reason};
    } else if (action == 'mark-paid') {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Tandai lunas tunai?')),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Tidak')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      if (ok != true) return;
      path = 'chat-orders/$id/payment';
      body = {'status': 'paid'};
    } else {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Lanjutkan?')),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      if (ok != true) return;
      path = 'chat-orders/$id/$action';
    }
    try {
      final response = await context.read<AuthStore>().api.post(
            path,
            body,
            order['driver_account_id'] is int
                ? '${order['driver_account_id']}'
                : null,
          );
      final updated = response['order'] is Map
          ? <String, dynamic>{
              ...Map<String, dynamic>.from(response['order'] as Map),
              '_kind': 'chat',
            }
          : null;
      if (mounted && updated != null) {
        setState(() {
          _orders = _orders
              .map((row) => '${row['_kind']}' == 'chat' &&
                      row['order_id'] == updated['order_id']
                  ? {...row, ...updated}
                  : row)
              .toList();
        });
        _suppressReload = true;
        chatOrdersRefreshTick.value++;
      } else {
        await _load();
        chatOrdersRefreshTick.value++;
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openChat(Map<String, dynamic> order) async {
    final id = order['conversation_id'];
    if (id is! int) return;
    try {
      final driverAccountId = order['driver_account_id'];
      final data = await context.read<AuthStore>().api.get(
            'conversations/$id',
            accountId: driverAccountId is int ? '$driverAccountId' : null,
          );
      final conversation = data is Map && data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
          : null;
      if (conversation != null && mounted) {
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => ChatRoomScreen(conversation: conversation),
          ),
        );
        if (mounted) _load();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _filterChips() {
    String label(String key, String text) {
      final count = _countFor(key);
      return count > 0 ? '$text $count' : text;
    }

    return FloatingFilterBar(
      items: {
        'all': label('all', UiText.t(context, 'Semua')),
        'new': label('new', UiText.t(context, 'Baru')),
        'active': label('active', UiText.t(context, 'Aktif')),
        'done': label('done', UiText.t(context, 'Selesai')),
        'cancel': label('cancel', UiText.t(context, 'Batal')),
      },
      selected: _filter,
      elevated: _filterElevated,
      fontSize: 12,
      compact: true,
      onChanged: (value) => setState(() => _filter = value),
    );
  }

  Widget _floatingFilters() {
    return Positioned(
      top: 50,
      left: 12,
      right: 12,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _businessMaxWidth),
          child: _filterChips(),
        ),
      ),
    );
  }

  double _topInset(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final extra = ((scale - 1).clamp(0.0, 1.5)) * 28.0;
    return 96.0 + extra;
  }

  Widget _searchActionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool active = false,
  }) {
    final scheme = _Scheme(context);
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Button(
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              active
                  ? scheme.primary.withValues(alpha: 0.14)
                  : scheme.cardSolid,
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
                side: BorderSide(
                  color: active
                      ? scheme.primary.withValues(alpha: 0.35)
                      : scheme.outlineVariant,
                ),
              ),
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _searchRow(BuildContext context) {
    final businesses = _businessAccounts(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: AppSearchField(
              controller: _searchController,
              hint: UiText.t(context, 'Cari kode order atau nama…'),
              showClear: _query.isNotEmpty,
              onClear: () => _onSearchChanged(''),
              onChanged: _onSearchChanged,
            ),
          ),
          const SizedBox(width: 6),
          _searchActionButton(
            tooltip: UiText.t(context, 'Muat ulang'),
            icon: FluentIcons.refresh,
            onPressed: _refresh,
          ),
          if (businesses.length > 1) ...[
            const SizedBox(width: 6),
            _searchActionButton(
              tooltip: UiText.t(context, 'Filter bisnis'),
              icon: _businessFilter == null
                  ? FluentIcons.shop
                  : FluentIcons.filter,
              active: _businessFilter != null,
              onPressed: () async {
                final value = await _showActionMenu<int>(context, [
                  (
                    value: 0,
                    child: Row(
                      children: [
                        Icon(
                          _businessFilter == null
                              ? FluentIcons.check_mark
                              : FluentIcons.shop,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(UiText.t(context, 'Semua bisnis')),
                      ],
                    ),
                  ),
                  for (final account in businesses)
                    (
                      value: account['account_id'] as int,
                      child: Row(
                        children: [
                          Icon(
                            _businessFilter == account['account_id']
                                ? FluentIcons.check_mark
                                : FluentIcons.shop,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${account['display_name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ]);
                if (value != null) {
                  setState(() => _businessFilter = value == 0 ? null : value);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _stateMessage(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    IconData actionIcon = FluentIcons.refresh,
    VoidCallback? onAction,
  }) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          decoration: BoxDecoration(
            color: scheme.cardSolid,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.12),
                    scheme.cardSolid,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 21, color: scheme.primary),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 34,
                  child: FilledButton(
                    onPressed: onAction,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 14),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(actionIcon, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          actionLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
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
        ),
      ),
    );
  }

  Widget _stateView(BuildContext context, Widget message) {
    final scheme = _Scheme(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: _businessMaxWidth),
              child: SizedBox.expand(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: _topInset(context),
                    bottom: 88 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  children: [
                    _searchRow(context),
                    if (widget.header != null) widget.header!,
                    const SizedBox(height: 48),
                    Center(child: message),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _topInset(context),
          child: IgnorePointer(
            child: Container(color: scheme.surface.withValues(alpha: 0.30)),
          ),
        ),
        _floatingFilters(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: ProgressRing());
    final scheme = _Scheme(context);
    final rows = _visible;
    final hasFilters = _query.trim().isNotEmpty ||
        _businessFilter != null ||
        _filter != 'all';
    if (_orders.isEmpty && _loadFailed) {
      return _stateView(
        context,
        _stateMessage(
          context,
          icon: FluentIcons.cloud_not_synced,
          title: UiText.t(context, 'Gagal memuat pesanan'),
          subtitle: UiText.t(context, 'Periksa koneksi lalu coba lagi.'),
          actionLabel: UiText.t(context, 'Coba lagi'),
          onAction: _retry,
        ),
      );
    }
    if (rows.isEmpty) {
      if (hasFilters) {
        return _stateView(
          context,
          _stateMessage(
            context,
            icon: FluentIcons.search,
            title: UiText.t(context, 'Tidak ada pesanan yang cocok'),
            subtitle: UiText.t(context, 'Ubah kata kunci atau hapus filter.'),
            actionLabel: UiText.t(context, 'Hapus filter'),
            actionIcon: FluentIcons.remove_filter,
            onAction: _clearFilters,
          ),
        );
      }
      return _stateView(
        context,
        _stateMessage(
          context,
          icon: FluentIcons.receipt_check,
          title: UiText.t(context, 'Belum ada pesanan'),
          subtitle: UiText.t(context, 'Pesanan baru akan muncul di sini.'),
        ),
      );
    }
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final order in rows) {
      final label = _dayLabel('${order['created_at']}');
      groups.putIfAbsent(label, () => []).add(order);
    }
    Widget orderCard(Map<String, dynamic> order) {
      final isMarket = '${order['_kind']}' == 'market';
      final isBroadcast = '${order['_kind']}' == 'broadcast';
      return AnimatedBuilder(
        animation: _blink,
        builder: (context, child) {
          final isActive = _isOngoing(order);
          final glow = isActive ? 0.10 + 0.10 * _blink.value : 0.0;
          return Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isActive
                  ? Color.alphaBlend(
                      scheme.primary.withValues(alpha: glow),
                      scheme.cardSolid,
                    )
                  : scheme.cardSolid,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isActive
                    ? scheme.primary.withValues(alpha: 0.35)
                    : scheme.outlineVariant,
              ),
            ),
            child: child,
          );
        },
        child: isBroadcast
            ? _broadcastTile(context, order, scheme)
            : isMarket
                ? _marketTile(context, order, scheme)
                : _orderTile(context, order, scheme),
      );
    }

    final showFooter = _chatMore || _marketMore || _loadingMore;
    final children = <Widget>[
      _searchRow(context),
      if (widget.header != null) widget.header!,
    ];
    for (final group in groups.entries) {
      if (group.key.isNotEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: _dayHeader(context, group.key, scheme),
        ));
      }
      children.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final screen = MediaQuery.sizeOf(context);
            final twoCol = constraints.maxWidth >= 640 &&
                (constraints.maxWidth > screen.height ||
                    constraints.maxWidth >= 780);
            const gap = 8.0;
            final orders = group.value;
            if (!twoCol) {
              return Column(
                children: [
                  for (var i = 0; i < orders.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: i < orders.length - 1 ? gap : 0,
                      ),
                      child: orderCard(orders[i]),
                    ),
                ],
              );
            }
            final width = (constraints.maxWidth - gap) / 2;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final order in orders)
                  SizedBox(width: width, child: orderCard(order)),
              ],
            );
          },
        ),
      ));
    }
    if (showFooter) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: _loadingMore
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: ProgressRing(strokeWidth: 2),
                )
              : SizedBox(
                  height: 34,
                  child: Button(
                    onPressed: _loadMore,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 14),
                      ),
                    ),
                    child: Text(UiText.t(context, 'Muat lagi')),
                  ),
                ),
        ),
      ));
    }
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: _businessMaxWidth),
              child: SizedBox.expand(
                child: ListView(
                  controller: _scroll,
                  padding: EdgeInsets.only(
                    top: _topInset(context),
                    bottom: 88 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  children: children,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _topInset(context),
          child: IgnorePointer(
            child: Container(color: scheme.surface.withValues(alpha: 0.30)),
          ),
        ),
        _floatingFilters(),
      ],
    );
  }

  Widget _broadcastTile(
    BuildContext context,
    Map<String, dynamic> job,
    _Scheme scheme,
  ) {
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final status = '${job['status']}';
    final requester = job['requester'] is Map
        ? Map<String, dynamic>.from(job['requester'] as Map)
        : <String, dynamic>{};
    final statusLabel = broadcastStatusLabel(context, job);
    final rating = job['rating'] as int?;
    final active = ['ditugaskan', 'menuju_pickup', 'diambil', 'mengantar']
        .contains(status);
    final cancelled = ['batal', 'kedaluwarsa'].contains(status);
    final paid = '${job['payment_status'] ?? 'unpaid'}' == 'paid';
    final pendingTransfer =
        '${job['payment_record_status'] ?? ''}' == 'pending';
    final cashMarkable = !paid && !pendingTransfer;
    final darkCash = dark;
    final cashColor =
        darkCash ? context.sekitar.success : context.sekitar.successText;
    final cashBg = context.sekitar.success
        .withValues(alpha: darkCash ? 0.22 : 0.12);
    final statusColor = switch (status) {
      'selesai' => dark ? context.sekitar.success : context.sekitar.success,
      'dibatalkan' || 'kedaluwarsa' => scheme.error,
      'ditugaskan' || 'menuju_pickup' || 'diambil' || 'mengantar' =>
        scheme.primary,
      'ditahan' => dark ? context.sekitar.warning : context.sekitar.warning,
      _ => scheme.onSurfaceVariant,
    };
    final distanceKm =
        ((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
    final minutes = ((job['duration_s'] as num? ?? 0) / 60).round();
    final time = chatMessageTime(job['created_at']);
    final requesterName =
        '${requester['display_name'] ?? UiText.t(context, 'Pemesan')}'.trim();
    final requesterHandle = '${requester['handle'] ?? ''}'.trim();
    final requesterAccount = <String, dynamic>{
      'account_id': requester['account_id'],
      'display_name': requesterName,
      'handle': requesterHandle,
      'type_code': requester['type_code'] ?? 'personal',
      'avatar_media_id': requester['avatar_media_id'],
    };
    final businessAccount = _businessAccountMap(
      context,
      accountId: job['driver_account_id'],
      fallback: {
        'display_name': job['driver_name'] ?? '',
      },
    );
    final businessLabel = '${businessAccount['display_name'] ?? ''}'.trim();
    final meta = [
      if (distanceKm != '0.0') '$distanceKm km',
      if (minutes > 0) '$minutes ${UiText.t(context, 'mnt')}',
      if (time.isNotEmpty) time,
    ].join(' · ');
    final paymentBadge = _paymentBadge(context, job, scheme);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _orderHeader(
            context,
            avatar: AccountTypeAvatar(
              account: requesterAccount,
              radius: 18,
              showStatusDot: false,
              token: context.read<AuthStore>().api.accessToken,
            ),
            title: requesterName,
            subtitle: requesterHandle.isNotEmpty ? '@$requesterHandle' : '',
            price: formatMoney('${job['currency']}', job['price'] as num?),
            priceColor: cancelled ? scheme.error : scheme.primary,
            strike: cancelled,
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 44),
            child: Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _tagChip(
                  label: statusLabel,
                  color: statusColor,
                  fontSize: 11,
                ),
                if (businessLabel.isNotEmpty)
                  _tagChip(
                    label: '${UiText.t(context, 'Bisnis')}: $businessLabel',
                    color: scheme.onSurfaceVariant,
                    icon: FluentIcons.shop,
                    fontSize: 11,
                  ),
                if (status == 'selesai')
                  _tagChip(
                    label: (rating ?? 0) > 0
                        ? '$rating'
                        : UiText.t(context, 'Belum dinilai'),
                    color: scheme.onSurfaceVariant,
                    icon: FluentIcons.favorite_star,
                    fontSize: 11,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 44),
            child: _orderMetaRow(
              context,
              meta: meta,
              trailing: paymentBadge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!cancelled)
                  _orderActionButton(
                    icon: FluentIcons.map_directions,
                    label: UiText.t(context, 'Rute'),
                    onPressed: () => _openBroadcastDirections(job),
                  ),
                _orderActionButton(
                  icon: FluentIcons.chat,
                  label: UiText.t(context, 'Chat'),
                  onPressed: () => _openBroadcastChat(job),
                ),
                if (active)
                  _orderActionButton(
                    icon: FluentIcons.flag,
                    label: UiText.t(context, 'Selesai'),
                    onPressed: () => _broadcastStatus(job, 'done'),
                    color: scheme.primary,
                    backgroundColor: scheme.primary.withValues(alpha: 0.10),
                  ),
                if (active)
                  _orderActionButton(
                    icon: FluentIcons.cancel,
                    label: UiText.t(context, 'Batal'),
                    onPressed: () => _broadcastCancel(job),
                    color: scheme.error,
                  ),
                if (cashMarkable)
                  _orderActionButton(
                    icon: FluentIcons.money,
                    label: UiText.t(context, 'Lunas tunai'),
                    onPressed: () => _broadcastMarkPaid(job),
                    color: cashColor,
                    backgroundColor: cashBg,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Future<void> _broadcastMarkPaid(Map<String, dynamic> job) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Tandai lunas tunai?')),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tidak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${job['job_id']}/payment',
            {'status': 'paid'},
          );
      chatOrdersRefreshTick.value++;
      _load(force: true, silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _broadcastStatus(
    Map<String, dynamic> job,
    String action,
  ) async {
    if (action == 'done') {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Selesaikan order?')),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Tidak')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${job['job_id']}/status',
            {'action': action},
          );
      chatOrdersRefreshTick.value++;
      _load(force: true, silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _broadcastCancel(Map<String, dynamic> job) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Batalkan order?')),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tidak')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<AuthStore>().api.post(
            'broadcast/${job['job_id']}/cancel',
          );
      chatOrdersRefreshTick.value++;
      _load(force: true, silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBroadcastChat(Map<String, dynamic> job) async {
    final requester = job['requester'] is Map
        ? Map<String, dynamic>.from(job['requester'] as Map)
        : <String, dynamic>{};
    final requesterAccountId = requester['account_id'];
    if (requesterAccountId is! int) return;
    try {
      final accountId = job['driver_account_id'];
      final data = await context.read<AuthStore>().api.post(
            'conversations',
            {'type': 'direct', 'account_id': requesterAccountId},
            accountId is int ? '$accountId' : null,
          );
      final rawConversation = data['conversation'];
      final conversation = rawConversation is Map
          ? Map<String, dynamic>.from(rawConversation)
          : null;
      if (conversation == null || !mounted) return;
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(conversation: conversation),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBroadcastDirections(Map<String, dynamic> job) async {
    final pickupLat = (job['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (job['pickup_lng'] as num?)?.toDouble();
    final dropLat = (job['drop_lat'] as num?)?.toDouble();
    final dropLng = (job['drop_lng'] as num?)?.toDouble();
    if (pickupLat == null || pickupLng == null) return;
    final status0 = '${job['status']}';
    final driverId0 = job['driver_account_id'];
    if (['selesai', 'batal', 'kedaluwarsa'].contains(status0) &&
        driverId0 is int) {
      // Finished jobs open the read-only tracking map, like chat orders.
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => OrderTrackScreen(
            order: {
              'vehicle': job['vehicle'],
              'start': {
                'lat': pickupLat,
                'lng': pickupLng,
                'label': job['pickup_label'],
              },
              'end': {
                'lat': dropLat,
                'lng': dropLng,
                'label': job['drop_label'],
              },
            },
            driverAccountId: driverId0,
            driverName:
                '${(job['driver'] is Map ? (job['driver'] as Map)['display_name'] : null) ?? job['driver_name'] ?? ''}',
          ),
        ),
      );
      if (mounted) _load(force: true, silent: true);
      return;
    }
    final pickup = DirectionTarget(
      name: '${job['pickup_label'] ?? UiText.t(context, 'Titik jemput')}',
      lat: pickupLat,
      lng: pickupLng,
      ref: 'broadcast_${job['job_id']}',
    );
    final dropOff = dropLat != null && dropLng != null
        ? DirectionTarget(
            name: '${job['drop_label'] ?? UiText.t(context, 'Tujuan')}',
            lat: dropLat,
            lng: dropLng,
            ref: 'broadcast_${job['job_id']}',
          )
        : null;
    final status = '${job['status']}';
    final delivering = ['diambil', 'mengantar'].contains(status);
    final target = delivering && dropOff != null ? dropOff : pickup;
    final next = delivering ? null : dropOff;
    final id = job['job_id'];
    Future<void> setStatus(String action) async {
      if (id is! int) return;
      try {
        await context.read<AuthStore>().api.post(
              'broadcast/$id/status',
              {'action': action},
            );
        chatOrdersRefreshTick.value++;
      } catch (_) {}
    }

    DirectionService.instance.start(target);
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(
          target: target,
          nextTarget: next,
          onPickupStarted: () async {
            if (status == 'ditugaskan') await setStatus('to_pickup');
          },
          onDeliveryStarted: () async {
            if (status == 'ditugaskan') await setStatus('to_pickup');
            if (status == 'ditugaskan' || status == 'menuju_pickup') {
              await setStatus('picked');
            }
            if (status != 'mengantar') await setStatus('delivering');
          },
        ),
      ),
    );
    if (mounted) _load(force: true, silent: true);
  }

  Future<void> _openDirections(Map<String, dynamic> order) async {
    final start = order['start'];
    final end = order['end'];
    final delivering = '${order['trip_phase'] ?? ''}' == 'delivering';
    if (start is! Map) return;
    final pickup = DirectionTarget(
      name: '${start['label'] ?? UiText.t(context, 'Titik awal')}',
      lat: (start['lat'] as num).toDouble(),
      lng: (start['lng'] as num).toDouble(),
      ref: 'chat_order_${order['order_id']}',
    );
    final dropOff = end is Map
        ? DirectionTarget(
            name: '${end['label'] ?? UiText.t(context, 'Tujuan')}',
            lat: (end['lat'] as num).toDouble(),
            lng: (end['lng'] as num).toDouble(),
            ref: 'chat_order_${order['order_id']}',
          )
        : null;
    // Once the driver is delivering, navigate straight to the destination.
    final target = delivering && dropOff != null ? dropOff : pickup;
    final next = delivering ? null : dropOff;
    final previous = DirectionService.instance.active;
    // Same destination (within ~1 m): reuse the active route, no confirmation.
    final sameTarget = previous != null &&
        (previous.lat - target.lat).abs() < 0.00001 &&
        (previous.lng - target.lng).abs() < 0.00001;
    if (previous != null &&
        DirectionService.instance.navigating &&
        !sameTarget) {
      final replace = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
      DirectionService.instance.stop();
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(
          target: target,
          nextTarget: next,
          onPickupStarted: () => _updatePhase(order, 'pickup'),
          onDeliveryStarted: () => _updatePhase(order, 'delivering'),
        ),
      ),
    );
  }

  Future<void> _updatePhase(Map<String, dynamic> order, String phase) async {
    final id = order['order_id'];
    if (id is! int) return;
    if ('${order['trip_phase'] ?? ''}' == phase) return;
    try {
      final response = await context.read<AuthStore>().api.post(
            'chat-orders/$id/phase',
            {'phase': phase},
            order['driver_account_id'] is int
                ? '${order['driver_account_id']}'
                : null,
          );
      final updated = response['order'] is Map
          ? <String, dynamic>{
              ...Map<String, dynamic>.from(response['order'] as Map),
              '_kind': 'chat',
            }
          : <String, dynamic>{'trip_phase': phase};
      order['trip_phase'] = phase;
      if (!mounted) return;
      setState(() {
        _orders = _orders
            .map((row) => '${row['_kind']}' == 'chat' && row['order_id'] == id
                ? {...row, ...updated}
                : row)
            .toList();
      });
    } catch (_) {}
  }

  Future<void> _openMarket(Map<String, dynamic> order) async {
    final id = order['order_id'];
    if (id is! int) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: id, initial: order),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openMarketChat(Map<String, dynamic> order) async {
    final customer = order['customer'];
    if (customer is! Map || customer['user_id'] is! int) return;
    final provider = order['provider'];
    final providerId = provider is Map
        ? provider['account_id']
        : order['provider_account_id'];
    try {
      final data = await context.read<AuthStore>().api.post(
            'conversations',
            {'type': 'direct', 'user_id': customer['user_id']},
            providerId is int ? '$providerId' : null,
          );
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openMarketRoute(Map<String, dynamic> order) async {
    Map<String, dynamic>? point;
    final delivery = order['delivery'];
    if (delivery is Map &&
        delivery['lat'] is num &&
        delivery['lng'] is num) {
      point = Map<String, dynamic>.from(delivery);
    } else {
      final location = order['customer_location'];
      if (location is Map &&
          location['lat'] is num &&
          location['lng'] is num) {
        point = Map<String, dynamic>.from(location);
      }
    }
    if (point == null) {
      if (mounted) {
        showErrorSnack(
          context,
          UiText.t(context, 'Lokasi pemesan belum tersedia.'),
        );
      }
      return;
    }
    final customer = order['customer'];
    final customerName = customer is Map
        ? '${customer['display_name'] ?? UiText.t(context, 'Pemesan')}'
        : UiText.t(context, 'Pemesan');
    final target = DirectionTarget(
      name: customerName,
      lat: (point['lat'] as num).toDouble(),
      lng: (point['lng'] as num).toDouble(),
      ref: 'market_${order['order_id']}',
    );
    final previous = DirectionService.instance.active;
    final sameTarget = previous != null &&
        (previous.lat - target.lat).abs() < 0.00001 &&
        (previous.lng - target.lng).abs() < 0.00001;
    if (previous != null &&
        DirectionService.instance.navigating &&
        !sameTarget) {
      final replace = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
      DirectionService.instance.stop();
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
    );
  }

  Color _marketStatusColor(String status, {required bool dark}) {
    return switch (status) {
      'pending' => dark ? context.sekitar.warning : context.sekitar.warning,
      'accepted' => dark ? context.sekitar.info : context.sekitar.info,
      'in_progress' || 'delivering' =>
        dark ? context.sekitar.accent : context.sekitar.accent,
      'completed' => dark ? context.sekitar.success : context.sekitar.successText,
      'cancelled' => dark ? context.sekitar.danger : context.sekitar.danger,
      _ => dark ? context.sekitar.muted : context.sekitar.muted,
    };
  }

  Widget? _marketPaymentBadge(
    BuildContext context,
    Map<String, dynamic> order, {
    required bool cancelled,
  }) {
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final recordStatus = '${order['payment_record_status'] ?? ''}';
    final channel = '${order['payment_channel'] ?? ''}'.trim();
    final paid = paymentStatus == 'paid' || recordStatus == 'paid';
    final failed = paymentStatus == 'failed' || recordStatus == 'failed';
    final pending = !paid && !failed && recordStatus == 'pending';
    if (cancelled && !paid) return null;
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final methodLabel = order['payment_method'] == 'cash'
        ? UiText.t(context, 'Tunai')
        : UiText.t(context, 'Transfer');
    final channelLabel =
        channel.isNotEmpty ? _paymentChannelName(channel) : methodLabel;
    final String label;
    final Color color;
    if (failed) {
      label = '${UiText.t(context, 'Gagal')} · $channelLabel';
      color = dark ? context.sekitar.danger : context.sekitar.danger;
    } else if (paid) {
      label = '${UiText.t(context, 'Lunas')} · $channelLabel';
      color = dark ? context.sekitar.success : context.sekitar.successText;
    } else if (pending) {
      label = '${UiText.t(context, 'Menunggu')} · $channelLabel';
      color = dark ? context.sekitar.warning : context.sekitar.warning;
    } else {
      label = '${UiText.t(context, 'Belum dibayar')} · $methodLabel';
      color = dark ? context.sekitar.warning : context.sekitar.warning;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            paid
                ? FluentIcons.check_mark
                : failed
                    ? FluentIcons.error
                    : FluentIcons.money,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderHeader(
    BuildContext context, {
    required Widget avatar,
    required String title,
    required String subtitle,
    required String price,
    required Color priceColor,
    bool strike = false,
    Widget? priceWidget,
  }) {
    final scheme = _Scheme(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        avatar,
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (priceWidget != null)
          priceWidget
        else
          Text(
            price,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: priceColor,
              decoration: strike ? TextDecoration.lineThrough : null,
              decorationColor: priceColor,
              decorationThickness: 2.5,
            ),
          ),
      ],
    );
  }

  Widget _orderMetaRow(
    BuildContext context, {
    required String meta,
    Widget? trailing,
    Widget? extra,
  }) {
    final scheme = _Scheme(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        if (extra != null)
          Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: extra),
        if (trailing != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6),
            child: trailing,
          ),
      ],
    );
  }

  Widget _marketTile(
    BuildContext context,
    Map<String, dynamic> order,
    _Scheme scheme,
  ) {
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final status = '${order['status']}';
    final cancelled = status == 'cancelled';
    final isPos = order['is_pos'] == true ||
        '${order['notes'] ?? ''}'.contains('[POS#');
    final statusColor = _marketStatusColor(status, dark: dark);
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : const <String, dynamic>{};
    final customer = order['customer'] is Map
        ? Map<String, dynamic>.from(order['customer'] as Map)
        : const <String, dynamic>{};
    final type = '${order['type'] ?? ''}';
    final total = (order['total'] as num? ?? 0).toDouble();
    final code = '${order['code'] ?? ''}';
    final customerName = '${customer['display_name'] ?? ''}'.trim();
    final customerHandle = '${customer['handle'] ?? ''}'.trim();
    final customerAccount = <String, dynamic>{
      ...customer,
      'type_code': customer['type_code'] ?? 'personal',
      'display_name': customerName,
      'handle': customerHandle,
    };
    final business = _businessAccountMap(
      context,
      accountId: provider['account_id'] ?? order['provider_account_id'],
      fallback: provider,
    );
    final businessName = '${business['display_name'] ?? ''}'.trim();
    final rating = order['rating'] as int?;
    final time = chatMessageTime(order['created_at']);
    final meta = [
      if (code.isNotEmpty) code,
      if (time.isNotEmpty) time,
    ].join(' · ');
    final paymentBadge =
        _marketPaymentBadge(context, order, cancelled: cancelled);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openMarket(order),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _orderHeader(
              context,
              avatar: AccountTypeAvatar(
                account: customerAccount,
                radius: 18,
                showStatusDot: false,
                token: context.read<AuthStore>().api.accessToken,
              ),
              title: customerName.isNotEmpty
                  ? customerName
                  : (businessName.isNotEmpty ? businessName : code),
              subtitle: customerHandle.isNotEmpty
                  ? '@$customerHandle'
                  : orderTypeLabel(type),
              price: formatMoney('${order['currency'] ?? 'IDR'}', total),
              priceColor: cancelled ? scheme.error : scheme.primary,
              strike: cancelled,
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 44),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _tagChip(
                    label: orderStatusLabel(status),
                    color: statusColor,
                    fontSize: 11,
                  ),
                  if (businessName.isNotEmpty)
                    _tagChip(
                      label: '${UiText.t(context, 'Bisnis')}: $businessName',
                      color: scheme.onSurfaceVariant,
                      icon: FluentIcons.shop,
                      fontSize: 11,
                    ),
                  if (status == 'completed')
                    _tagChip(
                      label: (rating ?? 0) > 0
                          ? '$rating'
                          : UiText.t(context, 'Belum dinilai'),
                      color: scheme.onSurfaceVariant,
                      icon: FluentIcons.favorite_star,
                      fontSize: 11,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 44),
              child: _orderMetaRow(
                context,
                meta: meta,
                trailing: paymentBadge,
              ),
            ),
            if (!isPos)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    if (!cancelled)
                      _orderActionButton(
                        icon: FluentIcons.map_directions,
                        label: UiText.t(context, 'Rute'),
                        onPressed: () => _openMarketRoute(order),
                      ),
                    _orderActionButton(
                      icon: FluentIcons.chat,
                      label: UiText.t(context, 'Chat'),
                      onPressed: () => _openMarketChat(order),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _dayLabel(String iso) {
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    if (day == today) return UiText.t(context, 'Hari ini');
    if (day == today.subtract(const Duration(days: 1))) {
      return UiText.t(context, 'Kemarin');
    }
    return chatDateLabel(iso);
  }

  Widget _dayHeader(
    BuildContext context,
    String label,
    _Scheme scheme,
  ) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.1),
              scheme.cardSolid,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            FluentIcons.calendar,
            size: 12,
            color: scheme.primary,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String _paymentChannelName(String code) {
    switch (code.toUpperCase()) {
      case 'BC':
        return 'BCA VA';
      case 'OV':
        return 'OVO';
      case 'DA':
        return 'DANA';
      case 'SP':
        return 'ShopeePay';
      case 'LA':
        return 'LinkAja';
      case 'NQ':
        return 'Nobu QRIS';
      default:
        return code;
    }
  }

  Widget? _paymentBadge(
      BuildContext context, Map<String, dynamic> order, _Scheme scheme) {
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final recordStatus = '${order['payment_record_status'] ?? ''}';
    final channel = '${order['payment_channel'] ?? ''}'.trim();
    final orderStatus = '${order['status'] ?? ''}';
    final paid = paymentStatus == 'paid' || recordStatus == 'paid';
    final failed = paymentStatus == 'failed' || recordStatus == 'failed';
    final pending = !paid && !failed && recordStatus == 'pending';
    if (channel.isEmpty && !paid && !failed && orderStatus != 'selesai') {
      return null;
    }
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final String label;
    final Color color;
    final Color? background;
    if (failed) {
      label = '${UiText.t(context, 'Gagal')}${channel.isNotEmpty ? ' · ${_paymentChannelName(channel)}' : ''}';
      color = dark ? context.sekitar.danger : context.sekitar.danger;
      background = color.withValues(alpha: dark ? 0.20 : 0.12);
    } else if (paid) {
      final method = channel.isNotEmpty
          ? _paymentChannelName(channel)
          : UiText.t(context, 'Tunai');
      label = '${UiText.t(context, 'Lunas')} · $method';
      color = dark ? context.sekitar.success : context.sekitar.successText;
      background = color.withValues(alpha: dark ? 0.20 : 0.12);
    } else if (pending) {
      label =
          '${UiText.t(context, 'Menunggu')} · ${_paymentChannelName(channel)}';
      color = dark ? context.sekitar.warning : context.sekitar.warning;
      background = color.withValues(alpha: dark ? 0.20 : 0.12);
    } else {
      label = orderStatus == 'selesai'
          ? UiText.t(context, 'Tunai')
          : UiText.t(context, 'Belum dibayar');
      color = scheme.onSurfaceVariant;
      background = scheme.surfaceContainerHighest;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              paid
                  ? FluentIcons.check_mark
                  : failed
                      ? FluentIcons.error
                      : FluentIcons.money,
              size: 13,
              color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _orderTile(
    BuildContext context,
    Map<String, dynamic> order,
    _Scheme scheme,
  ) {
    final rating = order['rating'] as int?;
    final status = '${order['status']}';
    final price = currentOrderPrice(order);
    final cancelled = status == 'dibatalkan';
    final waiting =
        status == 'ditawar' && '${order['last_offer_by']}' == 'driver';
    final phase = '${order['trip_phase'] ?? ''}';
    final cancelledBy = '${order['cancelled_by'] ?? ''}';
    final displayStatus = status == 'dibatalkan'
        ? cancelledBy == 'driver'
            ? UiText.t(context, 'Ditolak driver')
            : cancelledBy == 'system'
                ? UiText.t(context, 'Kedaluwarsa')
                : cancelledBy == 'requester'
                    ? UiText.t(context, 'Dibatalkan pemesan')
                    : _statusLabel(status)
        : status != 'disetujui'
            ? _statusLabel(status)
            : phase == 'delivering'
                ? UiText.t(context, 'Sedang diantar')
                : phase == 'pickup'
                    ? UiText.t(context, 'Sedang dijemput')
                    : _statusLabel(status);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final amber = dark ? context.sekitar.warning : context.sekitar.warning;
    final statusColor = switch (status) {
      'selesai' =>
        dark ? context.sekitar.success : context.sekitar.success,
      'dibatalkan' || 'batal_diminta' => scheme.error,
      'disetujui' => scheme.primary,
      'ditawar' => amber,
      _ => scheme.onSurfaceVariant,
    };
    final paymentBadge = _paymentBadge(context, order, scheme);
    final requesterName =
        '${order['requester_name'] ?? UiText.t(context, 'Pemesan')}'.trim();
    final requesterHandle = '${order['requester_handle'] ?? ''}'.trim();
    final requesterAccount = <String, dynamic>{
      'account_id': order['requester_account_id'],
      'display_name': requesterName,
      'handle': requesterHandle,
      'type_code': order['requester_type'] ?? 'personal',
      'avatar_media_id': order['requester_avatar_media_id'],
      'is_active': order['requester_active'],
      'is_online': order['requester_online'],
    };
    final businessAccount = _businessAccountMap(
      context,
      accountId: order['driver_account_id'],
      fallback: {
        'display_name': order['driver_name'] ?? '',
      },
    );
    final businessLabel = '${businessAccount['display_name'] ?? ''}'.trim();
    final ratingBody = '${order['rating_body'] ?? ''}'.trim();
    final cancelReason = '${order['cancel_reason'] ?? ''}'.trim();
    final distanceKm =
        ((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1);
    final minutes = ((order['duration_s'] as num? ?? 0) / 60).round();
    final time = chatMessageTime(order['created_at']);
    final meta = [
      if (distanceKm != '0.0') '$distanceKm km',
      if (minutes > 0) '$minutes ${UiText.t(context, 'mnt')}',
      if (time.isNotEmpty) time,
      if (status == 'dibatalkan' && cancelReason.isNotEmpty) cancelReason,
      if (ratingBody.isNotEmpty) ratingBody,
    ].join(' · ');
    final actions = _actionsFor(order);
    final countdown = (status == 'terkirim' || status == 'ditawar') &&
        '${order['expires_at'] ?? ''}'.isNotEmpty;
    final priceText =
        price == null ? null : formatMoney('${order['currency']}', price);
    final priceColor = cancelled
        ? scheme.error
        : status == 'ditawar' && '${order['last_offer_by'] ?? ''}' == 'requester'
            ? amber
            : scheme.primary;
    final priceStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: priceColor,
      decoration: cancelled ? TextDecoration.lineThrough : null,
      decorationColor: scheme.error,
      decorationThickness: 2.5,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _orderHeader(
            context,
            avatar: AccountTypeAvatar(
              account: requesterAccount,
              radius: 18,
              showStatusDot: true,
              token: context.read<AuthStore>().api.accessToken,
            ),
            title: requesterName,
            subtitle: requesterHandle.isNotEmpty ? '@$requesterHandle' : '',
            price: priceText ?? '',
            priceColor: priceColor,
            strike: cancelled,
            priceWidget: price == null
                ? null
                : PulsePrice(
                    text: priceText ?? '',
                    active: status == 'ditawar' &&
                        '${order['last_offer_by'] ?? ''}' == 'requester',
                    style: priceStyle,
                  ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 44),
            child: Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _tagChip(
                  label: displayStatus,
                  color: statusColor,
                  fontSize: 11,
                ),
                if (businessLabel.isNotEmpty)
                  _tagChip(
                    label: '${UiText.t(context, 'Bisnis')}: $businessLabel',
                    color: scheme.onSurfaceVariant,
                    icon: FluentIcons.shop,
                    fontSize: 11,
                  ),
                if (status == 'selesai')
                  _tagChip(
                    label: (rating ?? 0) > 0
                        ? '$rating'
                        : UiText.t(context, 'Belum dinilai'),
                    color: scheme.onSurfaceVariant,
                    icon: FluentIcons.favorite_star,
                    fontSize: 11,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 44),
            child: _orderMetaRow(
              context,
              meta: meta,
              extra: countdown
                  ? CountdownText(
                      expiresAt: order['expires_at'],
                      onFinished: () {
                        _load(force: true, silent: true, notify: false);
                        chatOrdersRefreshTick.value++;
                      },
                    )
                  : null,
              trailing: paymentBadge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!cancelled)
                  _orderActionButton(
                    icon: FluentIcons.map_directions,
                    label: UiText.t(context, 'Rute'),
                    onPressed: () => _run(order, 'map'),
                    color: status == 'disetujui' ? scheme.primary : null,
                  ),
                _orderActionButton(
                  icon: FluentIcons.chat,
                  label: UiText.t(context, 'Chat'),
                  onPressed: () => _openChat(order),
                ),
                ...actions,
                if (waiting)
                  Text(
                    '· ${UiText.t(context, 'Menunggu penawaran pemesan')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _tagChip({
  required String label,
  required Color color,
  IconData? icon,
  double fontSize = 11.5,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: fontSize + 1, color: color),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class _BusinessReviews extends StatefulWidget {
  const _BusinessReviews({required this.accountIds});

  final List<int> accountIds;

  @override
  State<_BusinessReviews> createState() => _BusinessReviewsState();
}

class _BusinessReviewsState extends State<_BusinessReviews> {
  List<Map<String, dynamic>> _reviews = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  bool _more = false;
  bool _loadingMore = false;
  int _cursor = 0;
  int? _accountFilter;
  int? _starFilter;
  bool _onlyUnreplied = false;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    chatOrdersRefreshTick.addListener(_load);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        _loadMore();
      }
      businessListScrolled.value = _scroll.position.pixels > 4;
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    chatOrdersRefreshTick.removeListener(_load);
    super.dispose();
  }

  Map<String, String> get _filterQuery => {
        if (_accountFilter != null) 'account_id': '$_accountFilter',
        if (_starFilter != null) 'rating': '$_starFilter',
        if (_onlyUnreplied) 'replied': '0',
      };

  Future<({List<Map<String, dynamic>> rows, bool more, int cursor})> _fetch(
    int before,
  ) async {
    final data = await context.read<AuthStore>().api.get(
      'me/business-reviews',
      query: {
        'limit': '15',
        if (before > 0) 'before_id': '$before',
        ..._filterQuery,
      },
    );
    final rows = data is Map && data['data'] is List
        ? (data['data'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];
    return (
      rows: rows,
      more: data is Map && data['has_more'] == true,
      cursor:
          rows.isEmpty ? before : (rows.last['review_id'] as int? ?? before),
    );
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _cursor = 0;
    try {
      final page = await _fetch(0);
      if (!mounted) return;
      setState(() {
        _reviews = page.rows;
        _more = page.more;
        _cursor = page.cursor;
        _loading = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reviews = [];
        _more = false;
        _loading = false;
      });
    }
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/business-reviews',
        query: {
          'limit': '1',
          if (_accountFilter != null) 'account_id': '$_accountFilter',
        },
      );
      if (!mounted) return;
      if (data is Map && data['summary'] is Map) {
        setState(() {
          _summary = Map<String, dynamic>.from(data['summary'] as Map);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_more) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(_cursor);
      if (!mounted) return;
      final seen = <int>{
        for (final row in _reviews) row['review_id'] as int,
      };
      setState(() {
        _reviews = [
          ..._reviews,
          ...page.rows.where((row) => seen.add(row['review_id'] as int)),
        ];
        _more = page.more;
        _cursor = page.cursor;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _toggleStar(int star) {
    setState(() => _starFilter = _starFilter == star ? null : star);
    _load();
  }

  void _setUnreplied(bool value) {
    setState(() => _onlyUnreplied = value);
    _load();
  }

  void _clearFilters() {
    setState(() {
      _starFilter = null;
      _onlyUnreplied = false;
    });
    _load();
  }

  Future<void> _reply(Map<String, dynamic> review) async {
    final controller =
        TextEditingController(text: '${review['reply_body'] ?? ''}');
    final text = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Balas ulasan')),
        content: TextBox(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          placeholder: UiText.t(dialogContext, 'Tulis balasan…'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(UiText.t(dialogContext, 'Kirim')),
          ),
        ],
      ),
    );
    // Let the dialog finish its exit animation before disposing the
    // controller: the TextField still rebuilds during the transition.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    controller.dispose();
    if (text == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
            'reviews/${review['review_id']}/reply',
            {'body': text.trim()},
            review['account_id'] is int ? '${review['account_id']}' : null,
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _filterChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ToggleButton(
      checked: selected,
      onChanged: (_) => onTap(),
      child: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Widget _summaryCard(
    BuildContext context,
    _Scheme scheme, {
    required double average,
    required int count,
    required Map<int, int> distribution,
    required int unreplied,
    required List<Map<String, dynamic>> businesses,
  }) {
    final amber = context.sekitar.warningBright;
    final ratingBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              average.toStringAsFixed(1),
              style: const TextStyle(
                fontSize: 27,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 3, bottom: 2),
              child: Icon(
                FluentIcons.favorite_star_fill,
                size: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                average >= i
                    ? FluentIcons.favorite_star_fill
                    : FluentIcons.favorite_star,
                size: 12,
                color: average >= i || average >= i - 0.5
                    ? amber
                    : scheme.onSurfaceVariant.withValues(alpha: 0.4),
              ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          UiText.t(context, '{0} ulasan', ['$count']),
          style: TextStyle(
            fontSize: 10.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final distBlock = Column(
      children: [
        for (var star = 5; star >= 1; star--)
          _distributionRow(
            context,
            scheme,
            star: star,
            value: distribution[star] ?? 0,
            total: count,
          ),
      ],
    );
    final refreshButton = SizedBox(
      width: 34,
      height: 34,
      child: Tooltip(
        message: UiText.t(context, 'Muat ulang'),
        child: Button(
          onPressed: _load,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: scheme.outlineVariant,
                ),
              ),
            ),
          ),
          child: Icon(
            FluentIcons.refresh,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: scheme.cardSolid,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 300;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stacked) ...[
                Row(
                  children: [
                    Expanded(child: ratingBlock),
                    refreshButton,
                  ],
                ),
                const SizedBox(height: 4),
                distBlock,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ratingBlock,
                    const SizedBox(width: 12),
                    Expanded(child: distBlock),
                    const SizedBox(width: 4),
                    refreshButton,
                  ],
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _filterChip(
                    context,
                    label: UiText.t(context, 'Semua'),
                    selected: _starFilter == null && !_onlyUnreplied,
                    onTap: _clearFilters,
                  ),
                  _filterChip(
                    context,
                    label: unreplied > 0
                        ? '${UiText.t(context, 'Belum dibalas')} ($unreplied)'
                        : UiText.t(context, 'Belum dibalas'),
                    selected: _onlyUnreplied,
                    onTap: () => _setUnreplied(!_onlyUnreplied),
                  ),
                  if (_starFilter != null)
                    _filterChip(
                      context,
                      label: '★ $_starFilter',
                      selected: true,
                      onTap: () => _toggleStar(_starFilter!),
                    ),
                  if (businesses.length > 1)
                    Tooltip(
                      message: UiText.t(context, 'Bisnis'),
                      child: ToggleButton(
                        checked: _accountFilter != null,
                        onChanged: (_) async {
                          final value = await _showActionMenu<int>(context, [
                            (
                              value: 0,
                              child: Text(UiText.t(context, 'Semua bisnis')),
                            ),
                            for (final account in businesses)
                              (
                                value: account['account_id'] as int,
                                child: Text(
                                    '${account['display_name'] ?? ''}'),
                              ),
                          ]);
                          if (value != null) {
                            setState(() =>
                                _accountFilter = value == 0 ? null : value);
                            _load();
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(FluentIcons.shop,
                                size: 13, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                _accountFilter == null
                                    ? UiText.t(context, 'Semua bisnis')
                                    : '${businesses.firstWhere(
                                        (a) =>
                                            a['account_id'] == _accountFilter,
                                        orElse: () => const {},
                                      )['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Icon(FluentIcons.chevron_down, size: 16),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _distributionRow(
    BuildContext context,
    _Scheme scheme, {
    required int star,
    required int value,
    required int total,
  }) {
    final amber = context.sekitar.warningBright;
    final ratio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    final selected = _starFilter == star;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleStar(star),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          children: [
            SizedBox(
              width: 9,
              child: Text(
                '$star',
                style: TextStyle(
                  fontSize: 9.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Icon(FluentIcons.favorite_star_fill, size: 9, color: amber),
            const SizedBox(width: 5),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: ProgressBar(
                  value: ratio * 100,
                  strokeWidth: 6,
                  backgroundColor:
                      scheme.onSurfaceVariant.withValues(alpha: 0.18),
                  activeColor: selected
                      ? amber
                      : amber.withValues(alpha: 0.55),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 22,
              child: Text(
                '$value',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 9.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reviewRow(
    BuildContext context,
    _Scheme scheme,
    String? token,
    Map<String, dynamic> review,
    Map<int, String> businessNames,
  ) {
    final amber = context.sekitar.warningBright;
    final rating = review['rating'] as int? ?? 0;
    final name = '${review['display_name'] ?? ''}';
    final body = '${review['body'] ?? ''}'.trim();
    final reply = '${review['reply_body'] ?? ''}'.trim();
    final replied = reply.isNotEmpty;
    final accountId = review['account_id'];
    final bizName = ('${review['account_name'] ?? ''}').isNotEmpty
        ? '${review['account_name']}'
        : (businessNames[accountId is int ? accountId : 0] ?? '');
    final avatarId = review['reviewer_avatar_media_id'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccountTypeAvatar(
            account: {
              'display_name': name,
              'avatar_media_id': avatarId,
              'type_code': 'personal',
              'is_online': true,
            },
            radius: 18,
            token: token,
            showBadge: false,
            showStatusDot: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (bizName.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _tagChip(
                        label: bizName,
                        color: scheme.primary,
                        icon: FluentIcons.shop,
                        fontSize: 9.5,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= rating ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
                        size: 12,
                        color: i <= rating
                            ? amber
                            : scheme.onSurfaceVariant.withValues(alpha: 0.4),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      timeAgo(review['created_at']),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 34,
                      child: Button(
                        onPressed: () => _reply(review),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              replied ? FluentIcons.edit : FluentIcons.reply,
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(
                                context,
                                replied ? 'Ubah balasan' : 'Balas',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (body.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 2),
                    child: Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, height: 1.3),
                    ),
                  ),
                if (replied)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                    decoration: BoxDecoration(
                      color:
                          scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(FluentIcons.shop, size: 12, color: scheme.primary),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            reply,
                            style: const TextStyle(
                                fontSize: 11.5, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: ProgressRing());
    final auth = context.read<AuthStore>();
    final token = auth.api.accessToken;
    final scheme = _Scheme(context);
    final businesses = auth.accounts
        .where((account) => '${account['type_code']}' != 'personal')
        .toList();
    final businessNames = <int, String>{};
    for (final account in businesses) {
      final id = account['account_id'];
      if (id is int) {
        businessNames[id] = '${account['display_name'] ?? ''}';
      }
    }
    final average = (_summary['average'] as num? ?? 0).toDouble();
    final count = _summary['count'] as int? ?? 0;
    final distribution = <int, int>{for (var star = 1; star <= 5; star++) star: 0};
    final rawDistribution = _summary['distribution'];
    if (rawDistribution is Map) {
      for (var star = 1; star <= 5; star++) {
        distribution[star] =
            (rawDistribution['$star'] as num?)?.toInt() ?? 0;
      }
    } else {
      for (final row in _reviews) {
        final value = row['rating'] as int? ?? 0;
        if (value >= 1 && value <= 5) {
          distribution[value] = (distribution[value] ?? 0) + 1;
        }
      }
    }
    final unreplied = _summary['unreplied'] is int
        ? _summary['unreplied'] as int
        : _reviews
            .where((row) => '${row['reply_body'] ?? ''}'.trim().isEmpty)
            .length;
    final hasFilters = _starFilter != null || _onlyUnreplied;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: _summaryCard(
        context,
        scheme,
        average: average,
        count: count,
        distribution: distribution,
        unreplied: unreplied,
        businesses: businesses,
      ),
    );
    final emptyState = Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(FluentIcons.comment, size: 26, color: scheme.primary),
          ),
          const SizedBox(height: 10),
          Text(
            hasFilters
                ? UiText.t(context, 'Tidak ada ulasan untuk filter ini.')
                : UiText.t(context, 'Belum ada ulasan'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          if (!hasFilters) ...[
            const SizedBox(height: 4),
            Text(
              UiText.t(context, 'Ulasan dari pelanggan akan muncul di sini.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _clearFilters,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.remove_filter, size: 16),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Hapus filter')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    final rows = <Widget>[
      if (_reviews.isEmpty) emptyState,
      for (var index = 0; index < _reviews.length; index++) ...[
        if (index > 0) const Divider(),
        _reviewRow(context, scheme, token, _reviews[index], businessNames),
      ],
      if (_more)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Center(
            child: _loadingMore
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Button(
                    onPressed: _loadMore,
                    child: Text(UiText.t(context, 'Muat lagi')),
                  ),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 540 &&
            constraints.maxWidth > constraints.maxHeight;
        final bottomPad = 88.0 + MediaQuery.viewPaddingOf(context).bottom;
        if (wide) {
          final leftWidth = (constraints.maxWidth * 0.38).clamp(220.0, 340.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: leftWidth,
                child: ListView(
                  padding: EdgeInsets.only(top: 50, bottom: bottomPad),
                  children: [header],
                ),
              ),
              const Divider(direction: Axis.vertical),
              Expanded(
                child: _reviews.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding:
                              EdgeInsets.only(top: 50, bottom: bottomPad),
                          child: emptyState,
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: ListView(
                            controller: _scroll,
                            padding: EdgeInsets.only(
                                top: 50, bottom: bottomPad),
                            children: rows,
                          ),
                        ),
                      ),
              ),
            ],
          );
        }
        return ListView(
          controller: _scroll,
          padding: EdgeInsets.only(top: 50, bottom: bottomPad),
          children: [header, ...rows],
        );
      },
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get cardSolid => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}

Future<T?> _showActionMenu<T>(
  BuildContext context,
  List<({T value, Widget child})> items, {
  String? title,
  String? subtitle,
  String? typeCode,
}) {
  return showAppSheet<T>(
    context: context,
    isScrollControlled: true,
    maxWidth: 460,
    builder: (sheetContext) {
      final theme = FluentTheme.of(sheetContext);
      final accent = theme.accentColor.normal;
      final muted = theme.resources.textFillColorSecondary;
      final cardColor = Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
      final borderColor = theme.resources.dividerStrokeColorDefault;

      Widget tile(({T value, Widget child}) item) {
        return SizedBox(
          height: 42,
          child: Button(
            onPressed: () => Navigator.of(sheetContext).pop(item.value),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10),
              ),
              backgroundColor: WidgetStatePropertyAll(cardColor),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: borderColor),
                ),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: DefaultTextStyle.merge(
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: item.child,
                ),
              ),
            ),
          ),
        );
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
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
              if (title != null && title.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: typeCode != null && typeCode.isNotEmpty
                              ? TypeGlyph(
                                  type: typeCode,
                                  size: 17,
                                  color: accent,
                                )
                              : Icon(
                                  FluentIcons.shop,
                                  size: 17,
                                  color: accent,
                                ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (subtitle != null && subtitle.trim().isNotEmpty)
                              Text(
                                subtitle,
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
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCol =
                      constraints.maxWidth >= 380 && items.length > 1;
                  if (!twoCol) {
                    return Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          tile(items[i]),
                        ],
                      ],
                    );
                  }
                  final rows = <Widget>[];
                  for (var i = 0; i < items.length; i += 2) {
                    rows.add(
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: i + 2 < items.length ? 6 : 0,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: tile(items[i])),
                            const SizedBox(width: 6),
                            Expanded(
                              child: i + 1 < items.length
                                  ? tile(items[i + 1])
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return Column(children: rows);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
