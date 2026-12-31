import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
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
  Object? _error;

  static const _monthKeys = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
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
      setState(() {
        _loading = false;
        _error = error;
      });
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
  }) {
    final scheme = _Scheme(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
  }) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _solidCard(BuildContext context, {required Widget child}) {
    final scheme = _Scheme(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _emptyBlock(
    BuildContext context, {
    required IconData icon,
    required String message,
  }) {
    final scheme = _Scheme(context);
    return _solidCard(
      context,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  scheme.primary.withValues(alpha: 0.12),
                  scheme.surfaceContainerHigh,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: scheme.primary),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chartBlock(
    BuildContext context,
    List<dynamic> daily,
    num maxDaily,
    String currency,
  ) {
    final scheme = _Scheme(context);
    final accent = scheme.primary;
    if (daily.isEmpty || maxDaily <= 0) {
      return _emptyBlock(
        context,
        icon: FluentIcons.bar_chart_vertical,
        message: UiText.t(context, 'Belum ada pendapatan pada periode ini.'),
      );
    }
    return _solidCard(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: SizedBox(
          height: 116,
          child: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.6),
                      ),
                  ],
                ),
              ),
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final raw in daily)
                      if (raw is Map)
                        Expanded(
                          child: Tooltip(
                            message:
                                '${chatDateLabel(raw['date'])}\n${formatMoney(currency, raw['revenue'] as num? ?? 0)} · ${UiText.t(context, '{0} order', ['${raw['orders'] ?? 0}'])}',
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 1),
                              child: FractionallySizedBox(
                                heightFactor: maxDaily > 0
                                    ? ((raw['revenue'] as num? ?? 0) /
                                            maxDaily)
                                        .clamp(0.03, 1.0)
                                        .toDouble()
                                    : 0.03,
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: (raw['revenue'] as num? ?? 0) > 0
                                        ? accent
                                        : scheme.outlineVariant,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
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
    );
  }

  Widget _productsBlock(
    BuildContext context,
    List<dynamic> products,
    String currency,
  ) {
    final scheme = _Scheme(context);
    final rows = products.whereType<Map>().toList();
    if (rows.isEmpty) {
      return _emptyBlock(
        context,
        icon: FluentIcons.bar_chart_vertical,
        message: UiText.t(
          context,
          'Belum ada produk terjual pada periode ini.',
        ),
      );
    }
    return _solidCard(
      context,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Container(height: 1, color: scheme.outlineVariant),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${rows[i]['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.1),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${rows[i]['quantity'] ?? 0}x',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    formatMoney(currency, rows[i]['revenue'] as num? ?? 0),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _outletsBlock(
    BuildContext context,
    List<dynamic> outlets,
    String currency,
  ) {
    final scheme = _Scheme(context);
    final rows = outlets.whereType<Map>().toList();
    if (rows.isEmpty) {
      return _emptyBlock(
        context,
        icon: FluentIcons.shop,
        message: UiText.t(context, 'Belum ada pendapatan per outlet.'),
      );
    }
    return _solidCard(
      context,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Container(height: 1, color: scheme.outlineVariant),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.1),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      FluentIcons.shop,
                      size: 14,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${rows[i]['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatMoney(
                          currency,
                          rows[i]['revenue'] as num? ?? 0,
                        ),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        UiText.t(
                          context,
                          '{0} order',
                          ['${rows[i]['orders'] ?? 0}'],
                        ),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _peakBlock(BuildContext context, List<dynamic> peak) {
    final scheme = _Scheme(context);
    final rows = peak.whereType<Map>().toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final raw in rows)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  FluentIcons.clock,
                  size: 12,
                  color: scheme.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  '${'${raw['hour'] ?? 0}'.padLeft(2, '0')}:00',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  UiText.t(
                    context,
                    '{0} order',
                    ['${raw['orders'] ?? 0}'],
                  ),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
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
              UiText.t(context, 'Gagal memuat data.'),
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
                      UiText.t(context, 'Coba lagi'),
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
    final data = _data;
    final currency = '${data?['currency'] ?? 'IDR'}';
    final summary = data?['summary'] is Map
        ? Map<String, dynamic>.from(data!['summary'] as Map)
        : const <String, dynamic>{};
    final daily = data?['daily'] is List ? data!['daily'] as List : const [];
    final products =
        data?['top_products'] is List ? data!['top_products'] as List : const [];
    final outlets = data?['outlets'] is List ? data!['outlets'] as List : const [];
    final peak =
        data?['peak_hours'] is List ? data!['peak_hours'] as List : const [];
    final maxDaily = daily.fold<num>(0, (max, row) {
      final value = row is Map ? (row['revenue'] as num? ?? 0) : 0;
      return value > max ? value : max;
    });

    Widget content() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null || data == null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
          final metricsCols = width >= 760 ? 4 : 2;
          const gap = 8.0;
          final metricCards = [
            _metricCard(
              context,
              UiText.t(context, 'Pendapatan'),
              formatMoney(currency, summary['revenue'] as num? ?? 0),
              sub:
                  '${_change(summary['revenue_change'] as num?)} ${UiText.t(context, 'vs periode lalu')}',
            ),
            _metricCard(
              context,
              UiText.t(context, 'Jumlah order'),
              '${summary['orders'] ?? 0}',
              sub:
                  '${_change(summary['orders_change'] as num?)} ${UiText.t(context, 'vs periode lalu')}',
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
              sub:
                  '${summary['new_customers'] ?? 0} ${UiText.t(context, 'baru')} · ${summary['returning_customers'] ?? 0} ${UiText.t(context, 'kembali')}',
            ),
          ];

          Widget metricRow(List<Widget> items) {
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: gap),
                    Expanded(child: items[i]),
                  ],
                ],
              ),
            );
          }

          final metrics = metricsCols == 4
              ? metricRow(metricCards)
              : Column(
                  children: [
                    metricRow(metricCards.sublist(0, 2)),
                    const SizedBox(height: gap),
                    metricRow(metricCards.sublist(2, 4)),
                  ],
                );

          final chartSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionHeader(
                context,
                icon: FluentIcons.bar_chart_vertical,
                title: UiText.t(context, 'Tren pendapatan harian'),
              ),
              _chartBlock(context, daily, maxDaily, currency),
            ],
          );

          final peakSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionHeader(
                context,
                icon: FluentIcons.clock,
                title: UiText.t(context, 'Jam sibuk'),
              ),
              _peakBlock(context, peak),
            ],
          );

          final productsSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionHeader(
                context,
                icon: FluentIcons.shop,
                title: UiText.t(context, 'Produk terlaris'),
              ),
              _productsBlock(context, products, currency),
            ],
          );

          final outletsSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionHeader(
                context,
                icon: FluentIcons.shop,
                title: UiText.t(context, 'Pendapatan per outlet'),
              ),
              _outletsBlock(context, outlets, currency),
            ],
          );

          final footer = Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    FluentIcons.info,
                    size: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '${UiText.t(context, 'Perbandingan periode')}: $_days ${UiText.t(context, 'hari')} '
                    '(${UiText.t(context, _monthKeys[(DateTime.now().month - 1) % 12])})',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );

          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              chartSection,
              if (peak.isNotEmpty) ...[
                const SizedBox(height: 12),
                peakSection,
              ],
            ],
          );
          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              productsSection,
              const SizedBox(height: 12),
              outletsSection,
            ],
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    metrics,
                    const SizedBox(height: 12),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 10),
                          Expanded(child: right),
                        ],
                      )
                    else ...[
                      left,
                      const SizedBox(height: 12),
                      right,
                    ],
                    const SizedBox(height: 10),
                    footer,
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
          const SizedBox(width: 4),
        ],
      ),
      body: content(),
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerHigh => surface;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
