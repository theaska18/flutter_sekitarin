import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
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
import 'api_keys_screen.dart';

/// Business webhooks for external integrations (orders/payments/self-order).
class WebhooksScreen extends StatefulWidget {
  const WebhooksScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<WebhooksScreen> createState() => _WebhooksScreenState();
}

class _WebhooksScreenState extends State<WebhooksScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _hooks = [];
  List<String> _available = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('accounts/${widget.accountId}/webhooks', accountId: '${widget.accountId}');
      if (!mounted) return;
      setState(() {
        _hooks = (data['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _available = (data['available_events'] as List? ?? [])
            .map((e) => '$e')
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final url = TextEditingController();
    final chosen = <String>{'order.created', 'order.completed', 'payment.paid'};
    final events = _available.where((e) => e != 'test').toList();
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Tambah webhook')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('https://...', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: url,
                  keyboardType: TextInputType.url,
                  autofocus: true,
                ),
                const SizedBox(height: 8),
                Text(_t('Event yang dikirim'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                for (final e in events)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Checkbox(
                      checked: chosen.contains(e),
                      onChanged: (v) {
                        setDialogState(() {
                          if (v == true) {
                            chosen.add(e);
                          } else {
                            chosen.remove(e);
                          }
                        });
                      },
                    ),
                    title: Text(e, style: const TextStyle(fontSize: 12)),
                    onPressed: () {
                      setDialogState(() {
                        if (chosen.contains(e)) {
                          chosen.remove(e);
                        } else {
                          chosen.add(e);
                        }
                      });
                    },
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
      ),
    );
    final urlText = url.text.trim();
    final chosenEvents = chosen.toList();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    url.dispose();
    if (ok != true || !mounted) return;
    if (urlText.isEmpty || chosenEvents.isEmpty) {
      showErrorSnack(context, _t('URL dan minimal satu event wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/webhooks',
        {'url': urlText, 'events': chosenEvents},
        '${widget.accountId}',
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _delete(Map<String, dynamic> hook) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Hapus webhook?')),
        content: Text('${hook['url'] ?? ''}'),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('webhooks/${hook['webhook_id']}', accountId: '${widget.accountId}');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _rotateSecret(Map<String, dynamic> hook) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Rotasi secret webhook? Integrasi lama harus memakai secret baru.')),
        content: Text('${hook['url'] ?? ''}',
            style: const TextStyle(fontSize: 12)),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Rotasi secret')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
            'webhooks/${hook['webhook_id']}/rotate-secret',
            {},
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, _t('Secret webhook diperbarui.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openDeliveries(Map<String, dynamic> hook) async {
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WebhookDeliveriesSheet(
        accountId: widget.accountId,
        hook: hook,
      ),
    );
    if (mounted) _load();
  }

  Future<void> _test(Map<String, dynamic> hook) async {
    try {
      await context
          .read<AuthStore>()
          .api
          .post('webhooks/${hook['webhook_id']}/test', {},
              '${widget.accountId}');
      if (mounted) {
        showAppToast(context, _t('Tes webhook masuk antrean.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(_t('Integrasi & webhook'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Tooltip(
            message: _t('API key partner'),
            child: IconButton(
              icon: const Icon(FluentIcons.lock),
              onPressed: () => Navigator.of(context).push(
                FluentPageRoute<void>(
                  builder: (_) => ApiKeysScreen(
                    accountId: widget.accountId,
                    accountName: widget.accountName,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FilledButton(
        onPressed: _loading ? null : _add,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.add_link, size: 18),
            const SizedBox(width: 6),
            Text(_t('Tambah webhook')),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                children: [
                  Text(
                    _t('Kirim event order, pembayaran, dan self-order ke sistem lain dengan tanda tangan HMAC-SHA256.'),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  if (_hooks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          _t('Belum ada webhook.'),
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._hooks.map((h) {
                      final active = h['active'] == true;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: EdgeInsets.zero,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openDeliveries(h),
                          child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    active ? FluentIcons.link : FluentIcons.remove_link,
                                    size: 18,
                                    color: active ? scheme.primary : scheme.outline,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${h['url'] ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (h['events'] as List? ?? []).join(', '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  Button(
                                    onPressed: () => _openDeliveries(h),
                                    child: Text(_t('Riwayat pengiriman'),
                                        style: const TextStyle(fontSize: 10.5)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Secret: ${h['secret'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  Tooltip(
                                    message: _t('Salin'),
                                    child: IconButton(
                                      icon: const Icon(FluentIcons.copy, size: 16),
                                      onPressed: () async {
                                        await Clipboard.setData(ClipboardData(
                                            text: '${h['secret'] ?? ''}'));
                                        if (context.mounted) {
                                          showAppToast(context,
                                              UiText.t(context, 'Kode disalin.'));
                                        }
                                      },
                                    ),
                                  ),
                                  Button(
                                    onPressed: () => _test(h),
                                    child: Text(_t('Uji'),
                                        style: const TextStyle(fontSize: 11)),
                                  ),
                                  Tooltip(
                                    message: _t('Rotasi secret'),
                                    child: IconButton(
                                      icon: const Icon(FluentIcons.lock, size: 17),
                                      onPressed: () => _rotateSecret(h),
                                    ),
                                  ),
                                  Tooltip(
                                    message: UiText.t(context, 'Hapus'),
                                    child: IconButton(
                                      icon: const Icon(FluentIcons.delete, size: 18),
                                      onPressed: () => _delete(h),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}


class _WebhookDeliveriesSheet extends StatefulWidget {
  const _WebhookDeliveriesSheet({
    required this.accountId,
    required this.hook,
  });

  final int accountId;
  final Map<String, dynamic> hook;

  @override
  State<_WebhookDeliveriesSheet> createState() =>
      _WebhookDeliveriesSheetState();
}

class _WebhookDeliveriesSheetState extends State<_WebhookDeliveriesSheet> {
  bool _loading = true;
  List<Map<String, dynamic>> _deliveries = [];
  final Set<int> _resending = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'webhooks/${widget.hook['webhook_id']}',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _deliveries = (data['deliveries'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _redeliver(Map<String, dynamic> delivery) async {
    final id = delivery['delivery_id'];
    if (id is! int) return;
    setState(() => _resending.add(id));
    try {
      await context.read<AuthStore>().api.post(
            'webhooks/${widget.hook['webhook_id']}/deliveries/$id/redeliver',
            {},
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, _t('Kirim ulang masuk antrean.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _resending.remove(id));
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'delivered':
        return _t('Terkirim');
      case 'pending':
        return _t('Tertunda');
      default:
        return _t('Gagal');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 10 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _t('Riwayat pengiriman'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Tooltip(
                    message: _t('Muat ulang'),
                    child: IconButton(
                      icon: const Icon(FluentIcons.refresh, size: 18),
                      onPressed: _load,
                    ),
                  ),
                ],
              ),
              Text(
                '${widget.hook['url'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: ProgressRing()),
                )
              else if (_deliveries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      _t('Belum ada pengiriman.'),
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _deliveries.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final d = _deliveries[index];
                      final status = '${d['status'] ?? ''}';
                      final ok = status == 'delivered';
                      final failed = status == 'failed';
                      final id = d['delivery_id'];
                      final resending = id is int && _resending.contains(id);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              ok
                                  ? FluentIcons.check_mark
                                  : failed
                                      ? FluentIcons.error
                                      : FluentIcons.clock,
                              size: 18,
                              color: ok
                                  ? scheme.primary
                                  : failed
                                      ? scheme.error
                                      : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${d['event'] ?? ''}',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${_statusLabel(status)} · ${d['attempts'] ?? 0}x'
                                    '${d['response_code'] != null ? ' · HTTP ${d['response_code']}' : ''}',
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: scheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Button(
                              onPressed: resending
                                  ? null
                                  : () => _redeliver(d),
                              child: Text(
                                _t('Kirim ulang'),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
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
