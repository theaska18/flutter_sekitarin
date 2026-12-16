import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/ui_text.dart';
import '../../config.dart';
import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'payment_webview_screen.dart';

/// Duitku checkout for an approved chat order: pick a channel, show the VA /
/// payment URL, then poll until the callback marks it paid.
class OrderPaymentScreen extends StatefulWidget {
  const OrderPaymentScreen({super.key, required this.order, this.kind = 'chat'});

  final Map<String, dynamic> order;

  /// 'chat' for chat orders, 'broadcast' for automatic driver jobs.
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
  bool _userPickedChannel = false;

  String _channel = 'DA';
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _payment;
  Timer? _poll;

  String get _selectedChannelName {
    final code = '${_payment?['channel'] ?? _channel}';
    for (final row in (_channels.isEmpty ? _fallbackChannels : _channels)) {
      if (row['code'] == code) return row['name'] ?? code;
    }
    return code;
  }

  int get _orderId => widget.kind == 'broadcast'
      ? (widget.order['job_id'] as num?)?.toInt() ?? 0
      : (widget.order['order_id'] as num?)?.toInt() ?? 0;
  int get _amount {
    if (widget.kind == 'broadcast') {
      final price = widget.order['price'];
      if (price is num && price > 0) return price.toInt();
    }
    final driver = widget.order['driver_price'];
    final requester = widget.order['requester_price'];
    if (driver is num && driver > 0) return driver.toInt();
    if (requester is num && requester > 0) return requester.toInt();
    return 0;
  }

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    if ('${widget.order['payment_status'] ?? ''}' == 'paid') {
      _payment = {'status': 'paid', 'amount': _amount};
    } else {
      _loadChannels();
    }
  }

  Future<void> _loadChannels() async {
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
        setState(() => _channelsLoading = false);
        return;
      }
      setState(() {
        _channels = rows;
        final keep = _userPickedChannel &&
            rows.any((row) => row['code'] == _channel);
        if (!keep) _channel = rows.first['code']!;
        _channelsLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _channels = List.of(_fallbackChannels);
          _channelsLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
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
            widget.kind == 'broadcast'
                ? 'broadcast/$_orderId/pay'
                : 'chat-orders/$_orderId/pay',
            {'channel': _channel},
          );
      final payment =
          data['payment'] is Map ? Map<String, dynamic>.from(data['payment'] as Map) : null;
      if (!mounted) return;
      setState(() => _payment = payment);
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
    if (status == 'paid' || status == 'expired' || status == 'failed') return;
    _poll = Timer.periodic(const Duration(seconds: 5), (timer) async {
      final paymentId = (_payment?['payment_id'] as num?)?.toInt();
      if (paymentId == null || paymentId <= 0) {
        timer.cancel();
        return;
      }
      try {
        final data = await context.read<AuthStore>().api.get('payments/$paymentId');
        if (!mounted) return;
        final payment = data['payment'] is Map
            ? Map<String, dynamic>.from(data['payment'] as Map)
            : null;
        if (payment != null) {
          setState(() => _payment = payment);
          if ('${payment['status']}' != 'pending') {
            timer.cancel();
            if ('${payment['status']}' == 'paid') {
              await context.read<AuthStore>().refresh();
            }
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_t('Tersalin'))));
  }

  IconData _methodIcon(String name) {
    final value = name.toUpperCase();
    if (value.contains('QR')) return Icons.qr_code_2;
    if (value.contains('VA')) return Icons.account_balance_outlined;
    return Icons.account_balance_wallet_outlined;
  }

  String _orderSubtitle() {
    final parts = <String>[];
    if (_orderId > 0) parts.add('${_t('Order')} #$_orderId');
    final end = widget.order['end'];
    if (end is Map) {
      final label = '${end['label'] ?? ''}'.trim();
      if (label.isNotEmpty) parts.add(label);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paid = '${_payment?['status'] ?? ''}' == 'paid';
    final successBg =
        dark ? const Color(0xFF052E16) : const Color(0xFFDCFCE7);
    final successFg =
        dark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
    final orderSubtitle = _orderSubtitle();
    return Scaffold(
      appBar: AppBar(title: Text(_t('Bayar order'))),
      bottomNavigationBar: _payment == null
          ? SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _busy ? null : _start,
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
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(paid ? Icons.check_circle : Icons.payments_outlined,
                      color: paid ? successFg : scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          paid
                              ? _t('Pembayaran diterima')
                              : _t('Total pembayaran'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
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
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, channel) in (_channels.isEmpty
                          ? _fallbackChannels
                          : _channels)
                      .indexed) ...[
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
          ] else if (const ['failed', 'expired'].contains('${_payment?['status'] ?? ''}')) ...[
            Card(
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
                        color: scheme.onErrorContainer.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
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
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(_t('Selesai')),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('Menunggu pembayaran'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (_selectedChannelName.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${_t('Pilih metode pembayaran')}: $_selectedChannelName',
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (('${_payment!['va_number'] ?? ''}').isNotEmpty) ...[
                      Text(_t('Nomor Virtual Account'),
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant)),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              '${_payment!['va_number']}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: _t('Salin'),
                            onPressed: () =>
                                _copy('${_payment!['va_number']}'),
                            icon: const Icon(Icons.copy),
                          ),
                        ],
                      ),
                    ],
                    if (('${_payment!['payment_url'] ?? ''}').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          final url = '${_payment!['payment_url']}';
                          await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => PaymentWebViewScreen(
                                url: url,
                                returnUrl: AppConfig.baseUrl,
                              ),
                            ),
                          );
                          final paymentId =
                              (_payment?['payment_id'] as num?)?.toInt();
                          if (paymentId != null && mounted) {
                            try {
                              final data = await context
                                  .read<AuthStore>()
                                  .api
                                  .get('payments/$paymentId');
                              if (mounted && data['payment'] is Map) {
                                setState(() => _payment =
                                    Map<String, dynamic>.from(
                                        data['payment'] as Map));
                              }
                            } catch (_) {}
                          }
                        },
                        icon: const Icon(Icons.lock_outline, size: 18),
                        label: Text(_t('Buka halaman pembayaran')),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse('${_payment!['payment_url']}'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text(_t('Buka di browser'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _t('Pembayaran diperiksa otomatis. Halaman ini memperbarui status setiap beberapa detik.'),
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(_t('Tutup')),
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
