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
  bool _busy = false;
  Object? _error;
  List<Map<String, dynamic>> _keys = [];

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
            'accounts/${widget.accountId}/api-keys',
            accountId: '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() {
        _keys = (data['data'] as List? ?? [])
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

  Future<void> _create() async {
    final name = TextEditingController();
    var writable = false;
    String? errorText;
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 500,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final scheme = _Scheme(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final landscape = media.width > media.height;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;
          final borderColor = scheme.outlineVariant;

          final nameField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _t('Nama integrasi'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextBox(
                controller: name,
                maxLength: 80,
                style: const TextStyle(fontSize: 13),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                prefix: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 10),
                  child: Icon(FluentIcons.edit, size: 15),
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
                onChanged: (_) {
                  if (errorText != null) {
                    setSheetState(() => errorText = null);
                  }
                },
              ),
              if (errorText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    errorText!,
                    style: TextStyle(fontSize: 11, color: scheme.error),
                  ),
                ),
            ],
          );

          final scopeField = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _t('Baca & check-in tiket'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ToggleSwitch(
                  checked: writable,
                  onChanged: (v) => setSheetState(() => writable = v),
                ),
              ],
            ),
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
                              FluentIcons.lock,
                              size: 15,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _t('Tambah API key'),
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
                      child: landscape
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: nameField),
                                const SizedBox(width: 10),
                                Expanded(child: scopeField),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                nameField,
                                const SizedBox(height: 10),
                                scopeField,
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
                              final value = name.text.trim();
                              if (value.length < 2) {
                                setSheetState(
                                  () => errorText = _t(
                                    'Nama integrasi minimal 2 karakter.',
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
    final nameText = name.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    if (ok != true || !mounted) return;
    if (nameText.length < 2) return;
    setState(() => _busy = true);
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
      await _load(silent: true);
      if (!mounted) return;
      await showAppDialog<void>(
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
                    UiText.t(dialogContext, 'API key dibuat'),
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
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      scheme.primary.withValues(alpha: 0.07),
                      scheme.surfaceContainerHigh,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: SelectableText(
                    plain,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      scheme.warning.withValues(alpha: 0.1),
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
                          FluentIcons.warning,
                          size: 12,
                          color: scheme.warning,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          UiText.t(
                            dialogContext,
                            'API key hanya ditampilkan sekali. Simpan di server Anda.',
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
              ],
            ),
            actions: [
              Button(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: plain));
                  if (dialogContext.mounted) {
                    showAppToast(
                      dialogContext,
                      UiText.t(dialogContext, 'Kode disalin.'),
                    );
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.copy, size: 14),
                    const SizedBox(width: 6),
                    Text(UiText.t(dialogContext, 'Salin API key')),
                  ],
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(UiText.t(dialogContext, 'Tutup')),
              ),
            ],
          );
        },
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(Map<String, dynamic> key) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Cabut API key?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${key['name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if ('${key['key_prefix'] ?? ''}'.isNotEmpty)
              Text(
                '${key['key_prefix']}…',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: _Scheme(dialogContext).onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 6),
            Text(
              UiText.t(
                dialogContext,
                'API key akan dicabut dan tidak dapat digunakan lagi.',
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
            child: Text(UiText.t(dialogContext, 'Cabut')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'api-keys/${key['key_id']}',
            accountId: '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('API key dicabut.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _keyCard(BuildContext context, Map<String, dynamic> k) {
    final scheme = _Scheme(context);
    final scopes = (k['scopes'] as List? ?? []).map((e) => '$e').toList();
    final writable = scopes.contains('write');
    final prefix = '${k['key_prefix'] ?? ''}';
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              FluentIcons.lock,
              size: 14,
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
                  '${k['name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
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
                        '$prefix…',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            scheme.primary.withValues(alpha: 0.1),
                            scheme.surfaceContainerHigh,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          writable
                              ? _t('Baca & check-in tiket')
                              : _t('Baca data'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Tooltip(
            message: _t('Cabut'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _revoke(k),
              icon: Icon(
                FluentIcons.blocked,
                size: 15,
                color: scheme.error,
              ),
            ),
          ),
        ],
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
              FluentIcons.lock,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t('Belum ada API key.'),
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
              onPressed: _busy ? null : _create,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 5),
                  Text(
                    _t('Tambah API key'),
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
                                    'API key partner untuk integrasi server ke server (order, event, check-in tiket).',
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
                              FluentIcons.lock,
                              size: 14,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${_t('API key partner')} (${_keys.length})',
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
                        if (_keys.isEmpty)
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
                              for (final k in _keys)
                                SizedBox(
                                  width: cardWidth,
                                  child: _keyCard(context, k),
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_t('API key partner'), style: const TextStyle(fontSize: 16)),
            Text(
              widget.accountName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: _t('Tambah API key'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy || _loading ? null : _create,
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
  Color get warning => palette.warningStrong;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
