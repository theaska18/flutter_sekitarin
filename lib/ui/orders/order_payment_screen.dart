import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr/qr.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/ui_text.dart';
import '../../config.dart';
import '../../core/client_platform.dart';
import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/countdown_text.dart';
import 'payment_webview_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

/// Duitku checkout for an approved chat order: pick a channel, show the VA /
/// QR / payment URL, then poll until the callback marks it paid.
class OrderPaymentScreen extends StatefulWidget {
  const OrderPaymentScreen({super.key, required this.order, this.kind = 'chat'});

  final Map<String, dynamic> order;

  /// 'chat' for chat orders, 'broadcast' for automatic driver jobs,
  /// 'market' for marketplace orders (Sek_orders).
  final String kind;

  @override
  State<OrderPaymentScreen> createState() => _OrderPaymentScreenState();
}

class _OrderPaymentScreenState extends State<OrderPaymentScreen> {
  static const _fallbackChannels = <Map<String, String>>[
    {'code': 'DA', 'name': 'DANA'},
    {'code': 'OV', 'name': 'OVO'},
    {'code': 'SP', 'name': 'ShopeePay'},
  ];
  List<Map<String, String>> _channels = [];
  bool _channelsLoading = true;
  bool _channelsError = false;
  bool _channelsEmpty = false;
  bool _userPickedChannel = false;

  String _channel = '';
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _payment;
  Timer? _poll;
  Timer? _copiedTimer;
  String? _copiedKey;
  bool _checking = false;
  bool _pollFailed = false;
  bool _restoring = false;
  bool _cancelling = false;

  String get _selectedChannelName {
    final code = '${_payment?['channel'] ?? _channel}';
    for (final row in [..._channels, ..._fallbackChannels]) {
      if (row['code'] == code) return row['name'] ?? code;
    }
    return code;
  }

  String get _displayChannelName {
    final raw = _selectedChannelName;
    final upper = raw.toUpperCase();
    if (upper.contains('VA') && !upper.contains('QR')) {
      return raw.replaceAll(RegExp(r'\bVA\b'), 'Virtual Account');
    }
    return raw;
  }

  bool get _isQrChannel {
    final name = _selectedChannelName.toUpperCase();
    return '${_payment?['qr_string'] ?? ''}'.trim().isNotEmpty ||
        name.contains('QR');
  }

  bool get _isWaitingPayment {
    if (_payment == null) return false;
    final status = '${_payment!['status'] ?? ''}';
    return status != 'paid' && status != 'failed' && status != 'expired';
  }

  int get _orderId => widget.kind == 'broadcast'
      ? (widget.order['job_id'] as num?)?.toInt() ?? 0
      : widget.kind == 'event'
          ? (widget.order['ticket_id'] as num?)?.toInt() ?? 0
          : (widget.order['order_id'] as num?)?.toInt() ?? 0;
  int get _amount {
    if (widget.kind == 'broadcast') {
      final price = widget.order['price'];
      if (price is num && price > 0) return price.toInt();
    }
    if (widget.kind == 'market' || widget.kind == 'debt' || widget.kind == 'event') {
      final total = widget.order['total'];
      if (total is num && total > 0) return total.round();
    }
    final driver = widget.order['driver_price'];
    final requester = widget.order['requester_price'];
    if (driver is num && driver > 0) return driver.toInt();
    if (requester is num && requester > 0) return requester.toInt();
    return 0;
  }

  String _t(String text, [List<String>? args]) =>
      UiText.t(context, text, args);

  @override
  void initState() {
    super.initState();
    if ('${widget.order['payment_status'] ?? ''}' == 'paid') {
      _payment = {'status': 'paid', 'amount': _amount};
    } else {
      _restoring = true;
      _restore();
    }
  }

  /// Restore an active pending/paid payment so reopening the screen does not
  /// show the method picker again after a payment was already created.
  Future<void> _restore() async {
    final api = context.read<AuthStore>().api;
    Map<String, dynamic>? existing;
    final fetch = () async {
      try {
        final path = widget.kind == 'debt'
            ? 'payments/for-wallet-debt'
            : widget.kind == 'broadcast'
                ? 'payments/for-job/$_orderId'
                : widget.kind == 'market'
                    ? 'payments/for-market-order/$_orderId'
                    : widget.kind == 'event'
                        ? 'payments/for-event-ticket/$_orderId'
                        : 'payments/for-order/$_orderId';
        final data = await api.get(path);
        if (data['payment'] is Map) {
          existing = Map<String, dynamic>.from(data['payment'] as Map);
        }
      } catch (_) {}
    }();
    await _loadChannels();
    await fetch;
    if (!mounted) return;
    final status = '${existing?['status'] ?? ''}';
    if (existing != null && (status == 'pending' || status == 'paid')) {
      setState(() {
        _payment = existing;
        _restoring = false;
      });
      if (status == 'pending') _schedulePoll();
    } else {
      setState(() => _restoring = false);
    }
  }

  Future<void> _loadChannels() async {
    if (mounted) {
      setState(() {
        _channelsLoading = true;
        _channelsError = false;
        _channelsEmpty = false;
      });
    }
    try {
      final data =
          await context.read<AuthStore>().api.get('payments/methods');
      final rows = (data['data'] as List? ?? [])
          .whereType<Map>()
          .map((row) => {
                'code': '${row['code'] ?? ''}',
                'name': '${row['name'] ?? row['code'] ?? ''}',
              })
          .where((row) => row['code']!.isNotEmpty)
          .toList();
      if (!mounted) return;
      if (rows.isEmpty) {
        setState(() {
          _channels = [];
          _channel = '';
          _channelsEmpty = true;
          _channelsError = false;
          _channelsLoading = false;
        });
        return;
      }
      setState(() {
        _channels = rows;
        final keep = _userPickedChannel &&
            rows.any((row) => row['code'] == _channel);
        if (!keep) _channel = rows.first['code']!;
        _channelsEmpty = false;
        _channelsError = false;
        _channelsLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _channels = [];
          _channel = '';
          _channelsError = true;
          _channelsEmpty = false;
          _channelsLoading = false;
        });
      }
    }
  }

  Widget _channelsStateCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: scheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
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
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .post(
            widget.kind == 'debt'
                ? 'me/wallet/pay-debt'
                : widget.kind == 'broadcast'
                    ? 'broadcast/$_orderId/pay'
                    : widget.kind == 'market'
                        ? 'orders/$_orderId/pay'
                        : widget.kind == 'event'
                            ? 'payments/event-ticket/$_orderId'
                            : 'chat-orders/$_orderId/pay',
            widget.kind == 'debt'
                ? {
                    'channel': _channel,
                    'currency': '${widget.order['currency'] ?? 'IDR'}',
                  }
                : {'channel': _channel},
          );
      final payment =
          data['payment'] is Map ? Map<String, dynamic>.from(data['payment'] as Map) : null;
      if (!mounted) return;
      setState(() {
        _payment = payment;
        _pollFailed = false;
      });
      _schedulePoll();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is ApiException
            ? error.message
            : _t('Gagal membuat pembayaran.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (!mounted) return;
    final status = '${_payment?['status'] ?? ''}';
    if (status != 'pending') return;
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      _checkPayment();
    });
  }

  Future<void> _checkPayment({bool manual = false}) async {
    final paymentId = (_payment?['payment_id'] as num?)?.toInt();
    if (paymentId == null || paymentId <= 0 || _checking) return;
    _checking = true;
    if (manual && mounted) {
      setState(() => _pollFailed = false);
    }
    try {
      final data = await context.read<AuthStore>().api.get('payments/$paymentId');
      if (!mounted) return;
      final payment = data['payment'] is Map
          ? Map<String, dynamic>.from(data['payment'] as Map)
          : null;
      if (payment == null) return;
      final previous = '${_payment?['status'] ?? ''}';
      setState(() {
        _payment = payment;
        _pollFailed = false;
      });
      final status = '${payment['status'] ?? ''}';
      if (status != 'pending') {
        _poll?.cancel();
        if (status == 'paid' && previous != 'paid') {
          await context.read<AuthStore>().refresh();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _pollFailed = true);
    } finally {
      _checking = false;
    }
  }

  void _onPaymentCountdownFinished() {
    if (!mounted) return;
    if ('${_payment?['status'] ?? ''}' != 'pending') return;
    _poll?.cancel();
    setState(() {
      _payment = {...?_payment, 'status': 'expired'};
    });
  }

  Future<void> _copy(String value, {String? key}) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_t('Tersalin'))));
    if (key != null) {
      setState(() => _copiedKey = key);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copiedKey = null);
      });
    }
  }

  Future<void> _changeMethod() async {
    if (_cancelling) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppAlertDialog(
        title: Text(_t('Ganti metode pembayaran?')),
        content: Text(_t(
          'Nomor VA/kode pembayaran sebelumnya akan dibatalkan. Pilih metode baru untuk membuat pembayaran.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t('Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(shape: const StadiumBorder()),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t('Ganti metode')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final paymentId = (_payment?['payment_id'] as num?)?.toInt();
    if (paymentId == null || paymentId <= 0) {
      _poll?.cancel();
      setState(() => _payment = null);
      return;
    }
    setState(() => _cancelling = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('payments/$paymentId/cancel', {});
      if (!mounted) return;
      _poll?.cancel();
      setState(() {
        _payment = null;
        _error = null;
        _pollFailed = false;
        _copiedKey = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'conflict'
                ? _t('Pembayaran sudah diterima.')
                : _t('Gagal mengganti metode pembayaran.'),
          ),
        ),
      );
      if (e.code == 'conflict') await _checkPayment(manual: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Gagal mengganti metode pembayaran.'))),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _openPaymentPage(String url) async {
    if (isDesktopClient) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (mounted) await _checkPayment(manual: true);
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentWebViewScreen(
          url: url,
          returnUrl: AppConfig.baseUrl,
        ),
      ),
    );
    if (mounted) await _checkPayment(manual: true);
  }

  IconData _methodIcon(String name) {
    final value = name.toUpperCase();
    if (value.contains('QR')) return Icons.qr_code_2;
    if (value.contains('VA')) return Icons.account_balance_outlined;
    return Icons.account_balance_wallet_outlined;
  }

  String _orderSubtitle() {
    final parts = <String>[];
    if (widget.kind == 'event') {
      final title = '${widget.order['event_title'] ?? ''}'.trim();
      if (title.isNotEmpty) parts.add(title);
      final code = '${widget.order['code'] ?? ''}'.trim();
      if (code.isNotEmpty) parts.add(code);
      return parts.join(' · ');
    }
    if (_orderId > 0) parts.add('${_t('Order')} #$_orderId');
    final end = widget.order['end'];
    if (end is Map) {
      final label = '${end['label'] ?? ''}'.trim();
      if (label.isNotEmpty) parts.add(label);
    }
    return parts.join(' · ');
  }

  Widget _bottomAction(Widget child) {
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: SizedBox(width: double.infinity, height: 48, child: child),
          ),
        ),
      ),
    );
  }

  Widget _waitingContent(BuildContext context, ColorScheme scheme) {
    final payment = _payment!;
    final amountText =
        formatMoney('${widget.order['currency'] ?? 'IDR'}', _amount);
    final expiresAt = '${payment['expires_at'] ?? ''}'.trim();
    final va = '${payment['va_number'] ?? ''}'.trim();
    final qr = '${payment['qr_string'] ?? ''}'.trim();
    final url = '${payment['payment_url'] ?? ''}'.trim();
    final hasVa = va.isNotEmpty && !_isQrChannel;
    final hasQr = qr.isNotEmpty;
    final muted = TextStyle(
      fontSize: 12.5,
      color: scheme.onSurfaceVariant,
      height: 1.35,
    );

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t('Menunggu pembayaran'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            if (_displayChannelName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${_t('Metode pembayaran')}: $_displayChannelName',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (expiresAt.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.event_outlined,
                      size: 15, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${_t('Bayar sebelum')} ${formatWhen(expiresAt)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CountdownText(
                    expiresAt: expiresAt,
                    onFinished: _onPaymentCountdownFinished,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            if (hasVa) ...[
              Text(
                _t('Nomor Virtual Account'),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              SelectableText(
                va,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 44,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => _copy(va, key: 'va'),
                  icon: Icon(
                    _copiedKey == 'va' ? Icons.check : Icons.copy,
                    size: 18,
                  ),
                  label: Text(
                    _copiedKey == 'va' ? _t('Tersalin') : _t('Salin nomor VA'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t(
                  'Transfer tepat {0} ke nomor VA di atas sebelum batas waktu. Pembayaran terverifikasi otomatis.',
                  [amountText],
                ),
                style: muted,
              ),
            ] else if (hasQr) ...[
              Text(
                _t('Scan QRIS'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    // QR codes need a light quiet zone to stay scannable.
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SizedBox(
                    width: 196,
                    height: 196,
                    child: _QrView(data: qr),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t('Scan QR ini dengan aplikasi e-wallet atau m-banking.'),
                style: muted,
              ),
              if (url.isNotEmpty) ...[
                const SizedBox(height: 4),
                SizedBox(
                  height: 44,
                  child: TextButton.icon(
                    onPressed: () => _openPaymentPage(url),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(_t('Buka halaman pembayaran (opsional)')),
                  ),
                ),
              ],
            ] else if (url.isNotEmpty) ...[
              Text(
                _t(
                  'Selesaikan pembayaran di halaman pembayaran sebelum batas waktu. Status diperbarui otomatis.',
                ),
                style: muted,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => _openPaymentPage(url),
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: Text(_t('Buka halaman pembayaran')),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(
                    _t('Buka di browser'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paid = '${_payment?['status'] ?? ''}' == 'paid';
    final successBg = context.sekitar.successContainer;
    final successFg =
        dark ? context.sekitar.success : context.sekitar.successText;
    final orderSubtitle = _orderSubtitle();
    final waiting = _isWaitingPayment;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t(widget.kind == 'debt'
            ? 'Bayar hutang'
            : widget.kind == 'event'
                ? 'Bayar tiket'
                : 'Bayar order')),
      ),
      bottomNavigationBar: _restoring
          ? null
          : _payment == null
          ? _bottomAction(
              FilledButton(
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  disabledBackgroundColor: _busy ? scheme.primary : null,
                  disabledForegroundColor: _busy ? scheme.onPrimary : null,
                ),
                onPressed: _busy || _channelsLoading || _channels.isEmpty
                    ? null
                    : _start,
                child: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(_t('Buat pembayaran')),
              ),
            )
          : waiting
              ? _bottomAction(
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(_t('Tutup')),
                  ),
                )
              : null,
      body: _restoring
          ? const Center(child: CircularProgressIndicator())
          : Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        paid ? Icons.check_circle : Icons.payments_outlined,
                        color: paid ? successFg : scheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              paid
                                  ? _t('Pembayaran diterima')
                                  : _t('Total pembayaran'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                            Text(
                              formatMoney(
                                '${widget.order['currency'] ?? 'IDR'}',
                                _amount,
                              ),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (orderSubtitle.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  orderSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_payment == null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(_t('Pilih metode pembayaran'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    if (_channelsLoading && _channels.isEmpty)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_channelsLoading && _channels.isEmpty)
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_channelsError)
                  _channelsStateCard(
                    context,
                    icon: Icons.cloud_off_outlined,
                    title: _t('Gagal memuat metode pembayaran.'),
                    subtitle: _t('Periksa koneksi lalu coba lagi.'),
                    actionLabel: _t('Coba lagi'),
                    onAction: _loadChannels,
                  )
                else if (_channelsEmpty || _channels.isEmpty)
                  _channelsStateCard(
                    context,
                    icon: Icons.payments_outlined,
                    title: _t('Belum ada metode pembayaran yang tersedia.'),
                    subtitle: _t('Periksa koneksi lalu coba lagi.'),
                    actionLabel: _t('Coba lagi'),
                    onAction: _loadChannels,
                  )
                else
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (index, channel)
                            in _channels.indexed) ...[
                          if (index > 0) const Divider(height: 1),
                          _MethodRow(
                            name: channel['name'] ?? '',
                            icon: _methodIcon(channel['name'] ?? ''),
                            selected: _channel == channel['code'],
                            onTap: _busy
                                ? null
                                : () => setState(() {
                                      _userPickedChannel = true;
                                      _channel = channel['code']!;
                                    }),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            size: 18, color: scheme.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else if (const ['failed', 'expired']
                  .contains('${_payment?['status'] ?? ''}')) ...[
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  color: scheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.error_outline,
                                color: scheme.onErrorContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_payment?['status']}' == 'expired'
                                    ? _t('Pembayaran kedaluwarsa')
                                    : _t('Pembayaran gagal'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: scheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _t('Silakan coba lagi atau pilih metode pembayaran lain.'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onErrorContainer
                                .withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () {
                    _poll?.cancel();
                    setState(() {
                      _payment = null;
                      _error = null;
                    });
                  },
                  child: Text(_t('Coba lagi')),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(_t('Tutup')),
                ),
              ] else if (paid) ...[
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  color: successBg,
                  child: ListTile(
                    leading: Icon(Icons.check_circle, color: successFg),
                    title: Text(_t('Pembayaran diterima')),
                    subtitle: Text(_t(
                        'Pembayaran sudah dikonfirmasi. Lanjutkan sesuai status order.')),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(_t('Selesai')),
                ),
              ] else ...[
                _waitingContent(context, scheme),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _cancelling ? null : _changeMethod,
                    icon: _cancelling
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          )
                        : const Icon(Icons.swap_horiz, size: 18),
                    label: Text(_t('Ganti metode pembayaran')),
                  ),
                ),
                const SizedBox(height: 10),
                if (_pollFailed) ...[
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.wifi_off_outlined,
                            size: 18, color: scheme.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _t(
                              'Status belum bisa diperbarui. Periksa koneksi lalu coba lagi.',
                            ),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _checkPayment(manual: true),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            foregroundColor: scheme.onErrorContainer,
                          ),
                          child: Text(_t('Perbarui')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Icon(Icons.sync, size: 16, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _t(
                          'Pembayaran diperiksa otomatis. Halaman ini memperbarui status setiap beberapa detik.',
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        iconSize: 20,
                        tooltip: _t('Perbarui status'),
                        onPressed: () => _checkPayment(manual: true),
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({
    required this.name,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? scheme.onSurface : null,
                    ),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: color,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QrView extends StatefulWidget {
  const _QrView({required this.data});

  final String data;

  @override
  State<_QrView> createState() => _QrViewState();
}

class _QrViewState extends State<_QrView> {
  QrImage? _image;

  @override
  void initState() {
    super.initState();
    _build();
  }

  @override
  void didUpdateWidget(covariant _QrView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) _build();
  }

  void _build() {
    try {
      final code = QrCode.fromData(
        data: widget.data,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      _image = QrImage(code);
    } catch (_) {
      _image = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return CustomPaint(
      painter: _QrPainter(image),
      size: const Size(196, 196),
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
