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
import 'api_keys_screen.dart';
import 'business_ui.dart';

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
  bool _busy = false;
  Object? _error;
  List<Map<String, dynamic>> _hooks = [];
  List<String> _available = [];

  String _t(String text) => UiText.t(context, text);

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
            'accounts/${widget.accountId}/webhooks',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _hooks = (data['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _available = (data['available_events'] as List? ?? [])
            .map((e) => '$e')
            .toList();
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

  Future<void> _add() async {
    final url = TextEditingController();
    final chosen = <String>{'order.created', 'order.completed', 'payment.paid'};
    final events = _available.where((e) => e != 'test').toList();
    String? formError;
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 560,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final scheme = _Scheme(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final landscape = media.width > media.height;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;
          final borderColor = scheme.outlineVariant;

          final urlField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text(
                  'URL',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              TextBox(
                controller: url,
                keyboardType: TextInputType.url,
                style: const TextStyle(fontSize: 13),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                placeholder: 'https://...',
                prefix: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 10),
                  child: Icon(FluentIcons.link, size: 15),
                ),
                onChanged: (_) {
                  if (formError != null) {
                    setSheetState(() => formError = null);
                  }
                },
              ),
            ],
          );

          final eventsField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  UiText.t(sheetContext, 'Event yang dikirim'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: events.isEmpty
                    ? Text(
                        _t('Belum ada event tersedia.'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final e in events)
                            ToggleButton(
                              checked: chosen.contains(e),
                              onChanged: (v) {
                                setSheetState(() {
                                  if (chosen.contains(e)) {
                                    chosen.remove(e);
                                  } else {
                                    chosen.add(e);
                                  }
                                  if (formError != null) formError = null;
                                });
                              },
                              child: Text(
                                e,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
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
                      padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.primary.withValues(alpha: 0.12),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              FluentIcons.add_link,
                              size: 15,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _t('Tambah webhook'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            iconButtonMode: IconButtonMode.small,
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(false),
                            icon: const Icon(FluentIcons.cancel, size: 17),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (landscape)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: urlField),
                                const SizedBox(width: 10),
                                Expanded(child: eventsField),
                              ],
                            )
                          else ...[
                            urlField,
                            const SizedBox(height: 10),
                            eventsField,
                          ],
                          if (formError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                formError!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: borderColor, width: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Button(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(false),
                            child: Text(UiText.t(sheetContext, 'Batal')),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () {
                              if (url.text.trim().isEmpty ||
                                  chosen.isEmpty) {
                                setSheetState(
                                  () => formError = _t(
                                    'URL dan minimal satu event wajib diisi.',
                                  ),
                                );
                                return;
                              }
                              Navigator.of(sheetContext).pop(true);
                            },
                            child: Text(UiText.t(sheetContext, 'Simpan')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final urlText = url.text.trim();
    final chosenEvents = chosen.toList();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    url.dispose();
    if (ok != true || !mounted) return;
    if (urlText.isEmpty || chosenEvents.isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/webhooks',
            {'url': urlText, 'events': chosenEvents},
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Webhook ditambahkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> hook) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus webhook?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${hook['url'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              UiText.t(
                dialogContext,
                'Webhook akan dihapus dan berhenti mengirim event.',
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
            'webhooks/${hook['webhook_id']}',
            accountId: '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Webhook dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotateSecret(Map<String, dynamic> hook) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = _Scheme(dialogContext);
        return AppAlertDialog(
          title: Row(
            children: [
              Icon(FluentIcons.lock, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Rotasi secret'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${hook['url'] ?? ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                UiText.t(
                  dialogContext,
                  'Rotasi secret webhook? Integrasi lama harus memakai secret baru.',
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
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Rotasi secret')),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'webhooks/${hook['webhook_id']}/rotate-secret',
            {},
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Secret webhook diperbarui.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDeliveries(Map<String, dynamic> hook) async {
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      maxWidth: 640,
      builder: (_) => _WebhookDeliveriesSheet(
        accountId: widget.accountId,
        hook: hook,
      ),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _test(Map<String, dynamic> hook) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'webhooks/${hook['webhook_id']}/test',
            {},
            '${widget.accountId}',
          );
      if (mounted) {
        showAppToast(context, _t('Tes webhook masuk antrean.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    final scheme = _Scheme(context);
    return SizedBox(
      height: 30,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 7),
          ),
          backgroundColor: WidgetStatePropertyAll(
            Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.08),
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
            Icon(icon, size: 12),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hookCard(BuildContext context, Map<String, dynamic> h) {
    final scheme = _Scheme(context);
    final active = h['active'] == true;
    final events = [
      for (final raw in (h['events'] as List? ?? const [])) '$raw',
    ];
    final secret = '${h['secret'] ?? ''}';

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openDeliveries(h),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        (active ? scheme.primary : scheme.onSurfaceVariant)
                            .withValues(alpha: 0.12),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      active ? FluentIcons.link : FluentIcons.remove_link,
                      size: 14,
                      color: active
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        '${h['url'] ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        (active ? scheme.primary : scheme.onSurfaceVariant)
                            .withValues(alpha: 0.12),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: active
                            ? scheme.primary.withValues(alpha: 0.35)
                            : scheme.outlineVariant,
                      ),
                    ),
                    child: Text(
                      _t(active ? 'Aktif' : 'Nonaktif'),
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
              if (events.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < events.length; i++)
                        if (i < 4)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.primary.withValues(alpha: 0.08),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              events[i],
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                          )
                        else if (i == 4)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.onSurfaceVariant.withValues(alpha: 0.1),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '+${events.length - 4}',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _t('Secret webhook'),
                            style: TextStyle(
                              fontSize: 9.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            secret,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: _t('Salin'),
                      child: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: secret),
                          );
                          if (context.mounted) {
                            showAppToast(
                              context,
                              UiText.t(context, 'Kode disalin.'),
                            );
                          }
                        },
                        icon: const Icon(FluentIcons.copy, size: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _actionButton(
                    context,
                    icon: FluentIcons.history,
                    label: _t('Riwayat pengiriman'),
                    onTap: () => _openDeliveries(h),
                  ),
                  const SizedBox(width: 5),
                  _actionButton(
                    context,
                    icon: FluentIcons.send,
                    label: _t('Uji'),
                    onTap: _busy ? null : () => _test(h),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: _t('Rotasi secret'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: _busy ? null : () => _rotateSecret(h),
                      icon: const Icon(FluentIcons.lock, size: 15),
                    ),
                  ),
                  Tooltip(
                    message: _t('Hapus'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: _busy ? null : () => _delete(h),
                      icon: Icon(
                        FluentIcons.delete,
                        size: 15,
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.link,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t('Belum ada webhook.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: 34,
            child: FilledButton(
              onPressed: _busy ? null : _add,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 5),
                  Text(
                    _t('Tambah webhook'),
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
              _t('Gagal memuat data.'),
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
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      _t('Coba lagi'),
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
          final width = constraints.maxWidth;
          final twoCol = width >= 640 &&
              (width > constraints.maxHeight || width >= 760);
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              scheme.primary.withValues(alpha: 0.06),
                              scheme.surfaceContainerHigh,
                            ),
                            borderRadius: BorderRadius.circular(7),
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
                                  _t(
                                    'Kirim event order, pembayaran, dan self-order ke sistem lain dengan tanda tangan HMAC-SHA256.',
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
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              FluentIcons.link,
                              size: 14,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${_t('Integrasi & webhook')} (${_hooks.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_busy)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: ProgressRing(strokeWidth: 2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (_hooks.isEmpty)
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: twoCol
                                  ? (box.maxWidth < 420
                                      ? box.maxWidth
                                      : 420)
                                  : box.maxWidth,
                              child: _emptyState(context),
                            ),
                          )
                        else
                          Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final h in _hooks)
                                SizedBox(
                                  width: cardWidth,
                                  child: _hookCard(context, h),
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
          _t('Integrasi & webhook'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: _t('API key partner'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: () => Navigator.of(context).push(
                FluentPageRoute<void>(
                  builder: (_) => ApiKeysScreen(
                    accountId: widget.accountId,
                    accountName: widget.accountName,
                  ),
                ),
              ),
              icon: const Icon(FluentIcons.lock, size: 18),
            ),
          ),
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: _t('Tambah webhook'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy || _loading ? null : _add,
              icon: const Icon(FluentIcons.add, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body(),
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
  Object? _error;
  List<Map<String, dynamic>> _deliveries = [];
  final Set<int> _resending = {};

  String _t(String text) => UiText.t(context, text);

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
            'webhooks/${widget.hook['webhook_id']}',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _deliveries = (data['deliveries'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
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
      await _load(silent: true);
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
    final media = MediaQuery.sizeOf(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.height * 0.82),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: 0.12),
                        scheme.surfaceContainerHigh,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.history,
                      size: 15,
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
                          _t('Riwayat pengiriman'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${widget.hook['url'] ?? ''}',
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
                  Tooltip(
                    message: _t('Muat ulang'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      onPressed: () => _load(silent: true),
                      icon: const Icon(FluentIcons.refresh, size: 16),
                    ),
                  ),
                  IconButton(
                    iconButtonMode: IconButtonMode.small,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(FluentIcons.cancel, size: 17),
                  ),
                ],
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: ProgressRing()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _t('Gagal memuat data.'),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _load,
                        child: Text(_t('Coba lagi')),
                      ),
                    ],
                  ),
                ),
              )
            else if (_deliveries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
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
                      child: Icon(
                        FluentIcons.history,
                        size: 18,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      _t('Belum ada pengiriman.'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(12, 0, 12, 10 + bottom),
                  itemCount: _deliveries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 5),
                  itemBuilder: (context, index) {
                    final d = _deliveries[index];
                    final status = '${d['status'] ?? ''}';
                    final ok = status == 'delivered';
                    final failed = status == 'failed';
                    final statusColor = ok
                        ? scheme.primary
                        : failed
                            ? scheme.error
                            : scheme.onSurfaceVariant;
                    final id = d['delivery_id'];
                    final resending = id is int && _resending.contains(id);
                    return Container(
                      padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                statusColor.withValues(alpha: 0.12),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              ok
                                  ? FluentIcons.check_mark
                                  : failed
                                      ? FluentIcons.error
                                      : FluentIcons.clock,
                              size: 13,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${d['event'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${_statusLabel(status)} · ${d['attempts'] ?? 0}x'
                                  '${d['response_code'] != null ? ' · HTTP ${d['response_code']}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: 28,
                            child: Button(
                              onPressed:
                                  resending ? null : () => _redeliver(d),
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 7),
                                ),
                                backgroundColor: WidgetStatePropertyAll(
                                  Color.alphaBlend(
                                    scheme.primary.withValues(alpha: 0.08),
                                    scheme.surfaceContainerHigh,
                                  ),
                                ),
                                foregroundColor:
                                    WidgetStatePropertyAll(scheme.primary),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                              child: resending
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: ProgressRing(strokeWidth: 2),
                                    )
                                  : Text(
                                      _t('Kirim ulang'),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            if (!_loading && _deliveries.isNotEmpty)
              SizedBox(height: 6 + bottom),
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
  Color get primary => theme.accentColor.normal;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
