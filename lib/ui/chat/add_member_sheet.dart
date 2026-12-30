import 'dart:async';

import 'package:provider/provider.dart';

import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/highlight_text.dart';
import 'package:fluent_ui/fluent_ui.dart';

/// Picks a group member from saved contacts or by username search (including
/// accounts that are not in the contacts list yet). Returns the handle.
class AddMemberSheet extends StatefulWidget {
  const AddMemberSheet({super.key, this.excludeHandles = const {}});

  final Set<String> excludeHandles;

  @override
  State<AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends State<AddMemberSheet> {
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _contacts = [];
  List<Map<String, dynamic>> _accounts = [];
  bool _loading = true;
  bool _searching = false;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (!mounted) return;
      setState(() {
        _contacts = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => item['account'] is Map
                    ? Map<String, dynamic>.from(item['account'] as Map)
                    : Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (_) {
      // Username search still works.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? get _handleQuery {
    final query = _query.trim();
    if (!query.startsWith('@')) return null;
    final handle = query.substring(1).toLowerCase();
    return handle.isEmpty ? null : handle;
  }

  void _onQueryChanged(String value) {
    final query = value.trim();
    setState(() {
      _query = query;
      if (!query.startsWith('@')) _accounts = [];
    });
    _debounce?.cancel();
    if (!query.startsWith('@') || query.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 350), _lookupExact);
  }

  Future<void> _lookupExact() async {
    final handle = _handleQuery;
    if (handle == null || handle.length < 3) return;
    setState(() => _searching = true);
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
      setState(() {
        _accounts = list
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => item['type_code'] == 'personal')
            .where((item) => '${item['handle'] ?? ''}'.toLowerCase() == handle)
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => _accounts = []);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  bool _excluded(Map<String, dynamic> account) {
    final handle = '${account['handle'] ?? ''}'.toLowerCase();
    return widget.excludeHandles.contains(handle);
  }

  bool _matches(Map<String, dynamic> account, String query) {
    if (query.isEmpty) return true;
    return '${account['display_name'] ?? ''} ${account['handle'] ?? ''}'
        .toLowerCase()
        .contains(query);
  }

  Widget _tile(Map<String, dynamic> account, String label) {
    final token = context.read<AuthStore>().api.accessToken;
    final highlight = _query.trim().replaceFirst(RegExp('^@'), '');
    return GestureDetector(onTap: () => Navigator.of(context).pop('${account['handle'] ?? ''}'), child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 22, 6),
        child: Row(
          children: [
            AccountTypeAvatar(
              account: account,
              radius: 20,
              token: token,
              showStatusDot: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HighlightText(
                    '${account['display_name'] ?? account['handle'] ?? ''}',
                    query: highlight,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  HighlightText(
                    label,
                    query: highlight,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, height: 1.15),
                  ),
                ],
              ),
            ),
            const Icon(FluentIcons.add_friend, size: 20),
          ],
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available = media.size.height - media.padding.top - 80;
    final height = available.clamp(320.0, 620.0);
    final query = _query.toLowerCase();
    final isHandleQuery = _handleQuery != null;
    final personalContacts = _contacts.where(
      (account) => account['type_code'] == 'personal',
    );
    final contacts = isHandleQuery
        ? const <Map<String, dynamic>>[]
        : personalContacts
            .where((account) => !_excluded(account) && _matches(account, query))
            .toList();
    final accounts = isHandleQuery
        ? _accounts.where((account) => !_excluded(account)).toList()
        : const <Map<String, dynamic>>[];
    final children = <Widget>[
      for (final account in contacts)
        _tile(account, '@${account['handle'] ?? ''}'),
      for (final account in accounts)
        _tile(account, '@${account['handle'] ?? ''}'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 4, bottom: 6),
                decoration: BoxDecoration(
                  color: FluentTheme.of(context)
                      .resources
                      .textFillColorSecondary
                      .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                UiText.t(context, 'Tambah anggota'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextBox(controller: _search, onChanged: _onQueryChanged, placeholder: UiText.t(context, 'Cari kontak atau @username…'), prefix: const Padding(padding: EdgeInsetsDirectional.only(start: 10), child: Icon(FluentIcons.search))),
            ),
            const SizedBox(height: 4),
            if (_loading || _searching)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: ProgressRing()),
              )
            else if (children.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    UiText.t(
                      context,
                      'Ketik nama untuk mencari kontak, atau @username lengkap untuk mencari akun personal.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: children,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

