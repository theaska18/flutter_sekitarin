import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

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
  Object? _error;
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

  Future<void> _load({bool silent = false}) async {
    final api = context.read<AuthStore>().api;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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
        _cashback =
            (config['loyalty_cashback_percent'] as num?)?.toDouble() ?? 0;
        _tiers = tiers;
        _customers = customers;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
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
        showAppToast(
          context,
          UiText.t(context, 'Pengaturan loyalty disimpan.'),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      await _load(silent: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _fieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _dialogField({
    required BuildContext context,
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    IconData? icon,
    String? errorText,
    ValueChanged<String>? onChanged,
  }) {
    final scheme = _Scheme(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(context, label),
        TextBox(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          prefix: icon == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  child: Icon(icon, size: 15),
                ),
          suffix: errorText == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Icon(
                    FluentIcons.error_badge,
                    size: 15,
                    color: scheme.error,
                  ),
                ),
          onChanged: onChanged == null ? null : (_) => onChanged(''),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              errorText,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
      ],
    );
  }

  Future<void> _addReward() async {
    final name = TextEditingController();
    final desc = TextEditingController();
    final cost = TextEditingController(text: '100');
    final stock = TextEditingController();
    String? nameError;
    String? costError;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Row(
            children: [
              Icon(
                FluentIcons.giftbox,
                size: 18,
                color: FluentTheme.of(dialogContext).accentColor.normal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Tambah hadiah'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Builder(
            builder: (context) {
              final media = MediaQuery.sizeOf(dialogContext);
              final landscape = media.width > media.height;
              final nameField = _dialogField(
                context: dialogContext,
                label: UiText.t(dialogContext, 'Nama hadiah'),
                controller: name,
                icon: FluentIcons.giftbox,
                errorText: nameError,
                onChanged: (_) {
                  if (nameError != null) {
                    setDialogState(() => nameError = null);
                  }
                },
              );
              final descField = _dialogField(
                context: dialogContext,
                label: UiText.t(dialogContext, 'Deskripsi (opsional)'),
                controller: desc,
                icon: FluentIcons.edit,
              );
              final costField = _dialogField(
                context: dialogContext,
                label: UiText.t(dialogContext, 'Poin dibutuhkan'),
                controller: cost,
                keyboardType: TextInputType.number,
                icon: FluentIcons.badge,
                errorText: costError,
                onChanged: (_) {
                  if (costError != null) {
                    setDialogState(() => costError = null);
                  }
                },
              );
              final stockField = _dialogField(
                context: dialogContext,
                label: UiText.t(dialogContext, 'Stok (opsional)'),
                controller: stock,
                keyboardType: TextInputType.number,
                icon: FluentIcons.package,
              );
              if (landscape) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          nameField,
                          const SizedBox(height: 10),
                          descField,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          costField,
                          const SizedBox(height: 10),
                          stockField,
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  nameField,
                  const SizedBox(height: 10),
                  descField,
                  const SizedBox(height: 10),
                  costField,
                  const SizedBox(height: 10),
                  stockField,
                ],
              );
            },
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () {
                final parsedCost = int.tryParse(cost.text.trim());
                final invalidCost = parsedCost == null || parsedCost < 1;
                if (name.text.trim().isEmpty || invalidCost) {
                  setDialogState(() {
                    if (name.text.trim().isEmpty) {
                      nameError = UiText.t(
                        dialogContext,
                        'Nama hadiah wajib diisi.',
                      );
                    }
                    if (invalidCost) {
                      costError = UiText.t(
                        dialogContext,
                        'Poin dibutuhkan minimal 1.',
                      );
                    }
                  });
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    final body = {
      'name': name.text.trim(),
      'description': desc.text.trim(),
      'points_cost': int.tryParse(cost.text.trim()) ?? 0,
      if (stock.text.trim().isNotEmpty)
        'stock': int.tryParse(stock.text.trim()),
    };
    name.dispose();
    desc.dispose();
    cost.dispose();
    stock.dispose();
    if (saved != true || !mounted || '${body['name']}'.isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/loyalty/rewards',
            body,
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Hadiah ditambahkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteReward(Map<String, dynamic> reward) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus hadiah?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${reward['name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              UiText.t(
                dialogContext,
                'Hadiah akan dihapus dari daftar penukaran.',
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'accounts/${widget.accountId}/loyalty/rewards/${reward['reward_id']}',
            accountId: '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Hadiah dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _stepButton({
    required BuildContext context,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final scheme = _Scheme(context);
    return SizedBox(
      width: 30,
      height: 30,
      child: Button(
        onPressed: enabled ? onTap : null,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          backgroundColor: WidgetStatePropertyAll(scheme.surface),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.isDisabled
                ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                : scheme.onSurface,
          ),
        ),
        child: Icon(icon, size: 13),
      ),
    );
  }

  Widget _stepperRow({
    required BuildContext context,
    required String label,
    required String value,
    required bool canDecrease,
    required bool canIncrease,
    required VoidCallback onDecrease,
    required VoidCallback onIncrease,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _stepButton(
          context: context,
          icon: FluentIcons.remove,
          enabled: !_busy && canDecrease,
          onTap: onDecrease,
        ),
        SizedBox(
          width: 42,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _stepButton(
          context: context,
          icon: FluentIcons.add,
          enabled: !_busy && canIncrease,
          onTap: onIncrease,
        ),
      ],
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? count,
    Widget? action,
  }) {
    final scheme = _Scheme(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 5),
            Text(
              count,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const Spacer(),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _emptyCard(
    BuildContext context, {
    required IconData icon,
    required String message,
    String? ctaLabel,
    VoidCallback? onCta,
  }) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (ctaLabel != null && onCta != null) ...[
            const SizedBox(height: 9),
            SizedBox(
              height: 34,
              child: FilledButton(
                onPressed: _busy ? null : onCta,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.add, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      ctaLabel,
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
    );
  }

  Widget _configCard(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.medal,
                  size: 16,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      UiText.t(context, 'Aktifkan poin loyalty'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      UiText.t(
                        context,
                        'Pelanggan mendapat poin dari order selesai dan bisa memakainya di checkout.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: ProgressRing(strokeWidth: 2),
                )
              else
                ToggleSwitch(
                  checked: _enabled,
                  onChanged: (value) => _save(enabled: value),
                ),
            ],
          ),
          const SizedBox(height: 9),
          const Divider(),
          const SizedBox(height: 8),
          _stepperRow(
            context: context,
            label: UiText.t(context, 'Poin per 100 belanja'),
            value: '$_rate',
            canDecrease: _rate > 0,
            canIncrease: _rate < 100,
            onDecrease: () => _save(rate: _rate - 1),
            onIncrease: () => _save(rate: _rate + 1),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.06),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    FluentIcons.info,
                    size: 12,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    UiText.t(
                      context,
                      'Contoh: 1 poin per 100 berarti belanja 100.000 memberi 1.000 poin (1 poin = 1 mata uang).',
                    ),
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.3,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          _stepperRow(
            context: context,
            label: UiText.t(context, 'Cashback poin (%)'),
            value: '${_cashback.round()}%',
            canDecrease: _cashback > 0,
            canIncrease: _cashback < 50,
            onDecrease: () => _save(cashback: _cashback - 1),
            onIncrease: () => _save(cashback: _cashback + 1),
          ),
          if (_tiers.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final tier in _tiers)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.06),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Text(
                      '${tier['name']} · ${tier['min_points']}+ · +${tier['bonus_percent']}%',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _rewardsSection(BuildContext context) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.giftbox,
          title: UiText.t(context, 'Hadiah loyalty'),
          count: _rewards.isNotEmpty ? '(${_rewards.length})' : null,
          action: _rewards.isEmpty
              ? null
              : SizedBox(
                  height: 30,
                  child: Button(
                    onPressed: _busy ? null : _addReward,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8),
                      ),
                      backgroundColor: WidgetStatePropertyAll(
                        Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.1),
                          scheme.surfaceContainerHigh,
                        ),
                      ),
                      foregroundColor: WidgetStatePropertyAll(scheme.primary),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.add, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          UiText.t(context, 'Tambah hadiah'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (_rewards.isEmpty)
          _emptyCard(
            context,
            icon: FluentIcons.giftbox,
            message: UiText.t(context, 'Belum ada hadiah.'),
            ctaLabel: UiText.t(context, 'Tambah hadiah'),
            onCta: _addReward,
          )
        else
          Column(
            children: [
              for (var i = 0; i < _rewards.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _rewardCard(context, _rewards[i]),
              ],
            ],
          ),
      ],
    );
  }

  Widget _rewardCard(BuildContext context, Map<String, dynamic> reward) {
    final scheme = _Scheme(context);
    final description = '${reward['description'] ?? ''}'.trim();
    final hasStock = reward['stock'] != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 8, 4, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              FluentIcons.giftbox,
              size: 15,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${reward['name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.12),
                          scheme.surfaceContainerHigh,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        UiText.t(
                          context,
                          '{0} poin',
                          ['${reward['points_cost'] ?? 0}'],
                        ),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    if (hasStock)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          UiText.t(
                            context,
                            'Stok {0}',
                            ['${reward['stock']}'],
                          ),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Hapus'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _deleteReward(reward),
              icon: Icon(
                FluentIcons.delete,
                size: 15,
                color: scheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _redemptionsSection(BuildContext context) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.history,
          title: UiText.t(context, 'Penukaran terbaru'),
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (var i = 0; i < _redemptions.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    child: Container(
                      height: 1,
                      color: scheme.outlineVariant,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_redemptions[i]['reward_name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${_redemptions[i]['code'] ?? ''} · ${_redemptions[i]['customer_name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            scheme.primary.withValues(alpha: 0.1),
                            scheme.surfaceContainerHigh,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          UiText.t(
                            context,
                            '{0} poin',
                            ['${_redemptions[i]['points'] ?? 0}'],
                          ),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _customersSection(BuildContext context) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          context,
          icon: FluentIcons.trophy,
          title: UiText.t(context, 'Pelanggan dengan poin terbanyak'),
        ),
        if (_customers.isEmpty)
          _emptyCard(
            context,
            icon: FluentIcons.people,
            message: UiText.t(context, 'Belum ada pelanggan dengan poin.'),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _customers.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      child: Container(
                        height: 1,
                        color: scheme.outlineVariant,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              scheme.primary.withValues(alpha: 0.14),
                              scheme.surfaceContainerHigh,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${_customers[i]['display_name'] ?? '?'}'
                                .characters
                                .first
                                .toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_customers[i]['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if ('${_customers[i]['email'] ?? ''}'
                                  .trim()
                                  .isNotEmpty)
                                Text(
                                  '${_customers[i]['email']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              scheme.primary.withValues(alpha: 0.12),
                              scheme.surfaceContainerHigh,
                            ),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            UiText.t(
                              context,
                              '{0} poin',
                              ['${_customers[i]['points'] ?? 0}'],
                            ),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                onPressed: () => _load(),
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

    Widget content() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 720 &&
              (constraints.maxWidth > constraints.maxHeight ||
                  constraints.maxWidth >= 900);
          final stacked = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _rewardsSection(context),
              if (_redemptions.isNotEmpty) ...[
                const SizedBox(height: 12),
                _redemptionsSection(context),
              ],
              const SizedBox(height: 12),
              _customersSection(context),
            ],
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _configCard(context)),
                          const SizedBox(width: 10),
                          Expanded(child: stacked),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _configCard(context),
                          const SizedBox(height: 12),
                          stacked,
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
              ? UiText.t(context, 'Loyalty pelanggan')
              : '${UiText.t(context, 'Loyalty pelanggan')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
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
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerHigh => surface;
  Color get surfaceContainerHighest => Color.alphaBlend(
        theme.resources.controlFillColorDefault,
        surface,
      );
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Brightness get brightness => theme.brightness;
}
