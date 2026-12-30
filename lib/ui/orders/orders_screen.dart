import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'order_detail_screen.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    super.key,
    this.initialRole = 'customer',
    this.embedded = false,
    this.allAccounts = false,
  });

  final String initialRole;
  final bool embedded;
  final bool allAccounts;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late String _role = widget.initialRole;
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders',
        query: {
          'role': _role,
          'limit': '30',
          if (widget.allAccounts && _role == 'provider') 'all_accounts': '1',
        },
      );
      if (!mounted) return;
      setState(() {
        _error = null;
        _orders = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> order) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(
          orderId: order['order_id'] as int,
          initial: order,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (!widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'customer',
                  icon: const Icon(Icons.person_outline),
                  label: Text(UiText.t(context, 'Saya pesan')),
                ),
                ButtonSegment(
                  value: 'provider',
                  icon: const Icon(Icons.storefront),
                  label: Text(UiText.t(context, 'Pesanan masuk')),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (value) {
                setState(() => _role = value.first);
                _load();
              },
            ),
          ),
        if (_role == 'provider')
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _error != null
                        ? ListView(
                            children: [
                              const SizedBox(height: 120),
                              Center(child: Text(_error!)),
                            ],
                          )
                        : _orders.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 140),
                                  const Icon(Icons.receipt_long_outlined,
                                      size: 48),
                                  const SizedBox(height: 12),
                                  Center(
                                      child: Text(UiText.t(
                                          context, 'Belum ada pesanan'))),
                                ],
                              )
                            : ListView.separated(
                                padding: widget.embedded
                                    ? EdgeInsets.zero
                                    : const EdgeInsets.all(12),
                                itemCount: _orders.length,
                                separatorBuilder: (_, __) => widget.embedded
                                    ? const Divider(height: 1)
                                    : const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final order = _orders[index];
                                  final counterpart = _role == 'customer'
                                      ? order['provider']
                                      : order['customer'];
                                  final name = counterpart is Map
                                      ? '${counterpart['display_name'] ?? ''}'
                                      : '';
                                  final provider = order['provider'] is Map
                                      ? '${(order['provider'] as Map)['display_name'] ?? ''}'
                                      : '';
                                  final status = '${order['status'] ?? ''}';
                                  return Card(
                                    margin: widget.embedded
                                        ? EdgeInsets.zero
                                        : null,
                                    elevation: widget.embedded ? 0 : null,
                                    shape: widget.embedded
                                        ? const RoundedRectangleBorder(
                                            borderRadius: BorderRadius.zero,
                                          )
                                        : null,
                                    child: ListTile(
                                      onTap: () => _open(order),
                                      leading: CircleAvatar(
                                        backgroundColor:
                                            orderStatusColor(context, status)
                                                .withValues(alpha: 0.15),
                                        child: Icon(
                                          order['type'] == 'ride'
                                              ? Icons.two_wheeler
                                              : order['type'] == 'food'
                                                  ? Icons.fastfood
                                                  : Icons.handyman,
                                          color: orderStatusColor(context, status),
                                        ),
                                      ),
                                      title: Text('${order['code'] ?? ''}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                              '$name • ${orderTypeLabel(order['type'] as String?)}'),
                                          if (widget.allAccounts &&
                                              provider.isNotEmpty)
                                            Text(
                                              '${UiText.t(context, 'Bisnis')}: $provider',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                              ),
                                            ),
                                        ],
                                      ),
                                      trailing: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(formatMoney(
                                              '${order['currency'] ?? 'IDR'}',
                                              (order['total'] as num?) ?? 0)),
                                          const SizedBox(height: 4),
                                          Text(
                                            orderStatusLabel(status),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: orderStatusColor(context, status),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                  ),
          ),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Pesanan'))),
      body: content,
    );
  }
}
