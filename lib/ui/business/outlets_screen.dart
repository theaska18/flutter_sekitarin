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
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(
            outlet == null
                ? UiText.t(dialogContext, 'Tambah outlet')
                : UiText.t(dialogContext, 'Ubah outlet'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(dialogContext, 'Nama outlet', TextBox(controller: name)),
                const SizedBox(height: 8),
                _field(dialogContext, 'Alamat', TextBox(controller: address)),
                const SizedBox(height: 8),
                _field(
                  dialogContext,
                  'Telepon',
                  TextBox(controller: phone, keyboardType: TextInputType.phone),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(UiText.t(dialogContext, 'Aktif')),
                  trailing: ToggleSwitch(
                    checked: active,
                    onChanged: (value) =>
                        setDialogState(() => active = value),
                  ),
                  onPressed: () => setDialogState(() => active = !active),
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus outlet')),
        content: Text('${outlet['name'] ?? ''}'),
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
    final scheme = _Scheme(context);
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Outlet')
              : '${UiText.t(context, 'Outlet')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Tambah outlet'),
            child: IconButton(
              onPressed: _busy ? null : () => _edit(),
              icon: const Icon(FluentIcons.shop),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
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
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, index) {
                    final outlet = _outlets[index];
                    final active = outlet['is_active'] != false;
                    return ListTile(
                      leading: Icon(
                        FluentIcons.shop,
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
                          Tooltip(
                            message: UiText.t(context, 'Stok outlet'),
                            child: IconButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  FluentPageRoute<void>(
                                    builder: (_) => OutletStockScreen(
                                      accountId: widget.accountId,
                                      outletId: outlet['outlet_id'] as int,
                                      outletName: '${outlet['name'] ?? ''}',
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(FluentIcons.package,
                                  size: 19),
                            ),
                          ),
                          Tooltip(
                            message: UiText.t(context, 'Ubah outlet'),
                            child: IconButton(
                              icon: const Icon(FluentIcons.more_vertical, size: 19),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      final value =
                                          await _showActionMenu<String>(
                                        context,
                                        [
                                          (
                                            value: 'edit',
                                            child: Text(UiText.t(
                                                context, 'Ubah outlet')),
                                          ),
                                          (
                                            value: 'delete',
                                            child: Text(
                                              UiText.t(
                                                  context, 'Hapus outlet'),
                                              style: TextStyle(
                                                  color: scheme.error),
                                            ),
                                          ),
                                        ],
                                      );
                                      if (!context.mounted) return;
                                      if (value == 'edit') {
                                        _edit(outlet);
                                      } else if (value == 'delete') {
                                        _delete(outlet);
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}


Widget _field(BuildContext context, String key, Widget field) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(UiText.t(context, key), style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      field,
    ],
  );
}

Future<T?> _showActionMenu<T>(
  BuildContext context,
  List<({T value, Widget child})> items,
) {
  return showAppSheet<T>(
    context: context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              ListTile(
                title: item.child,
                onPressed: () => Navigator.of(sheetContext).pop(item.value),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get outline => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
}
