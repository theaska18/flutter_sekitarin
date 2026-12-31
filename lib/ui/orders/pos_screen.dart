// ignore_for_file: unused_element_parameter
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_exception.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/network_status.dart';
import '../common.dart';
import '../../services/thermal_printer_service.dart';
import '../../services/receipt_pdf.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_messenger.dart';
import 'package:flutter/services.dart';

/// Quick walk-in cashier screen. Works offline: paid sales are queued locally
/// and replayed against `POST /orders/pos` when connectivity returns.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.accountId, required this.account});

  final int accountId;
  final Map<String, dynamic> account;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  static const _offlineCodes = {
    'network_error',
    'timeout',
    'tls_error',
    'offline',
  };

  final _search = TextEditingController();
  final _customer = TextEditingController();
  final Map<int, int> _cart = {};
  final List<Map<String, dynamic>> _held = [];
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _pending = [];
  bool _loading = true;
  bool _busy = false;
  String _payment = 'cash';
  String _query = '';
  NetworkStatus? _network;

  String get _currency => '${widget.account['currency_code'] ?? 'IDR'}';
  String get _queueKey => 'sekitar_pos_queue_${widget.accountId}';
  String get _holdKey => 'sekitar_pos_hold_${widget.accountId}';
  String get _lastPrinterKey => 'sekitar_thermal_printer';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final network = context.read<NetworkStatus>();
    if (_network != network) {
      _network?.removeListener(_onNetwork);
      _network = network;
      network.addListener(_onNetwork);
      if (network.online) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncQueue());
      }
    }
  }

  void _onNetwork() {
    if (_network?.online == true) _syncQueue();
  }

  @override
  void dispose() {
    _network?.removeListener(_onNetwork);
    _search.dispose();
    _customer.dispose();
    super.dispose();
  }

  num _priceOf(Map<String, dynamic> service) {
    final price = service['price'] as num? ?? 0;
    final discount = service['discount_price'] as num?;
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return _services.where((service) {
      if (service['is_active'] == false) return false;
      final kind = '${service['kind'] ?? 'service'}';
      if (kind == 'ride') return false;
      if (q.isEmpty) return true;
      final hay =
          '${service['name'] ?? ''} ${service['category'] ?? ''} '
                  '${service['sku'] ?? ''}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  num get _total {
    num total = 0;
    for (final entry in _cart.entries) {
      final service = _services.where((s) => s['service_id'] == entry.key);
      if (service.isEmpty) continue;
      total += _priceOf(service.first) * entry.value;
    }
    return total;
  }

  Future<void> _load() async {
    await _readQueue();
    await _readHeld();
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get(
        'accounts/${widget.accountId}/services',
        query: {'include_inactive': '0'},
        accountId: '${widget.accountId}',
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _services = rows;
        _loading = false;
      });
      await _syncQueue();
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!_offlineCodes.contains(error is ApiException ? error.code : '')) {
        showErrorSnack(context, error);
      }
    }
  }

  Future<void> _readQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _pending = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {
      _pending = [];
    }
  }

  Future<void> _readHeld() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_holdKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _held
          ..clear()
          ..addAll(
            decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
          );
      }
    } catch (_) {}
  }

  Future<void> _writeHeld() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_holdKey, jsonEncode(_held));
  }

  Future<void> _holdCart() async {
    if (_cart.isEmpty || _busy) return;
    final labelController = TextEditingController(text: _customer.text.trim());
    final label = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Tahan pesanan')),
        content: _TField(
          controller: labelController,
          autofocus: true,
          label: UiText.t(dialogContext, 'Nama pesanan'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(labelController.text.trim()),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    labelController.dispose();
    if (label == null || !mounted) return;
    setState(() {
      _held.insert(0, {
        'id': DateTime.now().microsecondsSinceEpoch,
        'label': label.isEmpty ? UiText.t(context, 'Pesanan') : label,
        'cart': {
          for (final entry in _cart.entries) '${entry.key}': entry.value,
        },
        'customer': _customer.text.trim(),
        'payment': _payment,
        'total': _total,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      _cart.clear();
      _customer.clear();
    });
    await _writeHeld();
    if (mounted) {
      showAppToast(context, UiText.t(context, 'Pesanan ditahan.'));
    }
  }

  Future<void> _openHeld() async {
    await _readHeld();
    if (!mounted) return;
    await showAppSheet(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          top: false,
          bottom: false,
          child: _held.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    UiText.t(sheetContext, 'Tidak ada pesanan ditahan.'),
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final item in _held)
                      ListTile(
                        title: Text(
                          '${item['label'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${formatMoney(_currency, item['total'] as num? ?? 0)} · ${timeAgo('${item['created_at'] ?? ''}')}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Button(
                              onPressed: () {
                                final raw = item['cart'];
                                final restored = <int, int>{};
                                if (raw is Map) {
                                  for (final entry in raw.entries) {
                                    final id = int.tryParse('${entry.key}');
                                    final qty =
                                        (entry.value as num?)?.toInt() ?? 0;
                                    if (id != null && qty > 0) {
                                      restored[id] = qty;
                                    }
                                  }
                                }
                                setState(() {
                                  _cart
                                    ..clear()
                                    ..addAll(restored);
                                  _customer.text = '${item['customer'] ?? ''}';
                                  _payment =
                                      '${item['payment'] ?? 'cash'}' ==
                                          'transfer'
                                      ? 'transfer'
                                      : 'cash';
                                });
                                _held.remove(item);
                                _writeHeld();
                                Navigator.of(sheetContext).pop();
                              },
                              child: Text(UiText.t(sheetContext, 'Pulihkan')),
                            ),
                            IconButton(
                              icon: const Icon(FluentIcons.delete, size: 19),
                              onPressed: () {
                                setState(() => _held.remove(item));
                                _writeHeld();
                                setSheetState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _splitBill() async {
    if (_cart.isEmpty) return;
    var people = 2;
    await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final per = people > 0 ? _total / people : _total;
          return AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Split bill')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: people <= 2
                          ? null
                          : () => setDialogState(() => people--),
                      icon: const Icon(FluentIcons.remove),
                    ),
                    Text(
                      '$people ${UiText.t(dialogContext, 'orang')}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      onPressed: people >= 20
                          ? null
                          : () => setDialogState(() => people++),
                      icon: const Icon(FluentIcons.circle_addition),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  UiText.t(dialogContext, 'Per orang'),
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  formatMoney(_currency, per),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${UiText.t(dialogContext, 'Total')}: ${formatMoney(_currency, _total)}',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(UiText.t(dialogContext, 'Tutup')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openShiftReport() async {
    final api = context.read<AuthStore>().api;
    Map<String, dynamic>? report;
    try {
      final data = await api.get(
        'orders/pos/shift',
        accountId: '${widget.accountId}',
      );
      if (data is Map) report = Map<String, dynamic>.from(data);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted || report == null) return;
    final summary = report['summary'] is Map
        ? Map<String, dynamic>.from(report['summary'] as Map)
        : <String, dynamic>{};
    final rows = report['orders'] is List ? report['orders'] as List : const [];
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      maxWidth: 640,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Future<void> refresh() async {
            try {
              final data = await context.read<AuthStore>().api.get(
                'orders/pos/shift',
                accountId: '${widget.accountId}',
              );
              if (data is Map && sheetContext.mounted) {
                setSheetState(() {
                  report = Map<String, dynamic>.from(data);
                });
              }
            } catch (_) {}
          }

          Future<void> voidOrder(Map<String, dynamic> order) async {
            final reason = TextEditingController();
            final ok = await showAppDialog<bool>(
              context: context,
              builder: (dialogContext) => AppAlertDialog(
                title: Text(UiText.t(dialogContext, 'Void transaksi?')),
                content: _TField(
                  controller: reason,
                  label: UiText.t(dialogContext, 'Alasan void'),
                ),
                actions: [
                  Button(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(UiText.t(dialogContext, 'Batal')),
                  ),
                  AppDangerButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: Text(UiText.t(dialogContext, 'Void')),
                  ),
                ],
              ),
            );
            final note = reason.text.trim();
            reason.dispose();
            if (ok != true || !mounted) return;
            try {
              await context.read<AuthStore>().api.post(
                    'orders/pos/${order['order_id']}/void',
                    {'reason': note},
                    '${widget.accountId}',
                  );
              await refresh();
              if (mounted) {
                showAppToast(
                  context,
                  UiText.t(context, 'Transaksi di-void.'),
                );
              }
            } catch (error) {
              if (mounted) showErrorSnack(context, error);
            }
          }

          final sum = report?['summary'] is Map
              ? Map<String, dynamic>.from(report!['summary'] as Map)
              : summary;
          final list = report?['orders'] is List
              ? report!['orders'] as List
              : rows;
          final theme = FluentTheme.of(sheetContext);
          final accent = theme.accentColor.normal;
          final muted = theme.resources.textFillColorSecondary;
          final danger = context.sekitar.danger;
          final cardColor = Color.alphaBlend(
            theme.cardColor,
            theme.resources.solidBackgroundFillColorBase,
          );
          final subColor = Color.alphaBlend(
            theme.resources.controlFillColorDefault,
            cardColor,
          );
          final borderColor = theme.resources.dividerStrokeColorDefault;
          final media = MediaQuery.sizeOf(sheetContext);
          final landscape = media.width > media.height;
          final kb = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final desired = media.height * (landscape ? 0.86 : 0.72);
          final available = media.height * 0.9 - kb;
          final height = desired <= available
              ? desired
              : (available < 220 ? 220.0 : available);
          final bottomPad = 10 + MediaQuery.viewPaddingOf(sheetContext).bottom;

          Widget statRow(List<Widget> cards) {
            final children = <Widget>[];
            for (var i = 0; i < cards.length; i++) {
              if (i > 0) children.add(const SizedBox(width: 6));
              children.add(Expanded(child: cards[i]));
            }
            return Row(children: children);
          }

          final cards = <Widget>[
            _shiftCard(
              sheetContext,
              UiText.t(sheetContext, 'Total'),
              formatMoney(_currency, sum['total'] as num? ?? 0),
              '${sum['orders'] ?? 0} order',
            ),
            _shiftCard(
              sheetContext,
              UiText.t(sheetContext, 'Tunai'),
              formatMoney(_currency, sum['cash_total'] as num? ?? 0),
              '${sum['cash_count'] ?? 0} order',
            ),
            _shiftCard(
              sheetContext,
              UiText.t(sheetContext, 'Transfer'),
              formatMoney(_currency, sum['transfer_total'] as num? ?? 0),
              '${sum['transfer_count'] ?? 0} order',
            ),
            _shiftCard(
              sheetContext,
              UiText.t(sheetContext, 'Void'),
              formatMoney(_currency, sum['void_total'] as num? ?? 0),
              '${sum['void_count'] ?? 0}',
            ),
          ];

          Widget orderCard(Map<String, dynamic> order) {
            final voided = '${order['status']}' == 'cancelled';
            final method = '${order['payment_method']}' == 'cash'
                ? UiText.t(sheetContext, 'Tunai')
                : UiText.t(sheetContext, 'Transfer');
            return Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${order['code'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            decoration: voided
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '$method · ${timeAgo('${order['created_at'] ?? ''}')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatMoney(
                          _currency,
                          order['total'] as num? ?? 0,
                        ),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          decoration: voided
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (voided)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            UiText.t(sheetContext, 'Void'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: danger,
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 28,
                          child: OutlinedButton(
                            onPressed: () => voidOrder(order),
                            style: ButtonStyle(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 8),
                              ),
                              foregroundColor: WidgetStatePropertyAll(danger),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: BorderSide(
                                    color: danger.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                            ),
                            child: Text(
                              UiText.t(sheetContext, 'Void'),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            top: false,
            bottom: false,
            child: SizedBox(
              height: height,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 6, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            FluentIcons.report_document,
                            size: 16,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                UiText.t(sheetContext, 'Laporan shift'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${report?['date'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tooltip(
                          message: UiText.t(sheetContext, 'Muat ulang'),
                          child: IconButton(
                            iconButtonMode: IconButtonMode.small,
                            onPressed: refresh,
                            icon: const Icon(FluentIcons.refresh, size: 17),
                          ),
                        ),
                        IconButton(
                          iconButtonMode: IconButtonMode.small,
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(FluentIcons.cancel, size: 17),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth >= 500) {
                          return statRow(cards);
                        }
                        return Column(
                          children: [
                            statRow(cards.sublist(0, 2)),
                            const SizedBox(height: 6),
                            statRow(cards.sublist(2, 4)),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(),
                  Expanded(
                    child: list.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: subColor,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      FluentIcons.report_document,
                                      size: 21,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    UiText.t(
                                      sheetContext,
                                      'Belum ada transaksi hari ini.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final raw = list[index];
                              if (raw is! Map) return const SizedBox.shrink();
                              return orderCard(
                                Map<String, dynamic>.from(raw),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _shiftCard(
    BuildContext context,
    String label,
    String value,
    String sub,
  ) {
    final scheme = _schemeOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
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
          const SizedBox(height: 1),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Future<void> _saveQueue() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_queueKey, jsonEncode(_pending));
  }

  bool _isOfflineError(Object error) {
    if (error is ApiException) return _offlineCodes.contains(error.code);
    return true;
  }

  Future<void> _syncQueue({bool notify = false}) async {
    if (_pending.isEmpty || _busy) return;
    if (_network?.online == false) return;
    final auth = context.read<AuthStore>();
    final remaining = <Map<String, dynamic>>[];
    var synced = 0;
    for (final item in _pending) {
      try {
        await auth.api.post('orders/pos', item, '${widget.accountId}');
        synced++;
      } catch (error) {
        if (_isOfflineError(error)) {
          remaining.add(item);
        } else {
          // Rejected by the server (e.g. stock/price changed): drop it so the
          // queue cannot loop forever, and surface the failure once.
          if (notify && mounted) showErrorSnack(context, error);
        }
      }
    }
    final stillQueued = _pending.length != synced;
    _pending = remaining;
    if (stillQueued) await _saveQueue();
    if (!mounted) return;
    setState(() {});
    if (notify && synced > 0) {
      showAppToast(
        context,
        UiText.t(context, '{0} transaksi offline tersinkron.', ['$synced']),
      );
    }
  }

  void _add(Map<String, dynamic> service) {
    final id = service['service_id'] as int;
    final track = service['track_stock'] == true;
    final stock = (service['stock_quantity'] as num?)?.toInt() ?? 0;
    final next = (_cart[id] ?? 0) + 1;
    if (track && next > stock) {
      showAppToast(context, UiText.t(context, 'Stok tidak mencukupi.'));
      return;
    }
    setState(() => _cart[id] = next);
  }

  void _remove(Map<String, dynamic> service) {
    final id = service['service_id'] as int;
    final current = _cart[id] ?? 0;
    setState(() {
      if (current <= 1) {
        _cart.remove(id);
      } else {
        _cart[id] = current - 1;
      }
    });
  }

  String _clientRef() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final rand = math.Random().nextInt(1 << 30);
    return '$now-$rand';
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty || _busy) return;
    final items = <Map<String, dynamic>>[
      for (final entry in _cart.entries)
        {'service_id': entry.key, 'quantity': entry.value},
    ];
    final payload = <String, dynamic>{
      'account_id': widget.accountId,
      'items': items,
      'payment_method': _payment,
      'customer_name': _customer.text.trim(),
      'client_ref': _clientRef(),
    };
    final auth = context.read<AuthStore>();
    setState(() => _busy = true);
    Map<String, dynamic>? order;
    var queued = false;
    try {
      final response = await auth.api.post(
        'orders/pos',
        payload,
        '${widget.accountId}',
      );
      if (response['order'] is Map) {
        order = Map<String, dynamic>.from(response['order'] as Map);
      }
    } catch (error) {
      if (_isOfflineError(error)) {
        _pending.add(payload);
        await _saveQueue();
        queued = true;
        order = {
          'order_id': 0,
          'code': 'OFFLINE',
          'items': [
            for (final entry in _cart.entries)
              {
                'name': _serviceName(entry.key),
                'price': _servicePrice(entry.key),
                'quantity': entry.value,
                'subtotal': _servicePrice(entry.key) * entry.value,
              },
          ],
          'total': _total,
          'currency': _currency,
          'payment_method': _payment,
          'payment_status': 'paid',
          'status': 'completed',
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'offline': true,
        };
      } else {
        if (mounted) showErrorSnack(context, error);
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (order != null) {
        _cart.clear();
        _customer.clear();
      }
    });
    if (order == null) return;
    await _showReceipt(order, queued: queued);
    if (queued && mounted) {
      showAppToast(
        context,
        UiText.t(context, 'Tersimpan offline. Akan disinkronkan otomatis.'),
      );
    }
  }

  String _serviceName(int id) {
    for (final service in _services) {
      if (service['service_id'] == id) return '${service['name'] ?? ''}';
    }
    return '#$id';
  }

  num _servicePrice(int id) {
    for (final service in _services) {
      if (service['service_id'] == id) return _priceOf(service);
    }
    return 0;
  }

  Future<void> _showReceipt(
    Map<String, dynamic> order, {
    required bool queued,
  }) async {
    final items = order['items'] is List ? order['items'] as List : const [];
    final printer = await SharedPreferences.getInstance();
    final savedPrinter = printer.getString(_lastPrinterKey);
    if (!mounted) return;
    await showAppDialog(
      context: context,
      builder: (dialogContext) {
        final scheme = _schemeOf(dialogContext);
        return AppAlertDialog(
          title: Row(
            children: [
              Icon(FluentIcons.bill, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  queued
                      ? UiText.t(dialogContext, 'Struk offline')
                      : UiText.t(dialogContext, 'Pembayaran berhasil'),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${order['code'] ?? ''}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_payment == 'cash' ? UiText.t(dialogContext, 'Tunai') : UiText.t(dialogContext, 'Transfer')}'
                    ' · ${UiText.t(dialogContext, 'Lunas')}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final raw in items)
                    if (raw is Map)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${raw['quantity'] ?? 1}x ${raw['name'] ?? ''}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Text(
                              formatMoney(
                                _currency,
                                raw['subtotal'] as num? ?? 0,
                              ),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          UiText.t(dialogContext, 'Total'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        formatMoney(
                          _currency,
                          order['total'] as num? ?? _total,
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _printReceipt(
                  order,
                  savedPrinter: savedPrinter,
                  queued: queued,
                );
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.print, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(dialogContext, 'Cetak')),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _printReceipt(
    Map<String, dynamic> order, {
    required String? savedPrinter,
    required bool queued,
  }) async {
    if (queued || (order['order_id'] as num? ?? 0) <= 0) {
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Struk akan dicetak setelah sinkron.'),
        );
      }
      return;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      await shareOrderReceiptPdf(
        context,
        order: order,
        provider: widget.account,
        items: order['items'] is List ? order['items'] as List : const [],
        currency: _currency,
      );
      return;
    }
    try {
      final printers = await ThermalPrinterService.listPrinters();
      if (!mounted) return;
      if (printers.isEmpty) {
        showErrorSnack(context, UiText.t(context, 'Printer tidak ditemukan.'));
        return;
      }
      final preferred = printers.where((p) => p.address == savedPrinter);
      final device = preferred.isNotEmpty ? preferred.first : printers.first;
      final bytes = _receiptBytes(order);
      await ThermalPrinterService.printBytes(device.address, bytes);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastPrinterKey, device.address);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Struk dicetak.'));
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, UiText.t(context, 'Cetak struk gagal.'));
      }
    }
  }

  Uint8List _receiptBytes(Map<String, dynamic> order) {
    final bytes = <int>[];
    void line(String value, {bool bold = false}) {
      if (bold) bytes.addAll([0x1B, 0x45, 1]);
      bytes.addAll(value.codeUnits.map((c) => c < 128 ? c : 63));
      bytes.addAll([0x0A]);
      if (bold) bytes.addAll([0x1B, 0x45, 0]);
    }

    final provider = '${widget.account['display_name'] ?? ''}';
    bytes.addAll([0x1B, 0x61, 1]);
    line(provider, bold: true);
    bytes.addAll([0x1B, 0x61, 0]);
    line('-' * 32);
    line('${order['code'] ?? ''}');
    final items = order['items'] is List ? order['items'] as List : const [];
    for (final raw in items) {
      if (raw is Map) {
        line('${raw['quantity'] ?? 1}x ${raw['name'] ?? ''}');
        line('   ${formatMoney(_currency, raw['subtotal'] as num? ?? 0)}');
      }
    }
    line('-' * 32);
    line(
      '${UiText.global('Total')}: ${formatMoney(_currency, order['total'] as num? ?? 0)}',
      bold: true,
    );
    line('');
    bytes.addAll([0x1B, 0x64, 3]);
    bytes.addAll([0x1D, 0x56, 66, 0]);
    return Uint8List.fromList(bytes);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final services = _filtered;
    final mediaSize = MediaQuery.sizeOf(context);
    final wide = mediaSize.width >= 800 ||
        (mediaSize.width >= 640 && mediaSize.width > mediaSize.height);
    final grid = GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 188,
        mainAxisExtent: 88,
        crossAxisSpacing: 7,
        mainAxisSpacing: 7,
      ),
      itemCount: services.length,
      itemBuilder: (context, index) {
        final service = services[index];
        final id = service['service_id'] as int;
        final qty = _cart[id] ?? 0;
        final track = service['track_stock'] == true;
        final stock = (service['stock_quantity'] as num?)?.toInt() ?? 0;
        final soldOut = track && stock <= 0;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
              width: 0.5,
            ),
          ),
          child: GestureDetector(
            onTap: soldOut ? null : () => _add(service),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${service['name'] ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.2,
                      height: 1.12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatMoney(_currency, _priceOf(service)),
                        style: TextStyle(
                          fontSize: 12.3,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      SizedBox(
                        height: 24,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                soldOut
                                    ? UiText.t(context, 'Stok habis')
                                    : track
                                    ? '${UiText.t(context, 'Stok')} $stock'
                                    : '${service['category'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: soldOut
                                      ? scheme.error
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (qty > 0) ...[
                              _stepButton(
                                icon: FluentIcons.remove,
                                onTap: () => _remove(service),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  '$qty',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              _stepButton(
                                icon: FluentIcons.add,
                                onTap: soldOut ? null : () => _add(service),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    Widget payloadChip(String value, String label) {
      final selected = _payment == value;
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: ToggleButton(
          checked: selected,
          onChanged: (_) => setState(() => _payment = value),
          child: Text(
            UiText.t(context, label),
            style: const TextStyle(fontSize: 11),
          ),
        ),
      );
    }

    final cartPanel = Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(
          top: wide
              ? BorderSide.none
              : BorderSide(color: scheme.outlineVariant),
          left: wide
              ? BorderSide(color: scheme.outlineVariant)
              : BorderSide.none,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: _TField(
                controller: _customer,
                style: const TextStyle(fontSize: 12.5),
                placeholder: UiText.t(context, 'Nama pelanggan (opsional)'),
                prefixIcon: const Icon(FluentIcons.contact, size: 17),
              ),
            ),
            if (_cart.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    Icon(
                      FluentIcons.shopping_cart,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      UiText.t(context, 'Keranjang kosong'),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 74),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(8, 5, 8, 0),
                  children: [
                    for (final entry in _cart.entries)
                      _cartRow(entry.key, entry.value, scheme),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        UiText.t(context, 'Total'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatMoney(_currency, _total),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      payloadChip('cash', 'Tunai'),
                      payloadChip('transfer', 'Transfer'),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      OutlinedButton(
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                        ),
                        onPressed: _cart.isEmpty || _busy ? null : _holdCart,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.circle_pause, size: 15),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(context, 'Tahan'),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      OutlinedButton(
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                        ),
                        onPressed: _cart.isEmpty || _busy ? null : _splitBill,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.branch_fork, size: 15),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(context, 'Split bill'),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: FilledButton(
                            onPressed: _cart.isEmpty || _busy
                                ? null
                                : _checkout,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _busy
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: ProgressRing(strokeWidth: 2),
                                      )
                                    : const Icon(
                                        FluentIcons.payment_card,
                                        size: 17,
                                      ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${UiText.t(context, 'Bayar')} · ${formatMoney(_currency, _total)}',
                                      maxLines: 1,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    Widget searchBar() => Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: _TField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            style: const TextStyle(fontSize: 13),
            placeholder: UiText.t(context, 'Cari produk'),
            prefixIcon: const Icon(FluentIcons.search, size: 17),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    iconButtonMode: IconButtonMode.small,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(EdgeInsets.zero),
                    ),
                    icon: Icon(
                      FluentIcons.clear,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
        );

    Widget offlineBanner() {
      if (_network?.online != false) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(8, 5, 8, 0),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          UiText.t(context, 'Mode offline: transaksi disimpan lokal.'),
          style: TextStyle(fontSize: 11, color: scheme.onErrorContainer),
        ),
      );
    }

    Widget emptyProducts() {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _query.trim().isEmpty
                      ? FluentIcons.package
                      : FluentIcons.search,
                  size: 22,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                UiText.t(context, 'Produk tidak ditemukan'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_query.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: OutlinedButton(
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.clear, size: 15),
                        const SizedBox(width: 5),
                        Text(
                          UiText.t(context, 'Hapus filter'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final products = services.isEmpty ? emptyProducts() : grid;

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(UiText.t(context, 'Kasir')),
            if (_pending.isNotEmpty)
              Text(
                '${_pending.length} ${UiText.t(context, 'menunggu sinkron')}',
                style: const TextStyle(fontSize: 10.5),
              ),
          ],
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Pesanan ditahan'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _openHeld,
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(FluentIcons.playlist_music, size: 18),
                  if (_held.isNotEmpty)
                    Positioned(
                      top: -5,
                      right: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: FluentTheme.of(context).accentColor.normal,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_held.length}',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: FluentTheme.of(
                              context,
                            ).accentColor.basedOnLuminance(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Laporan shift'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _openShiftReport,
              icon: const Icon(FluentIcons.report_document, size: 18),
            ),
          ),
          if (_pending.isNotEmpty)
            Button(
              onPressed: () => _syncQueue(notify: true),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.sync, size: 17),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Sinkron')),
                ],
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          searchBar(),
                          offlineBanner(),
                          Expanded(child: products),
                        ],
                      ),
                    ),
                    SizedBox(width: 320, child: cartPanel),
                  ],
                )
              : Column(
                  children: [
                    searchBar(),
                    offlineBanner(),
                    Expanded(child: products),
                    cartPanel,
                  ],
                ),
    );
  }

  Widget _stepButton({required IconData icon, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: _schemeOf(context).primaryContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          icon,
          size: 14,
          color: _schemeOf(context).onPrimaryContainer,
        ),
      ),
    );
  }

  Widget _cartRow(int id, int qty, _LocalScheme scheme) {
    final service = _services.where((s) => s['service_id'] == id).toList();
    final name = service.isEmpty ? '#$id' : '${service.first['name'] ?? ''}';
    final price = service.isEmpty ? 0 : _priceOf(service.first);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  formatMoney(_currency, price * qty),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          _stepButton(
            icon: FluentIcons.remove,
            onTap: () {
              setState(() {
                if (qty <= 1) {
                  _cart.remove(id);
                } else {
                  _cart[id] = qty - 1;
                }
              });
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$qty',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _stepButton(
            icon: FluentIcons.add,
            onTap: () {
              final matched = service.isEmpty ? null : service.first;
              if (matched != null) _add(matched);
            },
          ),
        ],
      ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => Color.alphaBlend(
        _t.accentColor.normal.withValues(alpha: 0.16),
        surface,
      );
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        _t.cardColor,
        _t.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainer => surface;
  Color get surfaceContainerLow => surface;
  Color get surfaceContainerHigh => surface;
  Color get surfaceContainerHighest => Color.alphaBlend(
        _t.resources.controlFillColorDefault,
        surface,
      );
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prefixIcon != null) prefixIcon!,
                  if (prefixText != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 2, end: 4),
                      child: Text(prefixText!),
                    ),
                ],
              ),
            ),
      suffix: suffixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: suffixIcon,
            ),
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
