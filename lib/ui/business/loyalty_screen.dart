import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Loyalty/points configuration for a business account plus top customers.
class LoyaltyScreen extends StatefulWidget {
  const LoyaltyScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<LoyaltyScreen> createState() => _LoyaltyScreenState();
}

class _LoyaltyScreenState extends State<LoyaltyScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _enabled = false;
  int _rate = 1;
  double _cashback = 0;
  List<Map<String, dynamic>> _tiers = [];
  List<Map<String, dynamic>> _rewards = [];
  List<Map<String, dynamic>> _redemptions = [];
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final data = await api.get(
            'accounts/${widget.accountId}/loyalty',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      final config = data is Map && data['config'] is Map
          ? Map<String, dynamic>.from(data['config'] as Map)
          : <String, dynamic>{};
      final customers = data is Map && data['customers'] is List
          ? (data['customers'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final tiers = data is Map && data['tiers'] is List
          ? (data['tiers'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      List<Map<String, dynamic>> rewards = [];
      List<Map<String, dynamic>> redemptions = [];
      try {
        final rData = await api.get(
              'accounts/${widget.accountId}/loyalty/rewards',
              accountId: '${widget.accountId}',
            );
        if (rData is Map && rData['data'] is List) {
          rewards = (rData['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        final redData = await api.get(
              'accounts/${widget.accountId}/loyalty/redemptions',
              accountId: '${widget.accountId}',
            );
        if (redData is Map && redData['data'] is List) {
          redemptions = (redData['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _rewards = rewards;
        _redemptions = redemptions;
        _enabled = config['loyalty_enabled'] == true;
        _rate = (config['loyalty_points_per_100'] as num?)?.toInt() ?? 1;
        _cashback = (config['loyalty_cashback_percent'] as num?)?.toDouble() ?? 0;
        _tiers = tiers;
        _customers = customers;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _save({bool? enabled, int? rate, double? cashback}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      if (enabled != null) _enabled = enabled;
      if (rate != null) _rate = rate;
      if (cashback != null) _cashback = cashback;
    });
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/loyalty',
            {
              'loyalty_enabled': _enabled,
              'loyalty_points_per_100': _rate.clamp(0, 100),
              'loyalty_cashback_percent': _cashback.clamp(0, 50),
            },
            '${widget.accountId}',
          );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Pengaturan loyalty disimpan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addReward() async {
    final name = TextEditingController();
    final desc = TextEditingController();
    final cost = TextEditingController(text: '100');
    final stock = TextEditingController();
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Tambah hadiah')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _labeledField(
                UiText.t(dialogContext, 'Nama hadiah'),
                name,
              ),
              const SizedBox(height: 8),
              _labeledField(
                UiText.t(dialogContext, 'Deskripsi (opsional)'),
                desc,
              ),
              const SizedBox(height: 8),
              _labeledField(
                UiText.t(dialogContext, 'Poin dibutuhkan'),
                cost,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              _labeledField(
                UiText.t(dialogContext, 'Stok (opsional)'),
                stock,
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    final body = {
      'name': name.text.trim(),
      'description': desc.text.trim(),
      'points_cost': int.tryParse(cost.text) ?? 0,
      if (stock.text.trim().isNotEmpty)
        'stock': int.tryParse(stock.text),
    };
    name.dispose();
    desc.dispose();
    cost.dispose();
    stock.dispose();
    if (saved != true || !mounted || '${body['name']}'.isEmpty) return;
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/loyalty/rewards',
            body,
            '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteReward(Map<String, dynamic> reward) async {
    try {
      await context.read<AuthStore>().api.delete(
            'accounts/${widget.accountId}/loyalty/rewards/${reward['reward_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Loyalty pelanggan')
              : '${UiText.t(context, 'Loyalty pelanggan')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            UiText.t(context, 'Aktifkan poin loyalty'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            UiText.t(
                              context,
                              'Pelanggan mendapat poin dari order selesai dan bisa memakainya di checkout.',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: ToggleSwitch(
                            checked: _enabled,
                            onChanged: _busy
                                ? null
                                : (value) => _save(enabled: value),
                          ),
                          onPressed: _busy
                              ? null
                              : () => _save(enabled: !_enabled),
                        ),
                        const Divider(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                UiText.t(context, 'Poin per 100 belanja'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            IconButton(
                              onPressed: _busy || _rate <= 0
                                  ? null
                                  : () => _save(rate: _rate - 1),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            SizedBox(
                              width: 32,
                              child: Text(
                                '$_rate',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              onPressed:
                                  _busy || _rate >= 100 ? null : () => _save(rate: _rate + 1),
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                        Text(
                          UiText.t(
                            context,
                            'Contoh: 1 poin per 100 berarti belanja 100.000 memberi 1.000 poin (1 poin = 1 mata uang).',
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Divider(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                UiText.t(context, 'Cashback poin (%)'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            IconButton(
                              onPressed: _busy || _cashback <= 0
                                  ? null
                                  : () => _save(cashback: _cashback - 1),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            SizedBox(
                              width: 46,
                              child: Text(
                                '${_cashback.round()}%',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              onPressed: _busy || _cashback >= 50
                                  ? null
                                  : () => _save(cashback: _cashback + 1),
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                        if (_tiers.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tier in _tiers)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: scheme.outline),
                                  ),
                                  child: Text(
                                    '${tier['name']} · ${tier['min_points']}+ · +${tier['bonus_percent']}%',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        UiText.t(context, 'Hadiah loyalty'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Button(
                      onPressed: _addReward,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add, size: 17),
                          const SizedBox(width: 6),
                          Text(UiText.t(context, 'Tambah hadiah')),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_rewards.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      UiText.t(context, 'Belum ada hadiah.'),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Card(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final reward in _rewards)
                          ListTile(
                            title: Text(
                              '${reward['name'] ?? ''}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              [
                                '${reward['points_cost'] ?? 0} poin',
                                if (reward['stock'] != null)
                                  'stok ${reward['stock']}',
                                if ('${reward['description'] ?? ''}'
                                    .trim()
                                    .isNotEmpty)
                                  '${reward['description']}',
                              ].join(' · '),
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: IconButton(
                              onPressed: () => _deleteReward(reward),
                              icon: Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: scheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_redemptions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    UiText.t(context, 'Penukaran terbaru'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Card(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final item in _redemptions)
                          ListTile(
                            title: Text(
                              '${item['reward_name'] ?? ''}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            subtitle: Text(
                              '${item['code'] ?? ''} · ${item['customer_name'] ?? ''}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: Text(
                              '${item['points'] ?? 0} poin',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  UiText.t(context, 'Pelanggan dengan poin terbanyak'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                if (_customers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: Text(
                        UiText.t(context, 'Belum ada pelanggan dengan poin.'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  )
                else
                  Card(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final customer in _customers)
                          ListTile(
                            leading: Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${customer['display_name'] ?? '?'}'
                                    .characters
                                    .first
                                    .toUpperCase(),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                            title: Text(
                              '${customer['display_name'] ?? ''}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              '${customer['email'] ?? ''}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: Text(
                              '${customer['points'] ?? 0}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

Widget _labeledField(
  String label,
  TextEditingController controller, {
  String? hint,
  TextInputType? keyboardType,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      TextBox(
        controller: controller,
        placeholder: hint,
        keyboardType: keyboardType,
      ),
    ],
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
