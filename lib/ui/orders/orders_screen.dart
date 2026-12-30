import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'order_detail_screen.dart';
import '../widgets/fluent/app_scaffold.dart';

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
      FluentPageRoute<void>(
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
            child: Row(
              children: [
                Expanded(
                  child: ToggleButton(
                    checked: _role == 'customer',
                    onChanged: (_) {
                      setState(() => _role = 'customer');
                      _load();
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(FluentIcons.contact, size: 18),
                        const SizedBox(width: 6),
                        Flexible(child: Text(UiText.t(context, 'Saya pesan'))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: ToggleButton(
                    checked: _role == 'provider',
                    onChanged: (_) {
                      setState(() => _role = 'provider');
                      _load();
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(FluentIcons.shop, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(UiText.t(context, 'Pesanan masuk')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_role == 'provider')
          Expanded(
            child: _loading
                ? const Center(child: ProgressRing())
                : _Refreshable(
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
                              const SizedBox(height: 120),
                              Icon(
                                FluentIcons.bill,
                                size: 44,
                                color: FluentTheme.of(context)
                                    .resources
                                    .textFillColorSecondary,
                              ),
                              const SizedBox(height: 10),
                              Center(
                                child: Text(
                                  UiText.t(context, 'Belum ada pesanan'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: FluentTheme.of(context)
                                        .resources
                                        .textFillColorSecondary,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: widget.embedded
                                ? EdgeInsets.zero
                                : const EdgeInsets.fromLTRB(12, 8, 12, 24),
                            itemCount: _orders.length,
                            separatorBuilder: (_, __) => widget.embedded
                                ? const Divider()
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
                                child: ListTile(
                                  onPressed: () => _open(order),
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: orderStatusColor(
                                        context,
                                        status,
                                      ).withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      order['type'] == 'ride'
                                          ? FluentIcons.car
                                          : order['type'] == 'food'
                                          ? FluentIcons.eat_drink
                                          : FluentIcons.repair,
                                      color: orderStatusColor(context, status),
                                    ),
                                  ),
                                  title: Text(
                                    '${order['code'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$name • ${orderTypeLabel(order['type'] as String?)}',
                                      ),
                                      if (widget.allAccounts &&
                                          provider.isNotEmpty)
                                        Text(
                                          '${UiText.t(context, 'Bisnis')}: $provider',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: FluentTheme.of(
                                              context,
                                            ).accentColor.normal,
                                          ),
                                        ),
                                    ],
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        formatMoney(
                                          '${order['currency'] ?? 'IDR'}',
                                          (order['total'] as num?) ?? 0,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        orderStatusLabel(status),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: orderStatusColor(
                                            context,
                                            status,
                                          ),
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
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(UiText.t(context, 'Pesanan')),
      ),
      body: content,
    );
  }
}

class _Refreshable extends StatefulWidget {
  const _Refreshable({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_Refreshable> createState() => _RefreshableState();
}

class _RefreshableState extends State<_Refreshable> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels < -40 && !_busy) _run();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
