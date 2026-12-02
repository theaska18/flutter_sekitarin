import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'order_track_screen.dart';

/// Personal-account chat order history (orders this user placed).
class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
        'me/chat-orders',
        query: {'role': 'requester', 'limit': '50'},
      );
      if (!mounted) return;
      setState(() {
        _orders = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (_) {
      if (mounted) setState(() => _orders = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _status(String status) {
    const labels = {
      'mengirim': 'Mengirim',
      'terkirim': 'Terkirim',
      'ditawar': 'Ditawar',
      'disetujui': 'Disetujui',
      'batal_diminta': 'Minta batal',
      'dibatalkan': 'Dibatalkan',
      'selesai': 'Selesai',
    };
    return UiText.t(context, labels[status] ?? 'Order');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Riwayat order'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                itemCount: _orders.isEmpty ? 1 : _orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  if (_orders.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 80),
                      child: Center(
                        child: Text(
                          UiText.t(context, 'Belum ada riwayat order'),
                        ),
                      ),
                    );
                  }
                  final order = _orders[index];
                  final price =
                      order['driver_price'] ?? order['requester_price'];
                  return Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.local_taxi_outlined),
                      title: Text(
                        '${order['driver_name'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${_status('${order['status']}')} · '
                        '${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km · '
                        '${timeAgo(order['created_at'])}',
                      ),
                      trailing: price != null
                          ? Text(
                              '${order['currency']} $price',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            )
                          : null,
                      onTap: () {
                        final driverId = order['driver_account_id'];
                        if (driverId is int) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => OrderTrackScreen(
                                order: order,
                                driverAccountId: driverId,
                                driverName: '${order['driver_name'] ?? ''}',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  );
                },
              ),
            ),
    );
  }
}
