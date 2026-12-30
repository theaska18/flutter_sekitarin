import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Business booking settings + incoming booking list.
class BookingManageScreen extends StatefulWidget {
  const BookingManageScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<BookingManageScreen> createState() => _BookingManageScreenState();
}

class _BookingManageScreenState extends State<BookingManageScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _enabled = false;
  int _slot = 30;
  String _open = '09:00';
  String _close = '17:00';
  List<Map<String, dynamic>> _bookings = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}/booking-settings',
            accountId: '${widget.accountId}'),
        api.get('accounts/${widget.accountId}/bookings',
            accountId: '${widget.accountId}'),
      ]);
      final settings = results[0] is Map && results[0]['settings'] is Map
          ? Map<String, dynamic>.from(results[0]['settings'] as Map)
          : <String, dynamic>{};
      final rows = results[1] is Map && results[1]['data'] is List
          ? (results[1]['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _enabled = settings['booking_enabled'] == true;
        _slot = (settings['booking_slot_minutes'] as num?)?.toInt() ?? 30;
        _open = '${settings['booking_open_time'] ?? '09:00'}';
        _close = '${settings['booking_close_time'] ?? '17:00'}';
        _bookings = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _saveSettings(Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/booking-settings',
            body,
            '${widget.accountId}',
          );
      final settings = data['settings'];
      if (settings is Map && mounted) {
        setState(() {
          _enabled = settings['booking_enabled'] == true;
          _slot = (settings['booking_slot_minutes'] as num?)?.toInt() ?? _slot;
          _open = '${settings['booking_open_time'] ?? _open}';
          _close = '${settings['booking_close_time'] ?? _close}';
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickTime(String current, bool isOpen) async {
    final parts = current.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    var selected = DateTime(2000, 1, 1, hour, minute);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(
            dialogContext, isOpen ? 'Jam buka' : 'Jam tutup')),
        content: SizedBox(
          width: 300,
          child: TimePicker(
            selected: selected,
            onChanged: (value) {
              selected = value;
              Navigator.of(dialogContext).pop(true);
            },
            onCancel: () => Navigator.of(dialogContext).pop(false),
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final text =
        '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
    await _saveSettings({
      if (isOpen) 'booking_open_time': text else 'booking_close_time': text,
    });
  }

  Future<void> _action(Map<String, dynamic> booking, String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.patch(
            'bookings/${booking['booking_id']}',
            {'action': action},
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(String status) {
    return switch (status) {
      'confirmed' => UiText.t(context, 'Dikonfirmasi'),
      'declined' => UiText.t(context, 'Ditolak'),
      'cancelled' => UiText.t(context, 'Dibatalkan'),
      'completed' => UiText.t(context, 'Selesai'),
      _ => UiText.t(context, 'Menunggu'),
    };
  }

  Color _statusColor(String status, _Scheme scheme) {
    return switch (status) {
      'confirmed' => context.sekitar.success,
      'declined' || 'cancelled' => scheme.error,
      'completed' => scheme.primary,
      _ => context.sekitar.warningStrong,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    if (_loading) {
      return AppScaffold(
        appBar: AppBar(
            leading: businessBackButton(context),
            title: Text(UiText.t(context, 'Booking'), maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: const Center(child: ProgressRing()),
      );
    }
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Booking')
              : '${UiText.t(context, 'Booking')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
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
      body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              margin: EdgeInsets.zero,
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        UiText.t(context, 'Aktifkan booking'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        UiText.t(
                          context,
                          'Pelanggan dapat memilih tanggal dan jam untuk datang ke usaha.',
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: ToggleSwitch(
                        checked: _enabled,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                _saveSettings({'booking_enabled': value}),
                      ),
                      onPressed: _busy
                          ? null
                          : () => _saveSettings(
                              {'booking_enabled': !_enabled}),
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            UiText.t(context, 'Interval slot'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                        ComboBox<int>(
                          value: [15, 30, 45, 60, 90, 120].contains(_slot)
                              ? _slot
                              : 30,
                          items: [
                            for (final value in const [15, 30, 45, 60, 90, 120])
                              ComboBoxItem<int>(
                                value: value,
                                child: Text('$value ${UiText.t(context, 'menit')}'),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) {
                                  if (value != null) {
                                    _saveSettings({'booking_slot_minutes': value});
                                  }
                                },
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              UiText.t(context, 'Jam buka'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: Text(_open,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            onPressed: _busy ? null : () => _pickTime(_open, true),
                          ),
                        ),
                        Expanded(
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              UiText.t(context, 'Jam tutup'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: Text(_close,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            onPressed: _busy ? null : () => _pickTime(_close, false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              UiText.t(context, 'Daftar booking'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            if (_bookings.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    UiText.t(context, 'Belum ada booking.'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              Card(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final booking in _bookings)
                      ListTile(
                        title: Text(
                          '${booking['customer_name'] ?? ''} · ${booking['booking_date'] ?? ''} ${booking['start_time'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          [
                            if ('${booking['service_name'] ?? ''}'
                                .trim()
                                .isNotEmpty)
                              '${booking['service_name']}',
                            if ('${booking['customer_phone'] ?? ''}'
                                .trim()
                                .isNotEmpty)
                              '${booking['customer_phone']}',
                            if ('${booking['notes'] ?? ''}'.trim().isNotEmpty)
                              '${booking['notes']}',
                            _statusLabel('${booking['status']}'),
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 11,
                            color: _statusColor(
                              '${booking['status']}',
                              scheme,
                            ),
                          ),
                        ),
                        trailing: switch ('${booking['status']}') {
                          'pending' => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Tooltip(
                                  message: UiText.t(context, 'Tolak'),
                                  child: IconButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(booking, 'declined'),
                                    icon: Icon(FluentIcons.cancel, color: scheme.error),
                                  ),
                                ),
                                Tooltip(
                                  message: UiText.t(context, 'Terima'),
                                  child: IconButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(booking, 'confirmed'),
                                    icon: Icon(
                                      FluentIcons.check_mark,
                                      color: context.sekitar.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          'confirmed' => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Tooltip(
                                  message: UiText.t(context, 'Batalkan'),
                                  child: IconButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(booking, 'cancelled'),
                                    icon: Icon(FluentIcons.cancel,
                                        color: scheme.error),
                                  ),
                                ),
                                Tooltip(
                                  message: UiText.t(context, 'Selesai'),
                                  child: IconButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(booking, 'completed'),
                                    icon: Icon(
                                      FluentIcons.check_list_check,
                                      color: context.sekitar.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          _ => const SizedBox.shrink(),
                        },
                      ),
                  ],
                ),
              ),
          ],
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
