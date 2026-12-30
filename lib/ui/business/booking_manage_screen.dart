import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';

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
    final chosen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
      ),
    );
    if (chosen == null || !mounted) return;
    final text =
        '${chosen.hour.toString().padLeft(2, '0')}:${chosen.minute.toString().padLeft(2, '0')}';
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

  Color _statusColor(String status, ColorScheme scheme) {
    return switch (status) {
      'confirmed' => context.sekitar.success,
      'declined' || 'cancelled' => scheme.error,
      'completed' => scheme.primary,
      _ => context.sekitar.warningStrong,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(UiText.t(context, 'Booking'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Booking')
              : '${UiText.t(context, 'Booking')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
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
                      value: _enabled,
                      onChanged: _busy
                          ? null
                          : (value) => _saveSettings({'booking_enabled': value}),
                    ),
                    const Divider(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            UiText.t(context, 'Interval slot'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                        DropdownButton<int>(
                          value: [15, 30, 45, 60, 90, 120].contains(_slot)
                              ? _slot
                              : 30,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final value in const [15, 30, 45, 60, 90, 120])
                              DropdownMenuItem(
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
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              UiText.t(context, 'Jam buka'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: Text(_open,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            onTap: _busy ? null : () => _pickTime(_open, true),
                          ),
                        ),
                        Expanded(
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              UiText.t(context, 'Jam tutup'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: Text(_close,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            onTap: _busy ? null : () => _pickTime(_close, false),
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
                child: Column(
                  children: [
                    for (final booking in _bookings)
                      ListTile(
                        dense: true,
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
                                IconButton(
                                  tooltip: UiText.t(context, 'Tolak'),
                                  onPressed: _busy
                                      ? null
                                      : () => _action(booking, 'declined'),
                                  icon: Icon(Icons.close, color: scheme.error),
                                ),
                                IconButton(
                                  tooltip: UiText.t(context, 'Terima'),
                                  onPressed: _busy
                                      ? null
                                      : () => _action(booking, 'confirmed'),
                                  icon: Icon(
                                    Icons.check,
                                    color: context.sekitar.success,
                                  ),
                                ),
                              ],
                            ),
                          'confirmed' => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: UiText.t(context, 'Batalkan'),
                                  onPressed: _busy
                                      ? null
                                      : () => _action(booking, 'cancelled'),
                                  icon: Icon(Icons.cancel_outlined,
                                      color: scheme.error),
                                ),
                                IconButton(
                                  tooltip: UiText.t(context, 'Selesai'),
                                  onPressed: _busy
                                      ? null
                                      : () => _action(booking, 'completed'),
                                  icon: Icon(
                                    Icons.done_all,
                                    color: context.sekitar.success,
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
      ),
    );
  }
}
