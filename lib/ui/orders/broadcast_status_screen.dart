// ignore_for_file: unused_element_parameter
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../business/order_track_screen.dart';
import 'order_payment_screen.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import 'package:flutter/services.dart';

/// Requester view for an automatic driver search, refreshed while active.
class BroadcastStatusScreen extends StatefulWidget {
  const BroadcastStatusScreen({super.key, required this.jobId});

  final int jobId;

  @override
  State<BroadcastStatusScreen> createState() => _BroadcastStatusScreenState();
}

class _BroadcastStatusScreenState extends State<BroadcastStatusScreen> {
  Map<String, dynamic>? _job;
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _wsSub = context.read<AuthStore>().ws.events.listen((event) {
      if ('${event['event']}' != 'broadcast.updated') return;
      final payload = event['payload'];
      if (payload is Map && payload['job_id'] == widget.jobId) {
        _load(silent: true);
      }
    });
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final status = '${_job?['status'] ?? ''}';
      if (['selesai', 'batal', 'kedaluwarsa'].contains(status)) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'broadcast/${widget.jobId}',
      );
      if (!mounted) return;
      if (data is Map && data['job'] is Map) {
        setState(() {
          _job = Map<String, dynamic>.from(data['job'] as Map);
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (!silent) showErrorSnack(context, error);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Widget _trackingMap(Map<String, dynamic> job) {
    final pickup = LatLng(
      (job['pickup_lat'] as num).toDouble(),
      (job['pickup_lng'] as num).toDouble(),
    );
    final drop = LatLng(
      (job['drop_lat'] as num).toDouble(),
      (job['drop_lng'] as num).toDouble(),
    );
    final driverLat = (job['driver_lat'] as num?)?.toDouble();
    final driverLng = (job['driver_lng'] as num?)?.toDouble();
    final driver = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : null;
    final center = LatLng(
      (pickup.latitude + drop.latitude) / 2,
      (pickup.longitude + drop.longitude) / 2,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 220,
        child: FlutterMap(
          key: ValueKey('map-$driverLat-$driverLng'),
          options: MapOptions(
            initialCenter: center,
            initialZoom: 13,
            minZoom: 4,
            maxZoom: 18,
          ),
          children: [
            const ThemeMapTileLayer(),
            MarkerLayer(
              markers: [
                Marker(
                  point: pickup,
                  width: 34,
                  height: 34,
                  child: Icon(
                    FluentIcons.map_pin,
                    color: context.sekitar.success,
                    size: 34,
                  ),
                ),
                Marker(
                  point: drop,
                  width: 34,
                  height: 34,
                  child: Icon(
                    FluentIcons.flag,
                    color: context.sekitar.danger,
                    size: 30,
                  ),
                ),
                if (driver != null)
                  Marker(
                    point: driver,
                    width: 36,
                    height: 36,
                    child: Icon(
                      FluentIcons.taxi,
                      color: context.sekitar.info,
                      size: 32,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pay() async {
    final job = _job;
    if (job == null) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: job, kind: 'broadcast'),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _rate() async {
    var stars = (widget.jobId > 0 ? 5 : 5);
    final note = TextEditingController();
    final result = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Beri rating')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setDialogState(() => stars = i),
                      icon: Icon(
                        i <= stars ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
                        color: context.sekitar.warningBright,
                      ),
                    ),
                ],
              ),
              _TField(
                controller: note,
                maxLines: 2,
                placeholder: UiText.t(dialogContext, 'Catatan (opsional)'),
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
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      note.dispose();
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'broadcast/${widget.jobId}/rate',
        {'rating': stars, 'body': note.text.trim()},
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      note.dispose();
    }
  }

  Future<void> _chatDriver() async {
    final accountId = _job?['driver_account_id'];
    if (accountId is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
      });
      final conversation = data['conversation'] is Map
          ? Map<String, dynamic>.from(data['conversation'] as Map)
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

  Future<void> _cancel() async {
    final confirmed = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Batalkan pencarian driver?')),
        content: Text(
          UiText.t(
            dialogContext,
            'Pencarian akan dihentikan dan driver yang menahan tawaran akan dilepas.',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tidak')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Batalkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || _job == null) return;
    try {
      await context.read<AuthStore>().api.post(
        'broadcast/${widget.jobId}/cancel',
      );
      await _load();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _statusLabel(String status) {
    return broadcastStatusLabel(context, {...?_job, 'status': status});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final job = _job;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(UiText.t(context, 'Cari driver otomatis')),
      ),
      body: _loading || job == null
          ? const Center(child: ProgressRing())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(FluentIcons.taxi, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _statusLabel('${job['status']}'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if ('${job['driver_name'] ?? ''}'.isNotEmpty)
                                Text(
                                  '${UiText.t(context, 'Driver')}: ${job['driver_name']}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              if (job['rating'] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    children: [
                                      for (var i = 1; i <= 5; i++)
                                        Icon(
                                          i <= (job['rating'] as num).toInt()
                                              ? FluentIcons.favorite_star_fill
                                              : FluentIcons.favorite_star,
                                          size: 15,
                                          color: context.sekitar.warningBright,
                                        ),
                                    ],
                                  ),
                                ),
                              if (job['driver_account_id'] is int)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Button(
                                    onPressed: _chatDriver,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          FluentIcons.chat,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          UiText.t(context, 'Chat'),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatMoney(
                                '${job['currency'] ?? 'IDR'}',
                                (job['price'] as num?) ?? 0,
                              ),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${UiText.t(context, 'Tunai')} · '
                              '${'${job['payment_status']}' == 'paid' ? UiText.t(context, 'Lunas') : UiText.t(context, 'Belum dibayar')}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (job['pickup_lat'] is num && job['drop_lat'] is num)
                  _trackingMap(job),
                if (job['driver_account_id'] is int)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        FluentPageRoute<void>(
                          builder: (_) => OrderTrackScreen(
                            order: {
                              'vehicle': job['vehicle'],
                              'start': {
                                'lat': job['pickup_lat'],
                                'lng': job['pickup_lng'],
                                'label': job['pickup_label'],
                              },
                              'end': {
                                'lat': job['drop_lat'],
                                'lng': job['drop_lng'],
                                'label': job['drop_label'],
                              },
                            },
                            driverAccountId: job['driver_account_id'] as int,
                            driverName:
                                '${(job['driver'] is Map ? (job['driver'] as Map)['display_name'] : null) ?? job['driver_name'] ?? ''}',
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.map_directions),
                          const SizedBox(width: 6),
                          Text(UiText.t(context, 'Peta rute lengkap')),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(FluentIcons.location),
                    title: Text(
                      '${job['pickup_label'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${UiText.t(context, 'Titik jemput')} · '
                      '${((job['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km',
                    ),
                  ),
                ),
                Card(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(FluentIcons.map_pin),
                    title: Text(
                      '${job['drop_label'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(UiText.t(context, 'Tujuan')),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  UiText.t(
                    context,
                    'Driver terdekat menerima tawaran; status diperbarui otomatis.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: FluentTheme.of(
                      context,
                    ).resources.textFillColorSecondary,
                  ),
                ),
                if ('${job['status']}' == 'selesai' &&
                    job['rating'] == null &&
                    job['order_id'] == null) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _rate,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.favorite_star),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Beri rating')),
                      ],
                    ),
                  ),
                ],
                if ([
                      'ditugaskan',
                      'menuju_pickup',
                      'diambil',
                      'mengantar',
                    ].contains('${job['status']}') &&
                    '${job['payment_status'] ?? 'unpaid'}' != 'paid') ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _pay,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.payment_card),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Bayar')),
                      ],
                    ),
                  ),
                ],
                if ([
                  'mencari',
                  'ditahan',
                  'ditugaskan',
                  'menuju_pickup',
                  'diambil',
                ].contains('${job['status']}')) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _cancel,
                    style: ButtonStyle(
                      foregroundColor: WidgetStatePropertyAll(scheme.error),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.cancel),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Batalkan pencarian')),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefixIcon != null) prefixIcon!,
                if (prefixText != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(prefixText!),
                  ),
              ],
            ),
      suffix: suffixIcon,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
