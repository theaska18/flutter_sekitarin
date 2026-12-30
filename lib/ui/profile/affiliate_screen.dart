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

/// Affiliate program: own code, share link, apply code, and commission stats.
class AffiliateScreen extends StatefulWidget {
  const AffiliateScreen({super.key});

  @override
  State<AffiliateScreen> createState() => _AffiliateScreenState();
}

class _AffiliateScreenState extends State<AffiliateScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AuthStore>().api.get('affiliate');
      if (!mounted) return;
      setState(() => _data = Map<String, dynamic>.from(data));
    } catch (error) {
      if (mounted) setState(() => _error = _t('Gagal memuat data affiliate.'));
    } finally {
      if (mounted) setState(() => _loading = false);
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
    final currency = '${_data['currency'] ?? 'IDR'}';
    final referrals = (_data['referrals'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(_t('Program affiliate')),
        actions: [
          Tooltip(
            message: _t('Bagikan tautan'),
            child: IconButton(
              onPressed: _data.isEmpty ? null : _share,
              icon: const Icon(FluentIcons.share),
            ),
          ),
        ],
      ),
      body: _loading
            ? const Center(child: ProgressRing())
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _load,
                      child: Text(UiText.t(context, 'Coba lagi')),
                    ),
                  ],
                ),
              )
            : _Refreshable(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _t('Kode affiliate Anda'),
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.resources.textFillColorSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    '${_data['code'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: _t('Salin'),
                                  child: IconButton(
                                    onPressed: _copyCode,
                                    icon: const Icon(FluentIcons.copy, size: 18),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '${_t('Komisi')}: ${_data['commission_percent'] ?? 0}% ${_t('dari komisi platform per order selesai')}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.resources.textFillColorSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    onPressed: _share,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(FluentIcons.share, size: 16),
                                        const SizedBox(width: 6),
                                        Text(
                                          _t('Bagikan tautan'),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _applyCode,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          FluentIcons.edit,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _t('Pakai kode affiliate'),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _stat(
                            theme,
                            _t('Diundang'),
                            '${_data['invited_count'] ?? 0}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _stat(
                            theme,
                            _t('Order'),
                            '${_data['orders_count'] ?? 0}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _stat(
                            theme,
                            _t('Total komisi'),
                            formatMoney(
                              currency,
                              (_data['total_earned'] as num?) ?? 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_data['applied'] is Map) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: accent.normal.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_t('Anda memakai kode')} ${(_data['applied'] as Map)['code']} · ${(_data['applied'] as Map)['commission_percent']}%',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      _t('Pengguna yang bergabung'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    if (referrals.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          _t(
                            'Belum ada pengguna yang bergabung dengan kode Anda.',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.resources.textFillColorSecondary,
                          ),
                        ),
                      )
                    else
                      ...referrals.map(
                        (r) => ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          leading: const Icon(FluentIcons.contact, size: 20),
                          title: Text(
                            '${r['display_name'] ?? ''}${'${r['handle'] ?? ''}'.isEmpty ? '' : ' · @${r['handle']}'}',
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            '${r['orders']} ${_t('order')} · ${formatMoney(currency, (r['earned'] as num?) ?? 0)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
    );
  }

  Widget _stat(FluentThemeData theme, String label, String value) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: theme.resources.textFillColorSecondary),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ],
        ),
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
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefixIcon != null) prefixIcon!,
                if (prefixText != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(prefixText!),
                  ),
              ],
            ),
      suffix: suffixIcon,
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
          Text(label!, style: const TextStyle(fontSize: 12)),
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
