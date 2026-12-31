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

/// Scoped partner API keys for server-to-server integrations.
class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _keys = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/api-keys',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _keys = (data['data'] as List? ?? [])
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

  Future<void> _create() async {
    final name = TextEditingController();
    var writable = false;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Tambah API key')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_t('Nama integrasi'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: name,
                  autofocus: true,
                  maxLength: 80,
                ),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Checkbox(
                    checked: writable,
                    onChanged: (v) =>
                        setDialogState(() => writable = v == true),
                  ),
                  title: Text(_t('Baca & check-in tiket'),
                      style: const TextStyle(fontSize: 12)),
                  onPressed: () =>
                      setDialogState(() => writable = !writable),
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
    final nameText = name.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    if (ok != true || !mounted) return;
    if (nameText.length < 2) {
      showErrorSnack(context, _t('Nama integrasi'));
      return;
    }
    try {
      final res = await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/api-keys',
        {
          'name': nameText,
          'scopes': writable ? ['read', 'write'] : ['read'],
        },
        '${widget.accountId}',
      );
      final key = res['api_key'] is Map ? res['api_key'] as Map : {};
      final plain = '${key['key'] ?? ''}';
      await _load();
      if (!mounted) return;
      await showAppDialog<void>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(_t('API key dibuat')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                plain,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _t('API key hanya ditampilkan sekali. Simpan di server Anda.'),
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
          actions: [
            Button(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: plain));
                if (dialogContext.mounted) {
                  showAppToast(
                      dialogContext, UiText.t(dialogContext, 'Kode disalin.'));
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.copy, size: 16),
                  const SizedBox(width: 6),
                  Text(_t('Salin API key')),
                ],
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Tutup')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _revoke(Map<String, dynamic> key) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Cabut API key?')),
        content: Text('${key['name'] ?? ''} · ${key['key_prefix'] ?? ''}…',
            style: const TextStyle(fontSize: 12)),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Cabut')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete(
            'api-keys/${key['key_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, _t('API key dicabut.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final palette = context.sekitar;
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_t('API key partner'), style: const TextStyle(fontSize: 16)),
            Text(
              widget.accountName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
      floatingActionButton: FilledButton(
        onPressed: _loading ? null : _create,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.add, size: 18),
            const SizedBox(width: 6),
            Text(_t('Tambah API key')),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 90),
                children: [
                  Text(
                    _t(
                        'API key partner untuk integrasi server ke server (order, event, check-in tiket).'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  const SizedBox(height: 8),
                  if (_keys.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 26),
                      child: Center(
                        child: Text(
                          _t('Belum ada API key.'),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ),
                    )
                  else
                    ..._keys.map((k) {
                      final scopes =
                          (k['scopes'] as List? ?? []).map((e) => '$e').toList();
                      final writable = scopes.contains('write');
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                          child: Row(
                            children: [
                              Icon(FluentIcons.lock,
                                  size: 18, color: theme.accentColor.normal),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${k['name'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      '${k['key_prefix'] ?? ''}… · '
                                      '${writable ? _t('Baca & check-in tiket') : _t('Baca data')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 10.5, color: muted),
                                    ),
                                  ],
                                ),
                              ),
                              Tooltip(
                                message: _t('Cabut'),
                                child: IconButton(
                                  icon: Icon(FluentIcons.blocked,
                                      size: 17, color: palette.danger),
                                  onPressed: () => _revoke(k),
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
