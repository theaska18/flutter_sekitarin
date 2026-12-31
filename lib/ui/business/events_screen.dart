import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';
import '../orders/order_payment_screen.dart';

Future<DateTime?> _pickFluentDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final clamped = initialDate.isBefore(firstDate)
      ? firstDate
      : (initialDate.isAfter(lastDate) ? lastDate : initialDate);
  var selected = clamped;
  return showAppDialog<DateTime>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AppDialog(
        title: Text(UiText.t(dialogContext, 'Pilih tanggal')),
        content: DatePicker(
          selected: selected,
          startDate: firstDate,
          endDate: lastDate,
          onChanged: (d) => setDialogState(() => selected = d),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(selected),
            child: Text(UiText.t(dialogContext, 'OK')),
          ),
        ],
      ),
    ),
  );
}

Future<({int hour, int minute})?> _pickFluentTime(
  BuildContext context, {
  required int hour,
  required int minute,
}) {
  var selected = DateTime(2000, 1, 1, hour, minute);
  return showAppDialog<({int hour, int minute})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AppDialog(
        title: Text(UiText.t(dialogContext, 'Pilih jam')),
        content: TimePicker(
          selected: selected,
          hourFormat: HourFormat.HH,
          onChanged: (d) => setDialogState(() => selected = d),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              (hour: selected.hour, minute: selected.minute),
            ),
            child: Text(UiText.t(dialogContext, 'OK')),
          ),
        ],
      ),
    ),
  );
}

String _fmtEventDate(String? iso) {
  final dt = DateTime.tryParse(iso ?? '')?.toLocal();
  if (dt == null) return '';
  return DateFormat('d MMM yyyy · HH:mm').format(dt);
}

/// Upcoming local community events + my tickets.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  bool _loading = true;
  bool _refreshing = false;
  int _tab = 0;
  String? _error;
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _tickets = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fromPull = false}) async {
    if (!mounted) return;
    if (fromPull) {
      setState(() {
        _refreshing = true;
        _error = null;
      });
    } else if (_events.isEmpty && _tickets.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _error = null);
    }
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([api.get('events'), api.get('me/events')]);
      if (!mounted) return;
      final ev = results[0];
      final tk = results[1];
      setState(() {
        _events = (ev['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _tickets = (tk['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = apiErrorMessage(context, error));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _register(Map<String, dynamic> event) async {
    final qty = TextEditingController(text: '1');
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Daftar event')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${event['title'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(_fmtEventDate('${event['start_at'] ?? ''}'),
                  style: const TextStyle(fontSize: 11.5)),
              const SizedBox(height: 8),
              Text(
                _t('Jumlah tiket'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              TextBox(
                controller: qty,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                style: const TextStyle(fontSize: 14),
                prefix: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 10, end: 6),
                  child: Icon(FluentIcons.ticket, size: 18),
                ),
              ),
            ],
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Daftar')),
          ),
        ],
      ),
    );
    final quantity = int.tryParse(qty.text.trim()) ?? 1;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    qty.dispose();
    if (ok != true || !mounted) return;
    try {
      final res = await context
          .read<AuthStore>()
          .api
          .post('events/${event['event_id']}/tickets', {'quantity': quantity});
      final ticket = res['ticket'] is Map ? res['ticket'] as Map : {};
      await _load();
      if (mounted) {
        final needsPayment =
            '${ticket['payment_status'] ?? 'unpaid'}' != 'paid' &&
                (ticket['total'] as num? ?? 0) > 0;
        final payNow = await showAppDialog<bool>(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title: Text(_t('Tiket terdaftar')),
            content: SelectionArea(
              child: Text('${ticket['code'] ?? ''}',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1)),
            ),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Tutup')),
              ),
              if (needsPayment)
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(UiText.t(dialogContext, 'Bayar')),
                ),
            ],
          ),
        );
        if (payNow == true && mounted) {
          await _payTicket({
            ...ticket,
            'event_title': '${event['title'] ?? ''}',
            'currency': ticket['currency'] ?? event['currency'] ?? 'IDR',
          });
        }
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _payTicket(Map<String, dynamic> ticket) async {
    await Navigator.of(context).push<bool>(
      FluentPageRoute(
        builder: (_) => OrderPaymentScreen(order: ticket, kind: 'event'),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _toggleReminder(Map<String, dynamic> event) async {
    try {
      final res = await context
          .read<AuthStore>()
          .api
          .post('events/${event['event_id']}/remind', {});
      if (!mounted) return;
      setState(() {
        event['is_reminded'] = res['is_reminded'] == true;
        event['reminder_count'] = res['reminder_count'] ?? 0;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _cancelTicket(Map<String, dynamic> ticket) async {
    try {
      await context
          .read<AuthStore>()
          .api
          .post('events/${ticket['event_id']}/tickets/cancel', {});
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final palette = context.sekitar;
    final success = palette.success;
    final danger = palette.danger;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final bottomPad = 16 + MediaQuery.viewPaddingOf(context).bottom;

    Widget card(Widget child, {EdgeInsetsGeometry? padding}) => Container(
          padding: padding ?? const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    Widget emptyState({
      required IconData icon,
      required String title,
      required String hint,
      required VoidCallback onRetry,
    }) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 12, 24, bottomPad + 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 23, color: accent),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: OutlinedButton(
                    onPressed: onRetry,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.refresh, size: 15),
                        const SizedBox(width: 5),
                        Text(
                          _t('Muat ulang'),
                          style: const TextStyle(
                            fontSize: 12,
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
    }

    Widget eventCard(Map<String, dynamic> e) {
      final host = e['host'] is Map ? e['host'] as Map : {};
      final reminded = e['is_reminded'] == true;
      final dist = e['distance_m'] is num
          ? ' · ${formatDistance((e['distance_m'] as num).toDouble())}'
          : '';
      final price = (e['price'] as num? ?? 0);
      final location = '${e['location_name'] ?? ''}';
      return card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${e['title'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: reminded ? _t('Diingatkan') : _t('Ingatkan saya'),
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(EdgeInsets.zero),
                      ),
                      icon: Icon(
                        reminded
                            ? FluentIcons.ringer_active
                            : FluentIcons.ringer_off,
                        size: 17,
                        color: reminded ? accent : muted,
                      ),
                      onPressed: () => _toggleReminder(e),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  price > 0
                      ? formatMoney('${e['currency'] ?? 'IDR'}', price)
                      : _t('Gratis'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 1),
            Text(
              '${_fmtEventDate('${e['start_at'] ?? ''}')}'
              '${location.isEmpty ? '' : ' · $location'}$dist',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: muted),
            ),
            if ('${e['description'] ?? ''}'.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '${e['description']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, height: 1.3),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${host['display_name'] ?? ''} · ${e['registered_count'] ?? 0}'
                    '${e['capacity'] != null ? '/${e['capacity']}' : ''} ${_t('terdaftar')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 30,
                  child: FilledButton(
                    onPressed: () => _register(e),
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                    child: Text(
                      _t('Daftar'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    Widget ticketCard(Map<String, dynamic> t) {
      final active = '${t['status']}' == 'registered';
      final total = (t['total'] as num? ?? 0).toDouble();
      final paid = '${t['payment_status'] ?? 'unpaid'}' == 'paid';
      final unpaid = active && total > 0 && !paid;
      final checkedIn = t['checked_in_at'] != null;
      final statusText = !active
          ? _t('Dibatalkan')
          : unpaid
              ? _t('Belum dibayar')
              : (total > 0 && paid)
                  ? _t('Lunas')
                  : null;
      final statusColor = !active
          ? muted
          : unpaid
              ? danger
              : (total > 0 && paid)
                  ? success
                  : muted;
      final meta = [
        '${t['code'] ?? ''}',
        _fmtEventDate('${t['start_at'] ?? ''}'),
        if (checkedIn) _t('Sudah check-in'),
      ].where((part) => part.trim().isNotEmpty).join(' · ');
      return card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: (active ? accent : muted).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    FluentIcons.ticket,
                    size: 15,
                    color: active ? accent : muted,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${t['event_title'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (statusText != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              meta,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
            if (active) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (unpaid) ...[
                    SizedBox(
                      height: 30,
                      child: FilledButton(
                        onPressed: () => _payTicket(t),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 10),
                          ),
                        ),
                        child: Text(
                          _t('Bayar'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Tooltip(
                    message: _t('Batalkan'),
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: Icon(
                          FluentIcons.cancel,
                          size: 17,
                          color: danger,
                        ),
                        onPressed: () => _cancelTicket(t),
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

    Widget responsiveList(
      List<Widget> items, {
      EdgeInsets padding = EdgeInsets.zero,
    }) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 640 ? 2 : 1;
          final sidePadding = constraints.maxWidth > 1000
              ? (constraints.maxWidth - 1000) / 2
              : 12.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              sidePadding,
              4,
              sidePadding,
              bottomPad,
            ),
            children: [
              if (items.isEmpty)
                const SizedBox.shrink()
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: columns == 2
                            ? (constraints.maxWidth - sidePadding * 2 - 10) / 2
                            : constraints.maxWidth - sidePadding * 2,
                        child: item,
                      ),
                  ],
                ),
            ],
          );
        },
      );
    }

    Widget currentContent() {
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
                      onPressed: _refreshing ? null : _load,
                      child: Text(_t('Coba lagi')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (_tab == 0) {
        if (_events.isEmpty) {
          return emptyState(
            icon: FluentIcons.event,
            title: _t('Belum ada event.'),
            hint: _t('Event komunitas di sekitar Anda akan muncul di sini.'),
            onRetry: _refreshing ? () {} : _load,
          );
        }
        return responsiveList(
          [for (final e in _events) eventCard(e)],
        );
      }
      if (_tickets.isEmpty) {
        return emptyState(
          icon: FluentIcons.ticket,
          title: _t('Belum ada tiket.'),
          hint: _t('Tiket event yang Anda daftar akan muncul di sini.'),
          onRetry: _refreshing ? () {} : _load,
        );
      }
      return responsiveList(
        [for (final t in _tickets) ticketCard(t)],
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
          _t('Event sekitar'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Tooltip(
              message: _t('Muat ulang'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _refreshing
                    ? null
                    : () => _load(fromPull: true),
                icon: _refreshing
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    : const Icon(FluentIcons.refresh, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Row(
                    children: [
                      ToggleButton(
                        checked: _tab == 0,
                        onChanged: (_) => setState(() => _tab = 0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.event, size: 16),
                            const SizedBox(width: 5),
                            Text(
                              _t('Event'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      ToggleButton(
                        checked: _tab == 1,
                        onChanged: (_) => setState(() => _tab = 1),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.ticket, size: 16),
                            const SizedBox(width: 5),
                            Text(
                              _t('Tiket saya'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: currentContent()),
          ],
        ),
      ),
    );
  }
}

/// Business-side event management: create and cancel events.
class ManageEventsScreen extends StatefulWidget {
  const ManageEventsScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<ManageEventsScreen> createState() => _ManageEventsScreenState();
}

class _ManageEventsScreenState extends State<ManageEventsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _events = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('accounts/${widget.accountId}/events', accountId: '${widget.accountId}');
      if (!mounted) return;
      setState(() {
        _events = (data['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final desc = TextEditingController();
    final location = TextEditingController();
    final capacity = TextEditingController();
    final price = TextEditingController(text: '0');
    var start = DateTime.now().add(const Duration(days: 1));
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat event')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('Judul event'),
                        style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    TextBox(
                      controller: title,
                      autofocus: true,
                      maxLength: 150,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('Deskripsi'),
                        style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    TextBox(
                      controller: desc,
                      maxLines: 2,
                      maxLength: 1000,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(_t('Lokasi'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: location)]),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await _pickFluentDate(
                            dialogContext,
                            initialDate: start,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d == null || !dialogContext.mounted) return;
                          final tm = await _pickFluentTime(
                            dialogContext,
                            hour: start.hour,
                            minute: start.minute,
                          );
                          if (tm == null) return;
                          setDialogState(() => start = DateTime(
                              d.year, d.month, d.day, tm.hour, tm.minute));
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.event, size: 16),
                            const SizedBox(width: 6),
                            Text(
                                _fmtEventDate(
                                    start.toUtc().toIso8601String()),
                                style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(_t('Kuota (opsional)'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: capacity, keyboardType: TextInputType.number)]),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(_t('Harga tiket'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: price, keyboardType: TextInputType.number)]),
                    ),
                  ],
                ),
              ],
            ),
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
      ),
    );
    final data = {
      'title': title.text.trim(),
      'description': desc.text.trim(),
      'location_name': location.text.trim(),
      'start_at': start.toUtc().toIso8601String(),
      'capacity': int.tryParse(capacity.text.trim()),
      'price': double.tryParse(price.text.trim()) ?? 0,
    };
    await Future<void>.delayed(const Duration(milliseconds: 300));
    title.dispose();
    desc.dispose();
    location.dispose();
    capacity.dispose();
    price.dispose();
    if (ok != true || !mounted) return;
    if ('${data['title']}'.length < 3) {
      showErrorSnack(context, _t('Judul event 3–150 karakter.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/events',
            data,
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openAttendees(Map<String, dynamic> event) async {
    final eventId = event['event_id'];
    if (eventId is! int) return;
    await Navigator.of(context).push<void>(
      FluentPageRoute<void>(
        builder: (_) => EventAttendeesScreen(
          accountId: widget.accountId,
          eventId: eventId,
          eventTitle: '${event['title'] ?? ''}',
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _cancel(Map<String, dynamic> event) async {
    try {
      await context.read<AuthStore>().api.post(
            'events/${event['event_id']}',
            {},
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(_t('Event & tiket'), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      floatingActionButton: FilledButton(
        onPressed: _loading ? null : _create,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.add, size: 18),
            const SizedBox(width: 6),
            Text(_t('Buat event')),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 90),
                children: [
                  if (_events.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(_t('Belum ada event.'),
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      ),
                    )
                  else
                    ..._events.map((e) {
                      final active = '${e['status']}' == 'active';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          onPressed: () => _openAttendees(e),
                          title: Text('${e['title'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            '${_fmtEventDate('${e['start_at'] ?? ''}')} · ${e['registered_count'] ?? 0}'
                            '${e['capacity'] != null ? '/${e['capacity']}' : ''} ${_t('terdaftar')}'
                            '${active ? '' : ' · ${_t('Dibatalkan')}'}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: _t('Peserta event'),
                                child: IconButton(
                                  icon: const Icon(FluentIcons.people,
                                      size: 18),
                                  onPressed: () => _openAttendees(e),
                                ),
                              ),
                              if (active)
                                Tooltip(
                                  message: _t('Batalkan'),
                                  child: IconButton(
                                    icon: Icon(FluentIcons.cancel,
                                        size: 18, color: scheme.error),
                                    onPressed: () => _cancel(e),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}


/// Host screen: attendee list + compact ticket check-in by code or button.
class EventAttendeesScreen extends StatefulWidget {
  const EventAttendeesScreen({
    super.key,
    required this.accountId,
    required this.eventId,
    required this.eventTitle,
  });

  final int accountId;
  final int eventId;
  final String eventTitle;

  @override
  State<EventAttendeesScreen> createState() => _EventAttendeesScreenState();
}

class _EventAttendeesScreenState extends State<EventAttendeesScreen> {
  bool _loading = true;
  final TextEditingController _code = TextEditingController();
  List<Map<String, dynamic>> _tickets = [];
  Map<String, dynamic> _summary = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'events/${widget.eventId}/attendees',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _tickets = (data['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : {};
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkIn({String? code, int? ticketId}) async {
    final value = (code ?? _code.text).trim().toUpperCase();
    if (ticketId == null && value.isEmpty) return;
    try {
      await context.read<AuthStore>().api.post(
            'events/${widget.eventId}/check-in',
            {
              if (ticketId != null) 'ticket_id': ticketId,
              if (ticketId == null) 'code': value,
            },
            '${widget.accountId}',
          );
      _code.clear();
      await _load();
      if (mounted) {
        showAppToast(context, _t('Tiket berhasil check-in.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _undo(Map<String, dynamic> ticket) async {
    final id = ticket['ticket_id'];
    if (id is! int) return;
    try {
      await context.read<AuthStore>().api.post(
            'events/${widget.eventId}/check-in/undo',
            {'ticket_id': id},
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, _t('Check-in dibatalkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final registered = _summary['registered'] ?? 0;
    final checkedIn = _summary['checked_in'] ?? 0;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_t('Peserta event'), style: const TextStyle(fontSize: 16)),
            Text(
              widget.eventTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              icon: const Icon(FluentIcons.refresh),
              onPressed: _load,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_t('Kode tiket'),
                            style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        TextBox(
                          controller: _code,
                          textCapitalization: TextCapitalization.characters,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _checkIn(),
                          prefix: const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: Icon(FluentIcons.q_r_code, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: () => _checkIn(),
                    child: Text(_t('Check-in'),
                        style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '$registered ${_t('terdaftar')} · $checkedIn ${_t('Check-in')}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: ProgressRing())
                  : _tickets.isEmpty
                      ? ListView(children: [
                          Padding(
                            padding: const EdgeInsets.all(28),
                            child: Center(
                              child: Text(
                                _t('Belum ada tiket.'),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant),
                              ),
                            ),
                          )
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(10, 2, 10, 20),
                          itemCount: _tickets.length,
                          itemBuilder: (context, i) {
                            final t = _tickets[i];
                            final active = '${t['status']}' == 'registered';
                            final checkedIn = t['checked_in_at'] != null;
                            final name = '${t['display_name'] ?? ''}'.trim();
                            return Card(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    10, 6, 6, 6),
                                child: Row(
                                  children: [
                                    Icon(
                                      checkedIn
                                          ? FluentIcons.check_mark
                                          : active
                                              ? FluentIcons.ticket
                                              : FluentIcons.cancel,
                                      size: 20,
                                      color: checkedIn
                                          ? scheme.primary
                                          : active
                                              ? scheme.onSurfaceVariant
                                              : scheme.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name.isNotEmpty
                                                ? name
                                                : '${t['code'] ?? ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700),
                                          ),
                                          Text(
                                            '${t['code'] ?? ''} · ${t['quantity'] ?? 1}x'
                                            '${checkedIn ? ' · ${_t('Sudah check-in')}' : ''}'
                                            '${active ? '' : ' · ${_t('Dibatalkan')}'}',
                                            style: TextStyle(
                                                fontSize: 10.5,
                                                color: scheme.onSurfaceVariant),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (active && checkedIn)
                                      Tooltip(
                                        message: _t('Batalkan check-in'),
                                        child: IconButton(
                                          icon: const Icon(FluentIcons.undo, size: 18),
                                          onPressed: () => _undo(t),
                                        ),
                                      )
                                    else if (active)
                                      Button(
                                        onPressed: () => _checkIn(
                                            ticketId: t['ticket_id'] as int?),
                                        child: Text(_t('Check-in'),
                                            style: const TextStyle(
                                                fontSize: 11)),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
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
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get error => palette.danger;
}
