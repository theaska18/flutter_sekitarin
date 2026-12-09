import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/highlight_text.dart';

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

  bool _isOnline(Map<String, dynamic> account) {
    final type = account['type_code'];
    final business = type != null && type != 'personal';
    return business
        ? account['is_active'] == true
        : account['is_online'] == true;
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            UiText.t(context, '{0} ditambahkan ke kontak.', [name]),
          ),
        ),
      );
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
    final scheme = Theme.of(context).colorScheme;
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
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_add_alt_1, size: 20),
            const SizedBox(width: 8),
            Text(UiText.t(context, 'Tambah kontak')),
          ],
        ),
      ),
      body: ReadableWidth(
        maxWidth: 640,
        child: ListView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              UiText.t(
                context,
                'Masukkan username lengkap, misalnya aska.development. '
                'Pencarian harus sama persis.',
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _username,
              autocorrect: false,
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
              decoration: InputDecoration(
                labelText: UiText.t(context, 'Username'),
                prefixText: '@',
              ),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _searching ? null : _search,
              icon: _searching
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search),
              label: Text(UiText.t(context, 'Cari akun')),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_notFound) ...[
              const SizedBox(height: 18),
              _notFoundCard(context),
            ],
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                key: _resultsKey,
                children: [
                  Text(
                    UiText.t(context, 'Hasil pencarian'),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '(${_results.length})',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ],
            for (final account in _results) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      AccountTypeAvatar(
                        account: account,
                        radius: 24,
                        token: context.read<AuthStore>().api.accessToken,
                        showStatusDot: true,
                        backgroundColor:
                            typeColor(account['type_code'] as String?)
                                .withValues(alpha: 0.15),
                        foregroundColor:
                            typeColor(account['type_code'] as String?),
                      ),
                      const SizedBox(width: 12),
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
                                color: Theme.of(context).colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            HighlightText(
                              '@${account['handle'] ?? ''}',
                              query: _lastHandle ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            if (_isOnline(account)) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    UiText.t(context, 'Online'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Builder(builder: (context) {
                        final already =
                            _contactIds.contains(account['account_id']);
                        return FilledButton.icon(
                          onPressed: already || _adding
                              ? null
                              : () => _add(account),
                          style: FilledButton.styleFrom(
                            // The app theme uses Size.fromHeight (infinite
                            // width); override it inside this Row so the
                            // button does not swallow the name text.
                            minimumSize: const Size(0, 38),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: already
                                ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                : Theme.of(context).colorScheme.primary,
                            foregroundColor: already
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Theme.of(context).colorScheme.onPrimary,
                            disabledBackgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            disabledForegroundColor: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          icon: Icon(
                            already
                                ? Icons.check_circle_outline
                                : Icons.person_add_alt_1,
                            size: 16,
                          ),
                          label: Text(
                            UiText.t(
                              context,
                              already ? 'Sudah di kontak' : 'Tambah',
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
