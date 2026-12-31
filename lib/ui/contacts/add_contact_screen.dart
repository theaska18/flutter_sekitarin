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
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_messenger.dart';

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
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.resources.dividerStrokeColorDefault),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                theme.resources.controlFillColorDefault,
                theme.micaBackgroundColor,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(FluentIcons.contact, size: 19, color: muted),
          ),
          const SizedBox(width: 10),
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
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_lastHandle != null && _lastHandle!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            theme.resources.controlFillColorDefault,
                            panel,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '@$_lastHandle',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  UiText.t(
                    context,
                    'Periksa kembali username-nya. Pencarian harus sama '
                    'persis dan tidak perlu menulis @.',
                  ),
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultRow(BuildContext context, Map<String, dynamic> account) {
    final theme = FluentTheme.of(context);
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    final primary = theme.accentColor.defaultBrushFor(theme.brightness);
    final type = account['type_code'] as String?;
    final already = _contactIds.contains(account['account_id']);
    final name = '${account['display_name'] ?? ''}'.trim().isEmpty
        ? '@${account['handle'] ?? ''}'
        : '${account['display_name']}';
    return Container(
      height: 46,
      padding: const EdgeInsetsDirectional.only(start: 8, end: 8),
      child: Row(
        children: [
          AccountTypeAvatar(
            account: account,
            radius: 17,
            token: context.read<AuthStore>().api.accessToken,
            showStatusDot: true,
            backgroundColor: Color.alphaBlend(
              typeColor(context, type).withValues(alpha: 0.16),
              panel,
            ),
            foregroundColor: typeColor(context, type),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HighlightText(
                  name,
                  query: _lastHandle ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                HighlightText(
                  '@${account['handle'] ?? ''}',
                  query: _lastHandle ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 32,
            child: FilledButton(
              onPressed: already || _adding ? null : () => _add(account),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => already
                      ? Color.alphaBlend(
                          theme.resources.controlFillColorDefault,
                          panel,
                        )
                      : (states.isDisabled
                          ? Color.alphaBlend(
                              primary.withValues(alpha: 0.4),
                              panel,
                            )
                          : primary),
                ),
                foregroundColor: WidgetStatePropertyAll(
                  already
                      ? theme.resources.textFillColorSecondary
                      : theme.accentColor.basedOnLuminance(),
                ),
              ),
              child: _btnChild(
                Icon(
                  already ? FluentIcons.completed : FluentIcons.add_friend,
                  size: 15,
                ),
                Text(
                  UiText.t(context, already ? 'Sudah di kontak' : 'Tambah'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultsPanel(BuildContext context) {
    final theme = FluentTheme.of(context);
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    final outline = theme.resources.dividerStrokeColorDefault;
    final children = <Widget>[];
    for (var i = 0; i < _results.length; i++) {
      if (i > 0) {
        children.add(Divider(
          size: 1,
          style: DividerThemeData(
            thickness: 0.5,
            decoration: BoxDecoration(color: outline),
          ),
        ));
      }
      children.add(_resultRow(context, _results[i]));
    }
    return Container(
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return AppScaffold(
      backgroundColor: theme.micaBackgroundColor,
      appBar: AppBar(
        leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.add_friend, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                UiText.t(context, 'Tambah kontak'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: ReadableWidth(
        maxWidth: 600,
        child: ListView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
          children: [
            Text(
              UiText.t(
                context,
                'Masukkan username lengkap, misalnya aska.development. '
                'Pencarian harus sama persis.',
              ),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: theme.resources.textFillColorSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              UiText.t(context, 'Username'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: theme.resources.textFillColorSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: TextBox(
                      controller: _username,
                      style: const TextStyle(fontSize: 12.5),
                      textInputAction: TextInputAction.search,
                      inputFormatters: [
                        FilteringTextInputFormatter.deny(RegExp('@')),
                      ],
                      onChanged: (_) {
                        if (_notFound || _error != null) {
                          setState(() {
                            _notFound = false;
                            _error = null;
                          });
                        }
                      },
                      onSubmitted: (_) => _search(),
                      prefix: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 10),
                        child: Text(
                          '@',
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.resources.textFillColorSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 36,
                  child: FilledButton(
                    onPressed: _searching ? null : _search,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 12),
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    child: _btnChild(
                      _searching
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : const Icon(FluentIcons.search, size: 15),
                      Text(
                        UiText.t(context, 'Cari akun'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              InlineMessage(_error!, isError: true),
            ],
            if (_notFound) ...[
              const SizedBox(height: 10),
              _notFoundCard(context),
            ],
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                key: _resultsKey,
                children: [
                  Text(
                    UiText.t(context, 'Hasil pencarian'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '(${_results.length})',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.resources.textFillColorSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _resultsPanel(context),
            ],
          ],
        ),
      ),
    );
  }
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
