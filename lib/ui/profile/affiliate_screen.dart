// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/inline_message.dart';

/// Affiliate program: own code, share link, apply code, and commission stats.
class AffiliateScreen extends StatefulWidget {
  const AffiliateScreen({super.key});

  @override
  State<AffiliateScreen> createState() => _AffiliateScreenState();
}

class _AffiliateScreenState extends State<AffiliateScreen> {
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  Map<String, dynamic> _data = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fromPull = false}) async {
    if (!mounted) return;
    if (fromPull) {
      setState(() => _refreshing = true);
    } else if (_data.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _error = null);
    }
    try {
      final data = await context.read<AuthStore>().api.get('affiliate');
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(data);
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = _t('Gagal memuat data affiliate.'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _share() async {
    final url = '${_data['share_url'] ?? ''}';
    final text =
        '${_t('Gabung ByDerr dengan kode affiliate saya')} ${_data['code'] ?? ''} · $url';
    await Clipboard.setData(ClipboardData(text: text));
    await Share.share(text);
    if (mounted) {
      showAppToast(context, _t('Tautan affiliate disalin.'));
    }
  }

  Future<void> _copyCode() async {
    final code = '${_data['code'] ?? ''}';
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showAppToast(context, _t('Kode disalin.'));
    }
  }

  Future<void> _applyCode() async {
    final controller = TextEditingController();
    final ok = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Pakai kode affiliate')),
        content: _TField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          label: 'AFF...',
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
    );
    final code = controller.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (ok != true || !mounted) return;
    if (code.isEmpty) {
      showErrorSnack(context, _t('Kode affiliate wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post('affiliate/apply', {
        'code': code,
      });
      await _load();
      if (mounted) {
        showAppToast(context, _t('Kode affiliate tersimpan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor;
    final muted = theme.resources.textFillColorSecondary;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final subColor = Color.alphaBlend(
      theme.resources.controlFillColorDefault,
      cardColor,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final currency = '${_data['currency'] ?? 'IDR'}';
    final referrals = (_data['referrals'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final applied = _data['applied'] is Map
        ? Map<String, dynamic>.from(_data['applied'] as Map)
        : null;

    Widget card(Widget child) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    final heroCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t('Kode affiliate Anda'),
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  '${_data['code'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              Tooltip(
                message: _t('Salin'),
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: IconButton(
                    iconButtonMode: IconButtonMode.small,
                    onPressed: _copyCode,
                    icon: const Icon(FluentIcons.copy, size: 17),
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                      backgroundColor: WidgetStatePropertyAll(
                        accent.normal.withValues(alpha: 0.12),
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${_t('Komisi')}: ${_data['commission_percent'] ?? 0}% ${_t('dari komisi platform per order selesai')}',
            style: TextStyle(fontSize: 11.5, height: 1.35, color: muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SizedBox(
                height: 36,
                child: FilledButton(
                  onPressed: _share,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.share, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        _t('Bagikan tautan'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 36,
                child: OutlinedButton(
                  onPressed: _applyCode,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.edit, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        _t('Pakai kode affiliate'),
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
        ],
      ),
    );

    final statsRow = Row(
      children: [
        Expanded(
          child: _stat(
            _t('Diundang'),
            '${_data['invited_count'] ?? 0}',
            cardColor,
            borderColor,
            muted,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _stat(
            _t('Order'),
            '${_data['orders_count'] ?? 0}',
            cardColor,
            borderColor,
            muted,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _stat(
            _t('Total komisi'),
            formatMoney(currency, (_data['total_earned'] as num?) ?? 0),
            cardColor,
            borderColor,
            muted,
          ),
        ),
      ],
    );

    final appliedBanner = applied == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                accent.normal.withValues(alpha: 0.10),
                cardColor,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: accent.normal.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(FluentIcons.check_mark, size: 16, color: accent.normal),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '${_t('Anda memakai kode')} ${applied['code']} · ${applied['commission_percent']}%',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );

    final friendsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            _t('Pengguna yang bergabung'),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        if (referrals.isEmpty)
          card(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.normal.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      FluentIcons.people,
                      size: 21,
                      color: accent.normal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _t('Belum ada pengguna yang bergabung dengan kode Anda.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
          )
        else
          card(
            Padding(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < referrals.length; i++) ...[
                    if (i > 0) const Divider(),
                    _referralRow(
                      referrals[i],
                      currency,
                      muted,
                      subColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );

    final contentList = <Widget>[
      if (appliedBanner != null) ...[
        appliedBanner,
        const SizedBox(height: 10),
      ],
      friendsSection,
    ];

    final body = _loading
        ? const Center(child: ProgressRing())
        : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InlineMessage(_error!, isError: true),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 38,
                          child: OutlinedButton(
                            onPressed: () => _load(),
                            child: Text(_t('Coba lagi')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : _Refreshable(
                onRefresh: () => _load(fromPull: true),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900 ||
                        (constraints.maxWidth >= 640 &&
                            constraints.maxWidth > constraints.maxHeight);
                    final content = wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    heroCard,
                                    const SizedBox(height: 8),
                                    statsRow,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: contentList,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              heroCard,
                              const SizedBox(height: 8),
                              statsRow,
                              const SizedBox(height: 10),
                              ...contentList,
                            ],
                          );
                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        8,
                        12,
                        16 + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: wide ? 1000 : 720,
                          ),
                          child: content,
                        ),
                      ),
                    );
                  },
                ),
              );

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _t('Program affiliate'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 2),
            child: Tooltip(
              message: _t('Muat ulang'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _refreshing
                    ? null
                    : () => _load(fromPull: true),
                icon: _refreshing
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    : const Icon(FluentIcons.refresh, size: 18),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Tooltip(
              message: _t('Bagikan tautan'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _data.isEmpty ? null : _share,
                icon: const Icon(FluentIcons.share, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _referralRow(
    Map<String, dynamic> row,
    String currency,
    Color muted,
    Color subColor,
  ) {
    final handle = '${row['handle'] ?? ''}';
    final name = '${row['display_name'] ?? ''}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: subColor,
          shape: BoxShape.circle,
        ),
        child: const Icon(FluentIcons.contact, size: 16),
      ),
      title: Text(
        '$name${handle.isEmpty ? '' : ' · @$handle'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${row['orders']} ${_t('order')} · ${formatMoney(currency, (row['earned'] as num?) ?? 0)}',
        style: TextStyle(fontSize: 10.5, color: muted),
      ),
    );
  }

  Widget _stat(
    String label,
    String value,
    Color cardColor,
    Color borderColor,
    Color muted,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: muted),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Refreshable extends StatefulWidget {
  const _Refreshable({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_Refreshable> createState() => _RefreshableState();
}

class _RefreshableState extends State<_Refreshable> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels < -40 && !_busy) _run();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prefixIcon != null) prefixIcon!,
                  if (prefixText != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 2, end: 4),
                      child: Text(prefixText!),
                    ),
                ],
              ),
            ),
      suffix: suffixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: suffixIcon,
            ),
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
