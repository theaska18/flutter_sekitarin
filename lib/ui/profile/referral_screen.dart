// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/inline_message.dart';

/// Referral program: own invite code, stats, invited users and code apply.
class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});

  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _data;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load({bool fromPull = false}) async {
    if (fromPull && mounted) {
      setState(() => _refreshing = true);
    }
    try {
      final data = await context.read<AuthStore>().api.get('referrals');
      if (!mounted) return;
      setState(() {
        _data = data is Map ? Map<String, dynamic>.from(data) : null;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(context, error);
      });
    } finally {
      if (mounted && fromPull) setState(() => _refreshing = false);
    }
  }

  Future<void> _apply() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('referrals/apply', {
        'code': code,
      });
      _code.clear();
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Kode undangan diterapkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor;
    final palette = context.sekitar;
    final muted = theme.resources.textFillColorSecondary;
    final success = palette.success;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final subColor = Color.alphaBlend(
      theme.resources.controlFillColorDefault,
      cardColor,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final data = _data;
    final code = '${data?['code'] ?? ''}';
    final reward = (data?['reward_amount'] as num?) ?? 0;
    final currency = '${data?['currency'] ?? 'IDR'}';
    final invited = (data?['invited_count'] as num?)?.toInt() ?? 0;
    final rewarded = (data?['rewarded_count'] as num?)?.toInt() ?? 0;
    final total = (data?['total_reward'] as num?) ?? 0;
    final rows = data?['data'] is List
        ? (data!['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : <Map<String, dynamic>>[];
    final shareText =
        '${UiText.t(context, 'Ayo gabung ByDerr dengan kode undangan saya')} $code. '
        '${UiText.t(context, 'Kamu bisa dapat layanan sekitar, chat, dan order langsung dari aplikasi.')}';

    Widget card(Widget child) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    final heroCard = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent.normal, palette.accent],
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            UiText.t(context, 'Kode undangan Anda'),
            style: TextStyle(
              fontSize: 11.5,
              color: accent.basedOnLuminance().withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            code,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: accent.basedOnLuminance(),
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            UiText.t(
              context,
              'Dapatkan {0} untuk setiap teman yang menyelesaikan transaksi pertamanya.',
              [formatMoney(currency, reward)],
            ),
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: accent.basedOnLuminance().withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SizedBox(
                height: 36,
                child: OutlinedButton(
                  style: ButtonStyle(
                    foregroundColor: WidgetStatePropertyAll(
                      accent.basedOnLuminance(),
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(
                          color: accent
                              .basedOnLuminance()
                              .withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      showAppToast(
                        context,
                        UiText.t(context, 'Kode disalin.'),
                      );
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.copy, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        UiText.t(context, 'Salin kode'),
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
                child: FilledButton(
                  style: ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll(
                      accent.basedOnLuminance(),
                    ),
                    foregroundColor: WidgetStatePropertyAll(accent.normal),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  onPressed: () async {
                    await Share.share(shareText);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.share, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        UiText.t(context, 'Bagikan'),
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
          child: _statCard(
            context,
            UiText.t(context, 'Diundang'),
            '$invited',
            cardColor,
            borderColor,
            muted,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            context,
            UiText.t(context, 'Berhasil'),
            '$rewarded',
            cardColor,
            borderColor,
            muted,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            context,
            UiText.t(context, 'Total hadiah'),
            formatMoney(currency, total),
            cardColor,
            borderColor,
            muted,
          ),
        ),
      ],
    );

    final applyCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            UiText.t(context, 'Punya kode undangan?'),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _TField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  placeholder: UiText.t(context, 'Masukkan kode'),
                  prefixIcon: const Icon(FluentIcons.ticket, size: 18),
                  onSubmitted: (_) => _apply(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 36,
                child: FilledButton(
                  onPressed: _busy ? null : _apply,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: ProgressRing(strokeWidth: 2),
                        )
                      : Text(
                          UiText.t(context, 'Terapkan'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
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
            UiText.t(context, 'Teman yang bergabung'),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        if (rows.isEmpty)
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
                    UiText.t(context, 'Belum ada teman yang bergabung.'),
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
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const Divider(),
                    _friendRow(
                      context,
                      rows[i],
                      muted,
                      success,
                      subColor,
                      borderColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );

    final body = _loading
        ? const Center(child: ProgressRing())
        : _error != null && data == null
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
                            child: Text(UiText.t(context, 'Coba lagi')),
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
                                  children: [
                                    applyCard,
                                    const SizedBox(height: 10),
                                    friendsSection,
                                  ],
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
                              applyCard,
                              const SizedBox(height: 10),
                              friendsSection,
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
          UiText.t(context, 'Undang teman'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Tooltip(
              message: UiText.t(context, 'Muat ulang'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _refreshing ? null : () => _load(fromPull: true),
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
        ],
      ),
      body: body,
    );
  }

  Widget _friendRow(
    BuildContext context,
    Map<String, dynamic> row,
    Color muted,
    Color success,
    Color subColor,
    Color borderColor,
  ) {
    final rewarded = '${row['status']}' == 'rewarded';
    final handle = '${row['handle'] ?? ''}';
    final name = '${row['display_name'] ?? ''}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      title: Text(
        '$name${handle.isEmpty ? '' : ' · @$handle'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        timeAgo('${row['created_at'] ?? ''}'),
        style: TextStyle(fontSize: 10.5, color: muted),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: rewarded
              ? success.withValues(alpha: 0.15)
              : subColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: rewarded
                ? success.withValues(alpha: 0.3)
                : borderColor,
          ),
        ),
        child: Text(
          UiText.t(context, rewarded ? 'Berhasil' : 'Menunggu'),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: rewarded ? success : muted,
          ),
        ),
      ),
    );
  }

  Widget _statCard(
    BuildContext context,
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
