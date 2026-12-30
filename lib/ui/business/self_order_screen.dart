import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// QR self-order menu + kitchen display (KDS) order queue.
class SelfOrderScreen extends StatefulWidget {
  const SelfOrderScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<SelfOrderScreen> createState() => _SelfOrderScreenState();
}

class _SelfOrderScreenState extends State<SelfOrderScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _enabled = false;
  String? _url;
  List<Map<String, dynamic>> _orders = [];
  Timer? _timer;

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _loadOrders(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get('accounts/${widget.accountId}/self-order');
      if (!mounted) return;
      setState(() {
        _enabled = data['enabled'] == true;
        _url = data['url'] is String && '${data['url']}'.isNotEmpty
            ? '${data['url']}'
            : null;
      });
      await _loadOrders(silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOrders({bool silent = false}) async {
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('accounts/${widget.accountId}/self-orders');
      final rows = (data['data'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (mounted) setState(() => _orders = rows);
    } catch (_) {
      if (!silent && mounted) {
        showErrorSnack(context, _t('Gagal memuat self-order.'));
      }
    }
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/self-order',
        {'enabled': value},
      );
      if (!mounted) return;
      setState(() {
        _enabled = data['enabled'] == true;
        _url = data['url'] is String && '${data['url']}'.isNotEmpty
            ? '${data['url']}'
            : null;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> order, String status) async {
    try {
      await context
          .read<AuthStore>()
          .api
          .post('self-orders/${order['order_id']}/status', {'status': status});
      await _loadOrders(silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _share() async {
    final url = _url;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    await Share.share(url, subject: widget.accountName);
    if (mounted) {
      showAppToast(context, _t('Tautan self-order siap dibagikan.'));
    }
  }

  String _statusLabel(String status) => switch (status) {
        'new' => _t('Order baru'),
        'preparing' => _t('Diproses'),
        'ready' => _t('Siap diambil'),
        'done' => _t('Selesai'),
        'cancelled' => _t('Dibatalkan'),
        _ => status,
      };

  Color _statusColor(_Scheme scheme, SekitarColors palette, String status) {
    return switch (status) {
      'new' => scheme.primary,
      'preparing' => palette.warningStrong,
      'ready' => palette.info,
      'done' => palette.success,
      'cancelled' => scheme.error,
      _ => scheme.outline,
    };
  }

  Widget _qr(String data) {
    try {
      final code = QrCode.fromData(
        data: data,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      return CustomPaint(
        painter: _QrPainter(QrImage(code)),
        size: const Size(170, 170),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final palette = context.sekitar;
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(_t('Self-order QR & KDS'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (_url != null)
            Tooltip(
              message: _t('Bagikan tautan'),
              child: IconButton(
                onPressed: _share,
                icon: const Icon(FluentIcons.share),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                children: [
                  Card(
                    padding: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(FluentIcons.q_r_code, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _t('Aktifkan self-order'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              ToggleSwitch(
                                checked: _enabled,
                                onChanged: _busy ? null : _toggle,
                              ),
                            ],
                          ),
                          if (_url != null) ...[
                            const SizedBox(height: 6),
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: _qr(_url!),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              _url!,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _share,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(FluentIcons.copy, size: 16),
                                        const SizedBox(width: 6),
                                        Text(_t('Salin tautan'),
                                            style: const TextStyle(fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: _share,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(FluentIcons.share,
                                            size: 16),
                                        const SizedBox(width: 6),
                                        Text(_t('Bagikan tautan'),
                                            style: const TextStyle(fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ] else
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                _t('Aktifkan untuk membuat QR menu self-order.'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_t('Pesanan self-order')} (${_orders.where((o) => !['done', 'cancelled'].contains('${o['status']}')).length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: _t('Muat ulang'),
                        child: IconButton(
                          onPressed: () => _loadOrders(),
                          icon: const Icon(FluentIcons.refresh, size: 18),
                        ),
                      ),
                    ],
                  ),
                  if (_orders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          _t('Belum ada pesanan self-order.'),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    ..._orders.map((order) {
                      final status = '${order['status'] ?? 'new'}';
                      final items = (order['items'] as List? ?? [])
                          .whereType<Map>()
                          .toList();
                      final color = _statusColor(scheme, palette, status);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '#${order['code'] ?? ''}'
                                      '${'${order['table_label'] ?? ''}'.trim().isEmpty ? '' : ' · ${_t('Meja')} ${order['table_label']}'}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      _statusLabel(status),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              for (final it in items)
                                Text(
                                  '${it['quantity']}× ${it['name']}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              if ('${order['customer_name'] ?? ''}'
                                  .trim()
                                  .isNotEmpty)
                                Text(
                                  '${order['customer_name']}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              if ('${order['note'] ?? ''}'.trim().isNotEmpty)
                                Text(
                                  '${_t('Catatan (opsional)')}: ${order['note']}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      formatMoney(
                                        '${order['currency_code'] ?? 'IDR'}',
                                        (order['total'] as num?) ?? 0,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (status == 'new')
                                    Button(
                                      onPressed: () =>
                                          _setStatus(order, 'preparing'),
                                      child: Text(_t('Proses'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                  if (status == 'preparing')
                                    Button(
                                      onPressed: () =>
                                          _setStatus(order, 'ready'),
                                      child: Text(_t('Siap'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                  if (status == 'ready')
                                    FilledButton(
                                      onPressed: () =>
                                          _setStatus(order, 'done'),
                                      child: Text(_t('Selesai'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                  if (['new', 'preparing', 'ready']
                                      .contains(status)) ...[
                                    const SizedBox(width: 4),
                                    Tooltip(
                                      message: _t('Batalkan'),
                                      child: IconButton(
                                        onPressed: () =>
                                            _setStatus(order, 'cancelled'),
                                        icon: Icon(FluentIcons.cancel,
                                            size: 18, color: scheme.error),
                                      ),
                                    ),
                                  ],
                                ],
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

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    if (count <= 0) return;
    final cell = size.width / count;
    final paint = Paint()..color = const Color(0xFF000000);
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(col * cell, row * cell, cell + 0.5, cell + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.image != image;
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
