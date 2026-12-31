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
  Object? _error;
  String? _url;
  List<Map<String, dynamic>> _orders = [];
  final Set<int> _updating = {};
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

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get('accounts/${widget.accountId}/self-order');
      if (!mounted) return;
      setState(() {
        _enabled = data['enabled'] == true;
        _url = data['url'] is String && '${data['url']}'.isNotEmpty
            ? '${data['url']}'
            : null;
        _error = null;
      });
      await _loadOrders(silent: true);
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _error = error;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOrders({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/self-orders',
          );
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
    final id = order['order_id'];
    if (id is int && _updating.contains(id)) return;
    if (id is int) setState(() => _updating.add(id));
    try {
      await context.read<AuthStore>().api.post(
            'self-orders/${order['order_id']}/status',
            {'status': status},
          );
      await _loadOrders(silent: true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (id is int && mounted) setState(() => _updating.remove(id));
    }
  }

  Future<void> _copy() async {
    final url = _url;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      showAppToast(context, _t('Tautan disalin.'));
    }
  }

  Future<void> _share() async {
    final url = _url;
    if (url == null) return;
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
      _ => scheme.onSurfaceVariant,
    };
  }

  Widget _qr(String data, double size) {
    try {
      final code = QrCode.fromData(
        data: data,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      return CustomPaint(
        painter: _QrPainter(QrImage(code)),
        size: Size.square(size),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  Widget _qrCard(BuildContext context) {
    final scheme = _Scheme(context);
    final media = MediaQuery.sizeOf(context);
    final qrSize = media.width > media.height ? 124.0 : 170.0;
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
                  FluentIcons.q_r_code,
                  size: 16,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  _t('Aktifkan self-order'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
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
                  onChanged: _toggle,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_url != null) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: _qr(_url!, qrSize),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  scheme.controlFill,
                  scheme.surfaceContainerHigh,
                ),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      FluentIcons.link,
                      size: 12,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: SelectableText(
                      _url!,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: Button(
                      onPressed: _copy,
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                        backgroundColor: WidgetStatePropertyAll(
                          scheme.surfaceContainerHigh,
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                            side: BorderSide(color: scheme.outline),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.copy, size: 14),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _t('Salin tautan'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: FilledButton(
                      onPressed: _share,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.share, size: 14),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _t('Bagikan tautan'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  scheme.primary.withValues(alpha: 0.06),
                  scheme.surfaceContainerHigh,
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      FluentIcons.info,
                      size: 12,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _t('Aktifkan untuk membuat QR menu self-order.'),
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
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

  Widget _actionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool filled = false,
    Color? color,
  }) {
    final scheme = _Scheme(context);
    final tint = color ?? scheme.primary;
    return SizedBox(
      height: 30,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9),
          ),
          backgroundColor: WidgetStatePropertyAll(
            filled
                ? tint
                : Color.alphaBlend(
                    tint.withValues(alpha: 0.1),
                    scheme.surfaceContainerHigh,
                  ),
          ),
          foregroundColor: WidgetStatePropertyAll(
            filled ? tint.basedOnLuminance() : tint,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(
                color: filled ? tint : tint.withValues(alpha: 0.35),
              ),
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderCard(BuildContext context, Map<String, dynamic> order) {
    final scheme = _Scheme(context);
    final palette = context.sekitar;
    final status = '${order['status'] ?? 'new'}';
    final items = (order['items'] as List? ?? []).whereType<Map>().toList();
    final color = _statusColor(scheme, palette, status);
    final id = order['order_id'];
    final updating = id is int && _updating.contains(id);
    final table = '${order['table_label'] ?? ''}'.trim();
    final customer = '${order['customer_name'] ?? ''}'.trim();
    final note = '${order['note'] ?? ''}'.trim();

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    color.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  FluentIcons.receipt_check,
                  size: 13,
                  color: color,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '#${order['code'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (table.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            scheme.primary.withValues(alpha: 0.1),
                            scheme.surfaceContainerHigh,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${_t('Meja')} $table',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    color.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Text(
                  _statusLabel(status),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${it['quantity']}×',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${it['name'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (customer.isNotEmpty || note.isNotEmpty) ...[
            const SizedBox(height: 4),
            if (customer.isNotEmpty)
              Text(
                customer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (note.isNotEmpty)
              Text(
                '${_t('Catatan (opsional)')}: $note',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
          const SizedBox(height: 6),
          Container(height: 1, color: scheme.outlineVariant),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    formatMoney(
                      '${order['currency_code'] ?? 'IDR'}',
                      (order['total'] as num?) ?? 0,
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (updating)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: ProgressRing(strokeWidth: 2),
                  ),
                )
              else ...[
                if (status == 'new')
                  _actionButton(
                    context: context,
                    icon: FluentIcons.play,
                    label: _t('Proses'),
                    filled: true,
                    onTap: () => _setStatus(order, 'preparing'),
                  ),
                if (status == 'preparing')
                  _actionButton(
                    context: context,
                    icon: FluentIcons.check_list,
                    label: _t('Siap'),
                    filled: true,
                    color: palette.info,
                    onTap: () => _setStatus(order, 'ready'),
                  ),
                if (status == 'ready')
                  _actionButton(
                    context: context,
                    icon: FluentIcons.check_mark,
                    label: _t('Selesai'),
                    filled: true,
                    color: scheme.success,
                    onTap: () => _setStatus(order, 'done'),
                  ),
                if (['new', 'preparing', 'ready'].contains(status)) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: _t('Batalkan'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: () => _setStatus(order, 'cancelled'),
                      icon: Icon(
                        FluentIcons.cancel,
                        size: 15,
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyOrders(BuildContext context) {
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
              FluentIcons.receipt_check,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t('Belum ada pesanan self-order.'),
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
              _t('Gagal memuat data.'),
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
                      _t('Coba lagi'),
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
    final activeCount = _orders
        .where((o) => !['done', 'cancelled'].contains('${o['status']}'))
        .length;

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      final ordersColumn = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                FluentIcons.receipt_check,
                size: 14,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_t('Pesanan self-order')} ($activeCount)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_updating.isNotEmpty)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: ProgressRing(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (_orders.isEmpty)
            _emptyOrders(context)
          else
            Column(
              children: [
                for (var i = 0; i < _orders.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  _orderCard(context, _orders[i]),
                ],
              ],
            ),
        ],
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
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
                          Expanded(child: _qrCard(context)),
                          const SizedBox(width: 10),
                          Expanded(child: ordersColumn),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _qrCard(context),
                          const SizedBox(height: 12),
                          ordersColumn,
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
          _t('Self-order QR & KDS'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_url != null)
            Tooltip(
              message: _t('Bagikan tautan'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _share,
                icon: const Icon(FluentIcons.share, size: 18),
              ),
            ),
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body(),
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
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get controlFill => theme.resources.controlFillColorDefault;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
