import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

/// Keyword auto-replies and quick message templates for a business account.
class AutoReplyScreen extends StatefulWidget {
  const AutoReplyScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<AutoReplyScreen> createState() => _AutoReplyScreenState();
}

class _AutoReplyScreenState extends State<AutoReplyScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/auto-replies',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _items = (data['data'] as List? ?? [])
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

  Future<void> _add() async {
    final keyword = TextEditingController();
    final reply = TextEditingController();
    var exact = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Tambah balasan otomatis')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: keyword,
                  autofocus: true,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: _t('Kata kunci'),
                    isDense: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reply,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: _t('Balasan otomatis'),
                    isDense: true,
                    counterText: '',
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_t('Harus sama persis'),
                      style: const TextStyle(fontSize: 12)),
                  value: exact,
                  onChanged: (v) => setDialogState(() => exact = v),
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
    final k = keyword.text.trim();
    final r = reply.text.trim();
    final e = exact;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    keyword.dispose();
    reply.dispose();
    if (ok != true || !mounted) return;
    if (k.isEmpty || r.isEmpty) {
      showErrorSnack(context, _t('Kata kunci dan balasan wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/auto-replies',
        {'keyword': k, 'reply_text': r, 'exact_match': e},
        '${widget.accountId}',
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _toggle(Map<String, dynamic> item, bool active) async {
    try {
      await context.read<AuthStore>().api.post(
        'auto-replies/${item['reply_id']}',
        {'active': active},
        '${widget.accountId}',
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    try {
      await context.read<AuthStore>().api.delete(
            'auto-replies/${item['reply_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_t('Balasan otomatis'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _add,
        icon: const Icon(Icons.quickreply_outlined, size: 18),
        label: Text(_t('Tambah balasan otomatis')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                children: [
                  Text(
                    _t('Balasan terkirim otomatis saat pelanggan mengirim chat berisi kata kunci.'),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  if (_items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          _t('Belum ada balasan otomatis.'),
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._items.map((item) {
                      final active = item['active'] == true;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '"${item['keyword'] ?? ''}"'
                                      '${item['exact_match'] == true ? ' · ${_t('Harus sama persis')}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: active,
                                    onChanged: (v) => _toggle(item, v),
                                  ),
                                  IconButton(
                                    tooltip: UiText.t(context, 'Hapus'),
                                    icon: const Icon(Icons.delete_outline, size: 18),
                                    onPressed: () => _delete(item),
                                  ),
                                ],
                              ),
                              Text(
                                '${item['reply_text'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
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
}
