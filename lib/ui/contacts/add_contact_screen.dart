import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/highlight_text.dart';
import '../widgets/inline_message.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_messenger.dart';
import '../theme.dart';

class AddContactScreen extends StatefulWidget {
  const AddContactScreen({super.key});

  @override
  State<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends State<AddContactScreen> {
  final _username = TextEditingController();
  final _scroll = ScrollController();
  final _resultsKey = GlobalKey();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _adding = false;
  bool _notFound = false;
  String? _lastHandle;
  String? _error;
  final Set<int> _contactIds = <int>{};

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (!mounted) return;
      final rows = data is Map ? data['data'] : null;
      if (rows is! List) return;
      final ids = rows
          .whereType<Map>()
          .map((item) => item['account_id'])
          .whereType<int>()
          .toSet();
      setState(() {
        _contactIds
          ..clear()
          ..addAll(ids);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _username.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    // Hide the keyboard first: the result card sits below the search button
    // and was previously hidden behind the keyboard on phones.
    FocusScope.of(context).unfocus();
    // The “@” is only a visual prefix in the field, so accept the handle with
    // or without it and strip any stray “@” the user typed or pasted.
    final handle = normalizeUsername(_username.text);
    if (!validUsername(handle)) {
      setState(() {
        _error = UiText.t(context, 'Username tidak valid.');
        _results = [];
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
      _notFound = false;
      _lastHandle = handle;
      _results = [];
    });
    try {
      final data = await context.read<AuthStore>().api.get(
        'accounts/lookup',
        query: {'handle': handle},
      );
      if (!mounted) return;
      final raw = data is Map ? data['accounts'] : null;
      final single = data is Map ? data['account'] : null;
      final list = raw is List && raw.isNotEmpty
          ? raw
          : (single is Map ? <Object>[single] : const <Object>[]);
      final ownIds = context
          .read<AuthStore>()
          .accounts
          .map((account) => account['account_id'])
          .whereType<int>()
          .toSet();
      final matched = list
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) => item['type_code'] == 'personal')
          .where((item) => '${item['handle'] ?? ''}'.toLowerCase() == handle)
          .toList();
      final results = matched
          .where((item) => !ownIds.contains(item['account_id']))
          .toList();
      await _loadContacts();
      if (!mounted) return;
      setState(() {
        _results = results;
        _notFound = results.isEmpty && matched.isEmpty;
        _error = results.isEmpty && matched.isNotEmpty
            ? UiText.t(context, 'Tidak dapat menambahkan akun Anda sendiri.')
            : null;
      });
      if (results.isNotEmpty) {
        // Wait for the keyboard to collapse before revealing the result card,
        // otherwise the card stays below the old viewport.
        await Future.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        final contextResult = _resultsKey.currentContext;
        if (contextResult != null) {
          await Scrollable.ensureVisible(
            contextResult,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: 0.05,
          );
        } else if (_scroll.hasClients) {
          await _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.statusCode == 404 || error.code == 'not_found') {
          _notFound = true;
          _error = null;
        } else {
          _error = error.message;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _add(Map<String, dynamic> account) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      await context.read<AuthStore>().api.post('contacts', {
        'account_id': account['account_id'],
      });
      if (!mounted) return;
      final accountId = account['account_id'];
      if (accountId is int) {
        setState(() => _contactIds.add(accountId));
      }
      final name = '${account['display_name']}';
      showAppToast(context, UiText.t(context, '{0} ditambahkan ke kontak.', [name]),);
      Navigator.of(context).pop(account['account_id'] is int
          ? account['account_id'] as int
          : null);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Widget _notFoundCard(BuildContext context) {
    final scheme = _schemeOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_search_outlined,
              size: 22,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        UiText.t(context, 'Akun tidak ditemukan'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_lastHandle != null && _lastHandle!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '@$_lastHandle',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  UiText.t(
                    context,
                    'Periksa kembali username-nya. Pencarian harus sama '
                    'persis dan tidak perlu menulis @.',
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_add_alt_1, size: 20),
            const SizedBox(width: 8),
            Text(UiText.t(context, 'Tambah kontak')),
          ],
        )), body: ReadableWidth(
        maxWidth: 640,
        child: ListView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                UiText.t(
                  context,
                  'Masukkan username lengkap, misalnya aska.development. '
                  'Pencarian harus sama persis.',
                ),
                style: FluentTheme.of(context).typography.body,
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(context, 'Username'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: _username, textInputAction: TextInputAction.search, inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp('@')),
              ], onChanged: (_) {
                if (_notFound || _error != null) {
                  setState(() {
                    _notFound = false;
                    _error = null;
                  });
                }
              }, onSubmitted: (_) => _search(), prefix: Text('@'))]),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton(onPressed: _searching ? null : _search, child: _btnChild(_searching
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : const Icon(Icons.search), Text(UiText.t(context, 'Cari akun')))),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: InlineMessage(_error!, isError: true),
              ),
            ],
            if (_notFound) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _notFoundCard(context),
              ),
            ],
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                key: _resultsKey,
                children: [
                  Text(
                    UiText.t(context, 'Hasil pencarian'),
                    style: FluentTheme.of(context).typography.subtitle
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '(${_results.length})',
                    style: FluentTheme.of(context).typography.caption,
                  ),
                ],
              ),
              ),
            ],
            for (var i = 0; i < _results.length; i++) ...[
              if (i > 0) const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
              Builder(builder: (context) {
                final account = _results[i];
                return ColoredBox(
                color: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
                  child: Row(
                    children: [
                      AccountTypeAvatar(
                        account: account,
                        radius: 20,
                        token: context.read<AuthStore>().api.accessToken,
                        showStatusDot: true,
                        backgroundColor:
                            typeColor(context, account['type_code'] as String?)
                                .withValues(alpha: 0.15),
                        foregroundColor:
                            typeColor(context, account['type_code'] as String?),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HighlightText(
                              '${'${account['display_name'] ?? ''}'.trim().isEmpty ? '@${account['handle'] ?? ''}' : account['display_name']}',
                              query: _lastHandle ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _schemeOf(context).onSurface,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            HighlightText(
                              '@${account['handle'] ?? ''}',
                              query: _lastHandle ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FluentTheme.of(context).typography.caption
                                  ?.copyWith(
                                    fontSize: 11,
                                    color: _schemeOf(context)
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Builder(builder: (context) {
                        final already =
                            _contactIds.contains(account['account_id']);
                        return FilledButton(onPressed: already || _adding
                              ? null
                              : () => _add(account), style: _buttonStyle(
                            // The app theme uses Size.fromHeight (infinite
                            // width); override it inside this Row so the
                            // button does not swallow the name text.
                            minimumSize: const Size(0, 44),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            textStyle: const TextStyle(fontSize: 11.5),
                            backgroundColor: already
                                ? _schemeOf(context)
                                    .surfaceContainerHighest
                                : _schemeOf(context).primary,
                            foregroundColor: already
                                ? _schemeOf(context).onSurfaceVariant
                                : _schemeOf(context).onPrimary,
                            disabledBackgroundColor: _schemeOf(context)
                                .surfaceContainerHighest,
                            disabledForegroundColor: _schemeOf(context)
                                .onSurfaceVariant,
                          ), child: _btnChild(Icon(
                            already
                                ? Icons.check_circle_outline
                                : Icons.person_add_alt_1,
                            size: 16,
                          ), Text(
                            UiText.t(
                              context,
                              already ? 'Sudah di kontak' : 'Tambah',
                            ),
                          )));
                      }),
                    ],
                  ),
                ),
                );
              }),
            ],
          ],
        ),
      ));
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


ButtonStyle _buttonStyle({
  Color? backgroundColor, Color? disabledBackgroundColor, Color? disabledForegroundColor, Color? foregroundColor, Size? minimumSize, EdgeInsetsGeometry? padding, TextStyle? textStyle,
}) {
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith((states) => states.isDisabled ? disabledForegroundColor : foregroundColor),
    backgroundColor: WidgetStateProperty.resolveWith((states) => states.isDisabled ? disabledBackgroundColor : backgroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    textStyle: textStyle != null ? WidgetStatePropertyAll(textStyle) : null,
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}
