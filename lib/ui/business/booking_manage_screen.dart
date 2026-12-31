import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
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
  Object? _error;
  List<Map<String, dynamic>> _bookings = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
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
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Pengaturan booking disimpan.'),
        );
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
    final scheme = _Scheme(context);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Row(
          children: [
            Icon(FluentIcons.clock, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                UiText.t(
                  dialogContext,
                  isOpen ? 'Jam buka' : 'Jam tutup',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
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
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Booking diperbarui.'));
      }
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
      'confirmed' => scheme.success,
      'declined' || 'cancelled' => scheme.error,
      'completed' => scheme.primary,
      _ => scheme.warning,
    };
  }

  String _timeLabel(String raw) {
    final text = raw.trim();
    if (text.length >= 5) return text.substring(0, 5);
    return text;
  }

  String _initialOf(String name) {
    final text = name.trim();
    if (text.isEmpty) return '?';
    return text.characters.first.toUpperCase();
  }

  Widget _timeTile({
    required BuildContext context,
    required String label,
    required String value,
    required VoidCallback? onTap,
  }) {
    final scheme = _Scheme(context);
    return SizedBox(
      height: 42,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9),
          ),
          backgroundColor: WidgetStatePropertyAll(
            Color.alphaBlend(
              scheme.controlFill,
              scheme.surfaceContainerHigh,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(FluentIcons.clock, size: 14, color: scheme.primary),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsCard(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.calendar,
                  size: 16,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      UiText.t(context, 'Aktifkan booking'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      UiText.t(
                        context,
                        'Pelanggan dapat memilih tanggal dan jam untuk datang ke usaha.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: ProgressRing(strokeWidth: 2),
                )
              else
                ToggleSwitch(
                  checked: _enabled,
                  onChanged: (value) =>
                      _saveSettings({'booking_enabled': value}),
                ),
            ],
          ),
          const SizedBox(height: 9),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  UiText.t(context, 'Interval slot'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(
                height: 34,
                child: ComboBox<int>(
                  value: [15, 30, 45, 60, 90, 120].contains(_slot)
                      ? _slot
                      : 30,
                  items: [
                    for (final value in const [15, 30, 45, 60, 90, 120])
                      ComboBoxItem<int>(
                        value: value,
                        child: Text(
                          '$value ${UiText.t(context, 'menit')}',
                          style: const TextStyle(fontSize: 12),
                        ),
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
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _timeTile(
                  context: context,
                  label: UiText.t(context, 'Jam buka'),
                  value: _open,
                  onTap: _busy ? null : () => _pickTime(_open, true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _timeTile(
                  context: context,
                  label: UiText.t(context, 'Jam tutup'),
                  value: _close,
                  onTap: _busy ? null : () => _pickTime(_close, false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
    bool filled = false,
  }) {
    final scheme = _Scheme(context);
    return SizedBox(
      height: 30,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8),
          ),
          backgroundColor: WidgetStatePropertyAll(
            filled
                ? color
                : Color.alphaBlend(
                    color.withValues(alpha: 0.1),
                    scheme.surfaceContainerHigh,
                  ),
          ),
          foregroundColor: WidgetStatePropertyAll(
            filled ? color.basedOnLuminance() : color,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(
                color: filled
                    ? color
                    : color.withValues(alpha: 0.35),
              ),
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bookingCard(BuildContext context, Map<String, dynamic> booking) {
    final scheme = _Scheme(context);
    final status = '${booking['status'] ?? 'pending'}';
    final statusColor = _statusColor(status, scheme);
    final name = '${booking['customer_name'] ?? ''}'.trim();
    final date = chatDateLabel(booking['booking_date']);
    final time = _timeLabel('${booking['start_time'] ?? ''}');
    final service = '${booking['service_name'] ?? ''}'.trim();
    final phone = '${booking['customer_phone'] ?? ''}'.trim();
    final notes = '${booking['notes'] ?? ''}'.trim();
    final meta = [
      if (service.isNotEmpty) service,
      if (phone.isNotEmpty) phone,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.14),
                    scheme.surfaceContainerHigh,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _initialOf(name),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Icon(
                          FluentIcons.calendar,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            date.isEmpty ? time : '$date · $time',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    statusColor.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _statusLabel(status),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                notes,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (status == 'pending' || status == 'confirmed') ...[
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: status == 'pending'
                    ? [
                        _actionButton(
                          context: context,
                          icon: FluentIcons.cancel,
                          label: UiText.t(context, 'Tolak'),
                          color: scheme.error,
                          onTap: _busy
                              ? null
                              : () => _action(booking, 'declined'),
                        ),
                        const SizedBox(width: 6),
                        _actionButton(
                          context: context,
                          icon: FluentIcons.check_mark,
                          label: UiText.t(context, 'Terima'),
                          color: scheme.success,
                          filled: true,
                          onTap: _busy
                              ? null
                              : () => _action(booking, 'confirmed'),
                        ),
                      ]
                    : [
                        _actionButton(
                          context: context,
                          icon: FluentIcons.cancel,
                          label: UiText.t(context, 'Batalkan'),
                          color: scheme.error,
                          onTap: _busy
                              ? null
                              : () => _action(booking, 'cancelled'),
                        ),
                        const SizedBox(width: 6),
                        _actionButton(
                          context: context,
                          icon: FluentIcons.check_list_check,
                          label: UiText.t(context, 'Selesai'),
                          color: scheme.success,
                          filled: true,
                          onTap: _busy
                              ? null
                              : () => _action(booking, 'completed'),
                        ),
                      ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.calendar,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            UiText.t(context, 'Belum ada booking.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState(BuildContext context) {
    final scheme = _Scheme(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                FluentIcons.error_badge,
                size: 21,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              UiText.t(context, 'Gagal memuat data.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      UiText.t(context, 'Coba lagi'),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);

    Widget content() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
          final bookingsColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    FluentIcons.calendar,
                    size: 14,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${UiText.t(context, 'Daftar booking')} (${_bookings.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (_bookings.isEmpty)
                _emptyState(context)
              else
                Column(
                  children: [
                    for (var i = 0; i < _bookings.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _bookingCard(context, _bookings[i]),
                    ],
                  ],
                ),
            ],
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _settingsCard(context)),
                          const SizedBox(width: 10),
                          Expanded(child: bookingsColumn),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _settingsCard(context),
                          const SizedBox(height: 12),
                          bookingsColumn,
                        ],
                      ),
              ),
            ),
          );
        },
      );
    }

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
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
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: content(),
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
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get controlFill => theme.resources.controlFillColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get warning => palette.warningStrong;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
