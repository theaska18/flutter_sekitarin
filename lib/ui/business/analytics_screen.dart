import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Advanced business analytics: period comparison, customers retention,
/// top products, outlet split, and peak hours.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _days = 30;
  bool _loading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/analytics',
            query: {'days': '$_days'},
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _data = data is Map ? Map<String, dynamic>.from(data) : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _change(num? value) {
    if (value == null) return '—';
    final sign = value >= 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(1)}%';
  }

  Widget _metricCard(
    BuildContext context,
    String label,
    String value, {
    String? sub,
    Color? color,
  }) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: muted),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          if (sub != null)
            Text(
              sub,
              style: TextStyle(fontSize: 10.5, color: muted),
            ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        child,
        const SizedBox(height: 14),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final data = _data;
    final currency = '${data?['currency'] ?? 'IDR'}';
    final summary = data?['summary'] is Map
        ? Map<String, dynamic>.from(data!['summary'] as Map)
        : const <String, dynamic>{};
    final daily = data?['daily'] is List ? data!['daily'] as List : const [];
    final products =
        data?['top_products'] is List ? data!['top_products'] as List : const [];
    final outlets = data?['outlets'] is List ? data!['outlets'] as List : const [];
    final peak = data?['peak_hours'] is List ? data!['peak_hours'] as List : const [];
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final maxDaily = daily.fold<num>(0, (max, row) {
      final value = row is Map ? (row['revenue'] as num? ?? 0) : 0;
      return value > max ? value : max;
    });
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Analitik bisnis')
              : '${UiText.t(context, 'Analitik bisnis')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          for (final days in const [7, 30, 90])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: ToggleButton(
                checked: _days == days,
                onChanged: (selected) {
                  if (_days == days) return;
                  setState(() => _days = days);
                  _load();
                },
                child: Text('${days}h', style: const TextStyle(fontSize: 11)),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : data == null
              ? Center(
                  child: Button(
                    onPressed: _load,
                    child: Text(UiText.t(context, 'Coba lagi')),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    GridView.count(
                      crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 4 : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 2.1,
                      children: [
                        _metricCard(
                          context,
                          UiText.t(context, 'Pendapatan'),
                          formatMoney(currency, summary['revenue'] as num? ?? 0),
                          sub: '${_change(summary['revenue_change'] as num?)} ${UiText.t(context, 'vs periode lalu')}',
                        ),
                        _metricCard(
                          context,
                          UiText.t(context, 'Jumlah order'),
                          '${summary['orders'] ?? 0}',
                          sub: '${_change(summary['orders_change'] as num?)} ${UiText.t(context, 'vs periode lalu')}',
                        ),
                        _metricCard(
                          context,
                          UiText.t(context, 'Rata-rata/order'),
                          formatMoney(currency, summary['avg_order'] as num? ?? 0),
                        ),
                        _metricCard(
                          context,
                          UiText.t(context, 'Pelanggan kembali'),
                          '${summary['repeat_rate'] ?? 0}%',
                          sub: '${summary['new_customers'] ?? 0} ${UiText.t(context, 'baru')} · ${summary['returning_customers'] ?? 0} ${UiText.t(context, 'kembali')}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _section(
                      context,
                      UiText.t(context, 'Tren pendapatan harian'),
                      daily.isEmpty || maxDaily <= 0
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Center(
                                child: Text(
                                  UiText.t(context, 'Belum ada pendapatan pada periode ini.'),
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            )
                          : SizedBox(
                              height: 130,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (final raw in daily)
                                    if (raw is Map)
                                      Expanded(
                                        child: Tooltip(
                                          message:
                                              '${raw['date']}\n${formatMoney(currency, raw['revenue'] as num? ?? 0)} · ${raw['orders'] ?? 0} order',
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 1),
                                            child: FractionallySizedBox(
                                              heightFactor: maxDaily > 0
                                                  ? ((raw['revenue'] as num? ?? 0) / maxDaily).clamp(0.03, 1.0).toDouble()
                                                  : 0.03,
                                              alignment: Alignment.bottomCenter,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: accent,
                                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                ],
                              ),
                            ),
                    ),
                    if (products.isNotEmpty)
                      _section(
                        context,
                        UiText.t(context, 'Produk terlaris'),
                        Card(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final raw in products)
                                if (raw is Map)
                                  ListTile(
                                    contentPadding:
                                        const EdgeInsets.symmetric(horizontal: 12),
                                    title: Text(
                                      '${raw['name'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    trailing: Text(
                                      '${raw['quantity'] ?? 0}x · ${formatMoney(currency, raw['revenue'] as num? ?? 0)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    if (outlets.isNotEmpty)
                      _section(
                        context,
                        UiText.t(context, 'Pendapatan per outlet'),
                        Card(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final raw in outlets)
                                if (raw is Map)
                                  ListTile(
                                    contentPadding:
                                        const EdgeInsets.symmetric(horizontal: 12),
                                    leading: const Icon(FluentIcons.shop, size: 18),
                                    title: Text(
                                      '${raw['name'] ?? ''}',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    trailing: Text(
                                      '${formatMoney(currency, raw['revenue'] as num? ?? 0)} · ${raw['orders'] ?? 0}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    if (peak.isNotEmpty)
                      _section(
                        context,
                        UiText.t(context, 'Jam sibuk'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final raw in peak)
                              if (raw is Map)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: theme.cardColor,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: theme
                                          .resources.controlStrokeColorDefault,
                                    ),
                                  ),
                                  child: Text(
                                    '${'${raw['hour'] ?? 0}'.padLeft(2, '0')}:00 · ${raw['orders'] ?? 0}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    Text(
                      '${UiText.t(context, 'Perbandingan periode')}: ${_days} ${UiText.t(context, 'hari')} '
                      '(${months[(DateTime.now().month - 1) % 12]})',
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                  ],
                ),
    );
  }
}
