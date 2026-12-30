import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Predictive stock forecast: daily sales velocity and days left.
class StockForecastScreen extends StatefulWidget {
  const StockForecastScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<StockForecastScreen> createState() => _StockForecastScreenState();
}

class _StockForecastScreenState extends State<StockForecastScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _summary = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/stock-forecast',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _items = (data['items'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : {};
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, _t('Gagal memuat prakiraan stok.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(String s) => switch (s) {
        'out' => _t('Habis'),
        'critical' => _t('Kritis'),
        'low' => _t('Menipis'),
        _ => _t('Aman'),
      };

  Color _statusColor(_Scheme scheme, String s) {
    final palette = scheme.palette;
    return switch (s) {
      'out' || 'critical' => palette.danger,
      'low' => palette.warningStrong,
      _ => palette.success,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final palette = scheme.palette;
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(_t('Prakiraan stok'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              onPressed: _load,
              icon: const Icon(FluentIcons.refresh),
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
                    Row(
                      children: [
                        Expanded(
                          child: _chip(scheme, _t('Habis'), _summary['out'] ?? 0, palette.danger),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _chip(scheme, _t('Kritis'), _summary['critical'] ?? 0, palette.danger),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _chip(scheme, _t('Menipis'), _summary['low'] ?? 0, palette.warningStrong),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _chip(scheme, _t('Aman'), _summary['ok'] ?? 0, palette.success),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _t('Dihitung dari penjualan selesai 14 hari terakhir dan stok saat ini.'),
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    if (_items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            _t('Belum ada produk dengan stok terpantau.'),
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                        ),
                      )
                    else
                      ..._items.map((item) {
                        final status = '${item['status'] ?? 'ok'}';
                        final color = _statusColor(scheme, status);
                        final days = item['days_left'];
                        final reorder = (item['reorder_qty'] as num?)?.toInt() ?? 0;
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
                                        '${item['name'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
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
                                Text(
                                  '${_t('Stok')}: ${item['stock']} · ${_t('Terjual 7 hari')}: ${item['sold_7d']} · ${_t('Rata-rata/hari')}: ${item['avg_daily_7d']}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  days == null
                                      ? _t('Tidak ada penjualan')
                                      : '${_t('Sisa hari')}: $days ${_t('hari')}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (reorder > 0)
                                  Text(
                                    '${_t('Disarankan restok')}: $reorder ${_t('unit')}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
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

  Widget _chip(_Scheme scheme, String label, dynamic value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get error => palette.danger;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
}
