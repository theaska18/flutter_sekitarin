import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Tambah balasan otomatis')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(_t('Kata kunci'),
                      style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 4),
                TextBox(
                  controller: keyword,
                  autofocus: true,
                  maxLength: 100,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(_t('Balasan otomatis'),
                      style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 4),
                TextBox(
                  controller: reply,
                  maxLines: 3,
                  maxLength: 1000,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_t('Harus sama persis'),
                      style: const TextStyle(fontSize: 12)),
                  trailing: ToggleSwitch(
                    checked: exact,
                    onChanged: (v) => setDialogState(() => exact = v),
                  ),
                  onPressed: () => setDialogState(() => exact = !exact),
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
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
          leading: businessBackButton(context),
          title: Text(_t('Balasan otomatis'), maxLines: 1, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FilledButton(
        onPressed: _loading ? null : _add,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.reply, size: 18),
            const SizedBox(width: 6),
            Text(_t('Tambah balasan otomatis')),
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
                                      '"${item['keyword'] ?? ''}"'
                                      '${item['exact_match'] == true ? ' · ${_t('Harus sama persis')}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  ToggleSwitch(
                                    checked: active,
                                    onChanged: (v) => _toggle(item, v),
                                  ),
                                  Tooltip(
                                    message: UiText.t(context, 'Hapus'),
                                    child: IconButton(
                                      icon: const Icon(FluentIcons.delete,
                                          size: 18),
                                      onPressed: () => _delete(item),
                                    ),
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

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
}
