import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Customer booking form: pick date, available slot, optional service.
class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen({
    super.key,
    required this.accountId,
    required this.accountName,
    this.services = const [],
  });

  final int accountId;
  final String accountName;
  final List<Map<String, dynamic>> services;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  int? _serviceId;
  String? _time;
  List<Map<String, dynamic>> _slots = [];
  bool _loadingSlots = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthStore>().user;
    _name.text = '${user?['display_name'] ?? ''}';
    _phone.text = '${user?['phone'] ?? ''}';
    _loadSlots();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  String get _dateKey =>
      '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  Future<void> _loadSlots() async {
    setState(() {
      _loadingSlots = true;
      _time = null;
    });
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/booking-slots',
            query: {'date': _dateKey},
          );
      final rows = data is Map && data['slots'] is List
          ? (data['slots'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _slots = rows;
        _loadingSlots = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingSlots = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = first.add(const Duration(days: 60));
    var selected =
        _date.isBefore(first) ? first : (_date.isAfter(last) ? last : _date);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Pilih tanggal')),
        content: SizedBox(
          width: 340,
          child: CalendarView(
            initialStart: selected,
            minDate: first,
            maxDate: last,
            onSelectionChanged: (data) {
              if (data.selectedDates.isEmpty) return;
              selected = data.selectedDates.first;
              Navigator.of(dialogContext).pop(true);
            },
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
    setState(() => _date = selected);
    await _loadSlots();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_time == null) {
      showErrorSnack(context, UiText.t(context, 'Pilih jam terlebih dahulu.'));
      return;
    }
    if (_name.text.trim().isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Nama wajib diisi.'));
      return;
    }
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/bookings',
        {
          'booking_date': _dateKey,
          'start_time': _time,
          'customer_name': _name.text.trim(),
          'customer_phone': _phone.text.trim(),
          'notes': _notes.text.trim(),
          if (_serviceId != null) 'service_id': _serviceId,
        },
      );
      if (!mounted) return;
      final booking = data['booking'];
      await showAppDialog<void>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Booking dikirim')),
          content: Text(
            booking is Map
                ? '${widget.accountName}\n${booking['booking_date']} ${booking['start_time']}–${booking['end_time']}\n\n${UiText.t(dialogContext, 'Usaha akan mengonfirmasi booking Anda.')}'
                : UiText.t(dialogContext, 'Usaha akan mengonfirmasi booking Anda.'),
            style: const TextStyle(fontSize: 13),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final l10n = MaterialLocalizations.of(context);
    return AppScaffold(
      appBar: AppBar(
        title: Text(
          '${UiText.t(context, 'Buat janji')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.event_outlined, color: scheme.primary),
                    title: Text(
                      l10n.formatFullDate(_date),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    trailing: Button(
                      onPressed: _busy ? null : _pickDate,
                      child: Text(UiText.t(context, 'Pilih tanggal')),
                    ),
                  ),
                  const Divider(),
                  if (widget.services.isNotEmpty) ...[
                    Text(
                      UiText.t(context, 'Layanan (opsional)'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    ComboBox<int?>(
                      value: _serviceId,
                      isExpanded: true,
                      placeholder: Text(UiText.t(context, 'Tanpa layanan')),
                      items: [
                        ComboBoxItem<int?>(
                          value: null,
                          child: Text(UiText.t(context, 'Tanpa layanan')),
                        ),
                        for (final service in widget.services)
                          if (service['service_id'] is int)
                            ComboBoxItem<int?>(
                              value: service['service_id'] as int,
                              child: Text(
                                '${service['name'] ?? ''}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: (value) =>
                          setState(() => _serviceId = value),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    UiText.t(context, 'Pilih jam'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_loadingSlots)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: ProgressRing(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (_slots.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        UiText.t(context, 'Tidak ada slot tersedia.'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final slot in _slots)
                          Builder(
                            builder: (context) {
                              final time = '${slot['time'] ?? ''}';
                              final available = slot['available'] == true;
                              final selected = _time == time;
                              return ToggleButton(
                                checked: selected,
                                onChanged: available
                                    ? (_) => setState(() => _time = time)
                                    : null,
                                child: Text(
                                  time,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _field(context, UiText.t(context, 'Nama'), TextBox(controller: _name)),
          const SizedBox(height: 8),
          _field(
            context,
            UiText.t(context, 'Nomor telepon'),
            TextBox(controller: _phone, keyboardType: TextInputType.phone),
          ),
          const SizedBox(height: 8),
          _field(
            context,
            UiText.t(context, 'Catatan (opsional)'),
            TextBox(controller: _notes, maxLines: 2),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(UiText.t(context, 'Kirim booking')),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _field(BuildContext context, String label, Widget field) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      field,
    ],
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
}
