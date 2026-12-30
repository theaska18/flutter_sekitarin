import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'outlet_stock_screen.dart';

/// Manage branches/outlets for a business account.
class OutletsScreen extends StatefulWidget {
  const OutletsScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<OutletsScreen> createState() => _OutletsScreenState();
}

class _OutletsScreenState extends State<OutletsScreen> {
  List<Map<String, dynamic>> _outlets = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/outlets',
            accountId: '${widget.accountId}',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _outlets = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _edit([Map<String, dynamic>? outlet]) async {
    final name = TextEditingController(text: '${outlet?['name'] ?? ''}');
    final address = TextEditingController(text: '${outlet?['address'] ?? ''}');
    final phone = TextEditingController(text: '${outlet?['phone'] ?? ''}');
    var active = outlet?['is_active'] != false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(
            outlet == null
                ? UiText.t(dialogContext, 'Tambah outlet')
                : UiText.t(dialogContext, 'Ubah outlet'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Nama outlet'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: address,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Alamat'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Telepon'),
                    isDense: true,
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(UiText.t(dialogContext, 'Aktif')),
                  value: active,
                  onChanged: (value) => setDialogState(() => active = value),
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
    final body = {
      'name': name.text.trim(),
      'address': address.text.trim(),
      'phone': phone.text.trim(),
      'is_active': active,
    };
    name.dispose();
    address.dispose();
    phone.dispose();
    if (saved != true || !mounted || '${body['name']}'.isEmpty) return;
    setState(() => _busy = true);
    try {
      final api = context.read<AuthStore>().api;
      if (outlet == null) {
        await api.post(
          'accounts/${widget.accountId}/outlets',
          body,
          '${widget.accountId}',
        );
      } else {
        await api.patch(
          'outlets/${outlet['outlet_id']}',
          body,
          '${widget.accountId}',
        );
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> outlet) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus outlet')),
        content: Text('${outlet['name'] ?? ''}'),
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
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'outlets/${outlet['outlet_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Outlet')
              : '${UiText.t(context, 'Outlet')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Tambah outlet'),
            onPressed: _busy ? null : () => _edit(),
            icon: const Icon(Icons.add_business_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _outlets.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      UiText.t(
                        context,
                        'Belum ada outlet. Tambahkan cabang untuk memisahkan produk dan laporan.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: _outlets.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final outlet = _outlets[index];
                    final active = outlet['is_active'] != false;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.storefront_outlined,
                        color: active ? scheme.primary : scheme.outline,
                      ),
                      title: Text(
                        '${outlet['name'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if ('${outlet['address'] ?? ''}'.trim().isNotEmpty)
                            '${outlet['address']}',
                          if ('${outlet['phone'] ?? ''}'.trim().isNotEmpty)
                            '${outlet['phone']}',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: UiText.t(context, 'Stok outlet'),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => OutletStockScreen(
                                    accountId: widget.accountId,
                                    outletId: outlet['outlet_id'] as int,
                                    outletName: '${outlet['name'] ?? ''}',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.inventory_2_outlined, size: 19),
                          ),
                          PopupMenuButton<String>(
                        enabled: !_busy,
                        onSelected: (value) {
                          if (value == 'edit') {
                            _edit(outlet);
                          } else if (value == 'delete') {
                            _delete(outlet);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            height: 40,
                            value: 'edit',
                            child: Text(UiText.t(context, 'Ubah outlet')),
                          ),
                          PopupMenuItem(
                            height: 40,
                            value: 'delete',
                            child: Text(
                              UiText.t(context, 'Hapus outlet'),
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
