import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/ui_text.dart';
import '../../config.dart';
import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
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
      if (!mounted || rows.isEmpty) return;
      setState(() {
        _channels = rows;
        _channel = _channels.first['code']!;
      });
    } catch (_) {
      if (mounted) setState(() => _channels = List.of(_fallbackChannels));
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paid = '${_payment?['status'] ?? ''}' == 'paid';
    return Scaffold(
      appBar: AppBar(title: Text(_t('Bayar order'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(paid ? Icons.check_circle : Icons.payments_outlined,
                      color: paid ? const Color(0xFF16A34A) : scheme.primary),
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
                          'IDR ${_groupDigits(_amount)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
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
            Text(_t('Pilih metode pembayaran'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: (_channels.isEmpty ? _fallbackChannels : _channels)
                  .map((channel) => ChoiceChip(
                        label: Text(channel['name'] ?? ''),
                        selected: _channel == channel['code'],
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _channel = channel['code']!),
                      ))
                  .toList(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _start,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_t('Buat pembayaran')),
            ),
          ] else if (const ['failed', 'expired'].contains('${_payment?['status'] ?? ''}')) ...[
            Card(
              color: const Color(0xFFFEF2F2),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.error_outline, color: scheme.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_payment?['status']}' == 'expired'
                                ? _t('Pembayaran kedaluwarsa')
                                : _t('Pembayaran gagal'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _t('Silakan coba lagi atau pilih metode pembayaran lain.'),
                      style: TextStyle(
                          fontSize: 12.5, color: scheme.onSurfaceVariant),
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
              color: const Color(0xFFECFDF5),
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: Color(0xFF16A34A)),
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
    );
  }
}

String _groupDigits(int value) {
  final text = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write('.');
    buffer.write(text[i]);
  }
  return '${value < 0 ? '-' : ''}$buffer';
}
