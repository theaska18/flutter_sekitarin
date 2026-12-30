import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Tambah webhook')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'https://...',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(_t('Event yang dikirim'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                for (final e in events)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: chosen.contains(e),
                    title: Text(e, style: const TextStyle(fontSize: 12)),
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
              ],
            ),
          ),
          actions: [
            TextButton(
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Hapus webhook?')),
        content: Text('${hook['url'] ?? ''}'),
        actions: [
          TextButton(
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Rotasi secret webhook? Integrasi lama harus memakai secret baru.')),
        content: Text('${hook['url'] ?? ''}',
            style: const TextStyle(fontSize: 12)),
        actions: [
          TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Secret webhook diperbarui.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openDeliveries(Map<String, dynamic> hook) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Tes webhook masuk antrean.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Integrasi & webhook')),
        actions: [
          IconButton(
            tooltip: _t('API key partner'),
            icon: const Icon(Icons.vpn_key_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ApiKeysScreen(
                  accountId: widget.accountId,
                  accountName: widget.accountName,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _add,
        icon: const Icon(Icons.add_link, size: 18),
        label: Text(_t('Tambah webhook')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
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
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _openDeliveries(h),
                          child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    active ? Icons.link : Icons.link_off,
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
                                  TextButton(
                                    onPressed: () => _openDeliveries(h),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      minimumSize: const Size(0, 30),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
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
                                  IconButton(
                                    tooltip: _t('Salin'),
                                    icon: const Icon(Icons.copy, size: 16),
                                    onPressed: () async {
                                      await Clipboard.setData(ClipboardData(
                                          text: '${h['secret'] ?? ''}'));
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                              content: Text(UiText.t(
                                                  context, 'Kode disalin.'))),
                                        );
                                      }
                                    },
                                  ),
                                  TextButton(
                                    onPressed: () => _test(h),
                                    child: Text(_t('Uji'),
                                        style: const TextStyle(fontSize: 11)),
                                  ),
                                  IconButton(
                                    tooltip: _t('Rotasi secret'),
                                    icon: const Icon(Icons.key_outlined, size: 17),
                                    onPressed: () => _rotateSecret(h),
                                  ),
                                  IconButton(
                                    tooltip: UiText.t(context, 'Hapus'),
                                    icon: const Icon(Icons.delete_outline, size: 18),
                                    onPressed: () => _delete(h),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Kirim ulang masuk antrean.'))),
        );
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
    final scheme = Theme.of(context).colorScheme;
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
                  IconButton(
                    tooltip: _t('Muat ulang'),
                    icon: const Icon(Icons.refresh, size: 18),
                    onPressed: _load,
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
                  child: Center(child: CircularProgressIndicator()),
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
                    separatorBuilder: (_, __) => const Divider(height: 1),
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
                                  ? Icons.check_circle_outline
                                  : failed
                                      ? Icons.error_outline
                                      : Icons.schedule,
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
                            TextButton(
                              onPressed: resending
                                  ? null
                                  : () => _redeliver(d),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8),
                              ),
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
