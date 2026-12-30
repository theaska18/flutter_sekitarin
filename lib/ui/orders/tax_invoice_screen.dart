import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

/// Printable tax invoice document for a marketplace order.
class TaxInvoiceScreen extends StatefulWidget {
  const TaxInvoiceScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<TaxInvoiceScreen> createState() => _TaxInvoiceScreenState();
}

class _TaxInvoiceScreenState extends State<TaxInvoiceScreen> {
  bool _loading = true;
  Map<String, dynamic>? _invoice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
            'orders/${widget.orderId}/invoice',
          );
      if (!mounted) return;
      setState(() {
        _invoice = data is Map && data['invoice'] is Map
            ? Map<String, dynamic>.from(data['invoice'] as Map)
            : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _money(String currency, dynamic value) {
    final num amount = value is num ? value : num.tryParse('$value') ?? 0;
    return formatMoney(currency, amount);
  }

  Future<void> _share() async {
    final invoice = _invoice;
    if (invoice == null) return;
    final currency = '${invoice['currency'] ?? 'IDR'}';
    final seller = invoice['seller'] is Map
        ? Map<String, dynamic>.from(invoice['seller'] as Map)
        : const <String, dynamic>{};
    final buyer = invoice['buyer'] is Map
        ? Map<String, dynamic>.from(invoice['buyer'] as Map)
        : const <String, dynamic>{};
    final items = invoice['items'] is List
        ? (invoice['items'] as List).whereType<Map>()
        : const <Map>[];
    final buffer = StringBuffer()
      ..writeln('${UiText.t(context, 'Faktur pajak')} ${invoice['invoice_number'] ?? ''}')
      ..writeln('${UiText.t(context, 'Order')}: ${invoice['order_code'] ?? ''}')
      ..writeln()
      ..writeln('${UiText.t(context, 'Penjual')}: ${seller['display_name'] ?? ''}')
      ..writeln('${UiText.t(context, 'Pembeli')}: ${buyer['display_name'] ?? ''}');
    if ('${seller['tax_id'] ?? ''}'.trim().isNotEmpty) {
      buffer.writeln('NPWP: ${seller['tax_id']}');
    }
    buffer.writeln();
    for (final item in items) {
      buffer.writeln(
        '${item['name']} x${item['quantity']} = ${_money(currency, item['subtotal'])}',
      );
    }
    buffer
      ..writeln()
      ..writeln('${UiText.t(context, 'Subtotal')}: ${_money(currency, invoice['subtotal'])}')
      ..writeln('${UiText.t(context, 'Diskon')}: ${_money(currency, invoice['discount_total'])}')
      ..writeln('${UiText.t(context, 'Ongkir')}: ${_money(currency, invoice['delivery_fee'])}')
      ..writeln(
        '${UiText.t(context, 'PPN')} (${(invoice['tax_percent'] as num? ?? 0).toStringAsFixed(0)}%): ${_money(currency, invoice['tax_amount'])}',
      )
      ..writeln('${UiText.t(context, 'Total')}: ${_money(currency, invoice['total'])}');
    await Share.share(buffer.toString(), subject: 'Faktur pajak ${invoice['invoice_number'] ?? ''}');
  }

  Widget _card(BuildContext context, {required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
  }

  Widget _row(BuildContext context, String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final invoice = _invoice;
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Faktur pajak')),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Bagikan faktur'),
            onPressed: invoice == null ? null : _share,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : invoice == null
              ? Center(
                  child: TextButton(
                    onPressed: _load,
                    child: Text(UiText.t(context, 'Coba lagi')),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _card(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.receipt_long, color: scheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  UiText.t(context, 'Faktur pajak'),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${invoice['status'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SelectableText(
                            '${invoice['invoice_number'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${UiText.t(context, 'Order')}: ${invoice['order_code'] ?? ''} · ${UiText.t(context, 'Diterbitkan')}: ${'${invoice['issued_at'] ?? ''}'.split('T').first}',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _card(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UiText.t(context, 'Penjual'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${(invoice['seller'] as Map?)?['display_name'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if ('${(invoice['seller'] as Map?)?['address'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            Text(
                              '${(invoice['seller'] as Map)['address']}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          if ('${(invoice['seller'] as Map?)?['tax_id'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            Text(
                              'NPWP: ${(invoice['seller'] as Map)['tax_id']}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          const Divider(height: 18),
                          Text(
                            UiText.t(context, 'Pembeli'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${(invoice['buyer'] as Map?)?['display_name'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if ('${(invoice['buyer'] as Map?)?['handle'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            Text(
                              '@${(invoice['buyer'] as Map)['handle']}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _card(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final raw in (invoice['items'] is List
                              ? invoice['items'] as List
                              : const []))
                            if (raw is Map)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${raw['name'] ?? ''}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if ('${raw['options_text'] ?? ''}'
                                              .trim()
                                              .isNotEmpty)
                                            Text(
                                              '${raw['options_text']}',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          Text(
                                            '${raw['quantity']} × ${_money('${invoice['currency'] ?? 'IDR'}', raw['price'])}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      _money(
                                        '${invoice['currency'] ?? 'IDR'}',
                                        raw['subtotal'],
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          const Divider(height: 18),
                          _row(
                            context,
                            UiText.t(context, 'Subtotal'),
                            _money('${invoice['currency'] ?? 'IDR'}', invoice['subtotal']),
                          ),
                          if ((invoice['discount_total'] as num? ?? 0) > 0)
                            _row(
                              context,
                              UiText.t(context, 'Diskon'),
                              '-${_money('${invoice['currency'] ?? 'IDR'}', invoice['discount_total'])}',
                            ),
                          if ((invoice['delivery_fee'] as num? ?? 0) > 0)
                            _row(
                              context,
                              UiText.t(context, 'Ongkir'),
                              _money('${invoice['currency'] ?? 'IDR'}', invoice['delivery_fee']),
                            ),
                          _row(
                            context,
                            '${UiText.t(context, 'PPN')} (${(invoice['tax_percent'] as num? ?? 0).toStringAsFixed(0)}%)',
                            _money('${invoice['currency'] ?? 'IDR'}', invoice['tax_amount']),
                          ),
                          const Divider(height: 14),
                          _row(
                            context,
                            UiText.t(context, 'Total'),
                            _money('${invoice['currency'] ?? 'IDR'}', invoice['total']),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                    if ((invoice['tax_percent'] as num? ?? 0) > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        UiText.t(
                          context,
                          'PPN dihitung sebagai komponen dari total (harga termasuk pajak).',
                        ),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
    );
  }
}
