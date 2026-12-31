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
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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

  Widget _fieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Future<void> _edit([Map<String, dynamic>? outlet]) async {
    final name = TextEditingController(text: '${outlet?['name'] ?? ''}');
    final address = TextEditingController(text: '${outlet?['address'] ?? ''}');
    final phone = TextEditingController(text: '${outlet?['phone'] ?? ''}');
    var active = outlet?['is_active'] != false;
    String? nameError;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Row(
            children: [
              Icon(
                FluentIcons.shop,
                size: 18,
                color: FluentTheme.of(dialogContext).accentColor.normal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  outlet == null
                      ? UiText.t(dialogContext, 'Tambah outlet')
                      : UiText.t(dialogContext, 'Ubah outlet'),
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
              final scheme = _Scheme(dialogContext);
              final nameField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Nama outlet'),
                  ),
                  TextBox(
                    controller: name,
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    prefix: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 10),
                      child: Icon(FluentIcons.shop, size: 15),
                    ),
                    suffix: nameError == null
                        ? null
                        : Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: Icon(
                              FluentIcons.error_badge,
                              size: 15,
                              color: scheme.error,
                            ),
                          ),
                    onChanged: (_) {
                      if (nameError != null) {
                        setDialogState(() => nameError = null);
                      }
                    },
                  ),
                  if (nameError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        nameError!,
                        style: TextStyle(fontSize: 11, color: scheme.error),
                      ),
                    ),
                ],
              );
              final addressField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Alamat'),
                  ),
                  TextBox(
                    controller: address,
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    prefix: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 10),
                      child: Icon(FluentIcons.location, size: 15),
                    ),
                  ),
                ],
              );
              final phoneField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Telepon'),
                  ),
                  TextBox(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    prefix: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 10),
                      child: Icon(FluentIcons.phone, size: 15),
                    ),
                  ),
                ],
              );
              final activeField = Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        UiText.t(dialogContext, 'Aktif'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ToggleSwitch(
                      checked: active,
                      onChanged: (value) =>
                          setDialogState(() => active = value),
                    ),
                  ],
                ),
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
                          phoneField,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          addressField,
                          const SizedBox(height: 10),
                          activeField,
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  nameField,
                  const SizedBox(height: 10),
                  addressField,
                  const SizedBox(height: 10),
                  phoneField,
                  const SizedBox(height: 10),
                  activeField,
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
                if (name.text.trim().isEmpty) {
                  setDialogState(
                    () => nameError = UiText.t(
                      dialogContext,
                      'Nama outlet wajib diisi.',
                    ),
                  );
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
      await _load(silent: true);
      if (mounted) {
        showAppToast(
          context,
          UiText.t(
            context,
            outlet == null ? 'Outlet ditambahkan.' : 'Outlet diperbarui.',
          ),
        );
      }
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
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${outlet['name'] ?? ''}',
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
                'Outlet akan dihapus beserta data stoknya.',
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
            'outlets/${outlet['outlet_id']}',
            accountId: '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Outlet dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openOutletActions(
    BuildContext context,
    Map<String, dynamic> outlet,
  ) async {
    final name = '${outlet['name'] ?? ''}';
    final active = outlet['is_active'] != false;
    final value = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      maxWidth: 420,
      builder: (sheetContext) {
        final theme = FluentTheme.of(sheetContext);
        final accent = theme.accentColor.normal;
        final muted = theme.resources.textFillColorSecondary;
        final danger = sheetContext.sekitar.danger;
        final cardColor = _Scheme(sheetContext).surfaceContainerHigh;
        final borderColor = theme.resources.dividerStrokeColorDefault;

        Widget tile({
          required IconData icon,
          required String label,
          required VoidCallback onTap,
          bool destructive = false,
        }) {
          final fg = destructive
              ? danger
              : theme.resources.textFillColorPrimary;
          return SizedBox(
            height: 44,
            child: Button(
              onPressed: onTap,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                foregroundColor: WidgetStatePropertyAll(fg),
                backgroundColor: WidgetStatePropertyAll(
                  destructive
                      ? Color.alphaBlend(
                          danger.withValues(alpha: 0.08),
                          cardColor,
                        )
                      : cardColor,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: destructive
                          ? danger.withValues(alpha: 0.35)
                          : borderColor,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!destructive)
                    Icon(FluentIcons.chevron_right, size: 12, color: muted),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6),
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
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 9),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            accent.withValues(alpha: 0.12),
                            cardColor,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          FluentIcons.shop,
                          size: 16,
                          color: active ? accent : muted,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? Color.alphaBlend(
                                  accent.withValues(alpha: 0.12),
                                  cardColor,
                                )
                              : cardColor,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: active
                                ? accent.withValues(alpha: 0.35)
                                : borderColor,
                          ),
                        ),
                        child: Text(
                          UiText.t(
                            sheetContext,
                            active ? 'Aktif' : 'Nonaktif',
                          ),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: active ? accent : muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                tile(
                  icon: FluentIcons.package,
                  label: UiText.t(sheetContext, 'Stok outlet'),
                  onTap: () => Navigator.of(sheetContext).pop('stock'),
                ),
                const SizedBox(height: 5),
                tile(
                  icon: FluentIcons.edit,
                  label: UiText.t(sheetContext, 'Ubah outlet'),
                  onTap: () => Navigator.of(sheetContext).pop('edit'),
                ),
                const SizedBox(height: 5),
                tile(
                  icon: FluentIcons.delete,
                  label: UiText.t(sheetContext, 'Hapus outlet'),
                  destructive: true,
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (value == null || !mounted || !context.mounted) return;
    if (value == 'stock') {
      Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => OutletStockScreen(
            accountId: widget.accountId,
            outletId: outlet['outlet_id'] as int,
            outletName: name,
          ),
        ),
      );
    } else if (value == 'edit') {
      await _edit(outlet);
    } else if (value == 'delete') {
      await _delete(outlet);
    }
  }

  Widget _outletCard(BuildContext context, Map<String, dynamic> outlet) {
    final scheme = _Scheme(context);
    final active = outlet['is_active'] != false;
    final name = '${outlet['name'] ?? ''}';
    final address = '${outlet['address'] ?? ''}'.trim();
    final phone = '${outlet['phone'] ?? ''}'.trim();

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    (active ? scheme.primary : scheme.onSurfaceVariant)
                        .withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FluentIcons.shop,
                  size: 17,
                  color: active ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? Color.alphaBlend(
                                scheme.primary.withValues(alpha: 0.12),
                                scheme.surfaceContainerHigh,
                              )
                            : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: active
                              ? scheme.primary.withValues(alpha: 0.35)
                              : scheme.outline,
                        ),
                      ),
                      child: Text(
                        UiText.t(context, active ? 'Aktif' : 'Nonaktif'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: ProgressRing(strokeWidth: 2),
                  ),
                )
              else
                Tooltip(
                  message: UiText.t(context, 'Lainnya'),
                  child: IconButton(
                    iconButtonMode: IconButtonMode.small,
                    onPressed: () => _openOutletActions(context, outlet),
                    icon: const Icon(FluentIcons.more_vertical, size: 16),
                  ),
                ),
            ],
          ),
          if (address.isNotEmpty || phone.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (address.isNotEmpty)
                    _infoLine(
                      context,
                      FluentIcons.location,
                      address,
                      scheme,
                    ),
                  if (phone.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(
                        top: address.isNotEmpty ? 3 : 0,
                      ),
                      child: _infoLine(
                        context,
                        FluentIcons.phone,
                        phone,
                        scheme,
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SizedBox(
              height: 32,
              child: Button(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.of(context).push(
                          FluentPageRoute<void>(
                            builder: (_) => OutletStockScreen(
                              accountId: widget.accountId,
                              outletId: outlet['outlet_id'] as int,
                              outletName: name,
                            ),
                          ),
                        );
                      },
                style: ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 9),
                  ),
                  backgroundColor: WidgetStatePropertyAll(
                    Color.alphaBlend(
                      scheme.primary.withValues(alpha: 0.09),
                      scheme.surfaceContainerHigh,
                    ),
                  ),
                  foregroundColor: WidgetStatePropertyAll(scheme.primary),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                      side: BorderSide(
                        color: scheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.package, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      UiText.t(context, 'Stok outlet'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoLine(
    BuildContext context,
    IconData icon,
    String text,
    _Scheme scheme,
  ) {
    return Row(
      children: [
        Icon(icon, size: 13, color: scheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.shop,
              size: 21,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            UiText.t(
              context,
              'Belum ada outlet. Tambahkan cabang untuk memisahkan produk dan laporan.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 11),
          SizedBox(
            height: 36,
            child: FilledButton(
              onPressed: _busy ? null : () => _edit(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    UiText.t(context, 'Tambah outlet'),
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

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final twoCol = constraints.maxWidth >= 640 &&
              (constraints.maxWidth > constraints.maxHeight ||
                  constraints.maxWidth >= 760);
          const gap = 8.0;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final cardWidth = twoCol
                        ? (box.maxWidth - gap) / 2
                        : box.maxWidth;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 2),
                          child: Row(
                            children: [
                              Icon(
                                FluentIcons.shop,
                                size: 15,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${UiText.t(context, 'Outlet')} (${_outlets.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              if (_busy)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: ProgressRing(strokeWidth: 2),
                                ),
                            ],
                          ),
                        ),
                        if (_outlets.isEmpty)
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: box.maxWidth < 420
                                  ? box.maxWidth
                                  : 420,
                              child: _emptyState(context),
                            ),
                          )
                        else
                          Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final outlet in _outlets)
                                SizedBox(
                                  width: cardWidth,
                                  child: _outletCard(context, outlet),
                                ),
                            ],
                          ),
                      ],
                    );
                  },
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
              ? UiText.t(context, 'Outlet')
              : '${UiText.t(context, 'Outlet')} · ${widget.accountName}',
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
          Tooltip(
            message: UiText.t(context, 'Tambah outlet'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _edit(),
              icon: const Icon(FluentIcons.add, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ColoredBox(
        color: scheme.surface,
        child: body(),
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
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get error => palette.danger;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Brightness get brightness => theme.brightness;
}
