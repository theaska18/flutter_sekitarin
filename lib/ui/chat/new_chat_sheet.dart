import 'dart:async';

import 'package:provider/provider.dart';

import '../../services/call_service.dart';
import '../../state/auth_store.dart';
import '../calls/call_status_screen.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import 'group_create_screen.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../theme.dart';

class NewChatSheet extends StatefulWidget {
  const NewChatSheet({super.key, this.title = 'Chat baru'});

  final String title;

  @override
  State<NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<NewChatSheet> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _searching = false;
  bool _calling = false;
  bool _showingSearch = false;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool _isOnline(Map<String, dynamic> account) {
    final type = account['type_code'];
    final business = type != null && type != 'personal';
    return business
        ? account['is_active'] == true
        : account['is_online'] == true;
  }

  Future<void> _loadContacts() async {
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (!mounted) return;
      setState(() {
        _items = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (_) {
      // A search can still be used when contacts fail.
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
    _debounce?.cancel();
    if (!query.startsWith('@')) {
      final wasSearching = _showingSearch;
      setState(() {
        _query = query;
        _showingSearch = false;
        _searching = false;
      });
      if (wasSearching) {
        _loadContacts();
      }
      return;
    }
    setState(() {
      _query = query;
      _showingSearch = true;
      _items = [];
    });
    if (query.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 350), _lookupExact);
  }

  Future<void> _lookupExact() async {
    final handle = _handleQuery;
    if (handle == null || handle.length < 3) return;
    setState(() => _searching = true);
    try {
      final auth = context.read<AuthStore>();
      final data = await auth.api.get(
        'accounts/lookup',
        query: {'handle': handle},
      );
      if (!mounted) return;
      final raw = data is Map ? data['accounts'] : null;
      final single = data is Map ? data['account'] : null;
      final list = raw is List && raw.isNotEmpty
          ? raw
          : (single is Map ? <Object>[single] : const <Object>[]);
      final ownIds = auth.accounts
          .map((account) => account['account_id'])
          .whereType<int>()
          .toSet();
      setState(() {
        _items = list
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => item['type_code'] == 'personal')
            .where((item) => '${item['handle'] ?? ''}'.toLowerCase() == handle)
            .where((item) => !ownIds.contains(item['account_id']))
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _call(Map<String, dynamic> item, String kind) async {
    if (_calling) return;
    final account = item['account'] is Map
        ? Map<String, dynamic>.from(item['account'] as Map)
        : item;
    final accountId = account['account_id'];
    if (accountId is! int) return;
    FocusScope.of(context).unfocus();
    setState(() => _calling = true);
    try {
      final api = context.read<AuthStore>().api;
      // The call API requires a saved contact or an existing conversation.
      // Starting the direct thread first lets a username search call anyone.
      final data = await api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
      });
      final conversation = data['conversation'];
      final myAccountId = conversation is Map && conversation['my_account_id'] is int
          ? conversation['my_account_id'] as int
          : null;
      final conversationId =
          conversation is Map && conversation['conversation_id'] is int
              ? conversation['conversation_id'] as int
              : null;
      final result = await CallService.instance.startDirectCall(
        accountId: accountId,
        kind: kind,
        conversationId: conversationId,
        callerAccountId: myAccountId,
      );
      if (result == null) {
        if (mounted) {
          showErrorSnack(
            context,
            UiText.t(context, 'Panggilan tidak dapat dimulai.'),
          );
        }
        return;
      }
      if (!mounted) return;
      await Navigator.of(context, rootNavigator: true).push(
        FluentPageRoute<void>(
          builder: (_) => CallStatusScreen(
            call: result['call'] as Map<String, dynamic>,
            jitsi: result['jitsi'] as Map<String, dynamic>,
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _start(Map<String, dynamic> item) async {
    final account = item['account'] is Map
        ? Map<String, dynamic>.from(item['account'] as Map)
        : item;
    final accountId = account['account_id'];
    if (accountId == null) return;
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
      });
      final conversation = data['conversation'];
      if (!mounted) return;
      if (conversation is Map) {
        Navigator.of(context).pop(Map<String, dynamic>.from(conversation));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final query = _query.toLowerCase();
    final visible = _showingSearch
        ? _items
        : _items.where((item) {
            final account = item['account'] is Map
                ? Map<String, dynamic>.from(item['account'] as Map)
                : item;
            if (account['type_code'] != 'personal') return false;
            if (query.isEmpty) return true;
            return '${account['display_name'] ?? ''} '
                    '${account['handle'] ?? ''}'
                .toLowerCase()
                .contains(query);
          }).toList();
    final bottom = media.viewInsets.bottom;
    // Keep the sheet fully on screen when the keyboard is open so the search
    // results are not pushed below it.
    final available = media.size.height - media.padding.top - bottom - 24;
    final loading = _loading || _searching;
    // Size to content (max ~6 rows) instead of a fixed 360dp sheet so few
    // contacts do not leave a large empty area, especially in landscape.
    final rows = visible.length > 6 ? 6 : visible.length;
    final listHeight = loading
        ? 64.0
        : visible.isEmpty
            ? 118.0
            : rows * 46.0;
    final desired = 22.0 + 32.0 + 6.0 + 34.0 + 6.0 + listHeight + 8.0;
    final maxHeight = available > 380.0 ? 380.0 : available;
    final height = desired > maxHeight ? maxHeight : desired;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: SizedBox(
        height: height < 150.0 ? (available < 150.0 ? available : 150.0) : height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 3, bottom: 4),
                decoration: BoxDecoration(
                  color: _schemeOf(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, widget.title),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 32,
                    child: Button(
                      style: _buttonStyle(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final conversation =
                            await Navigator.of(context)
                                .push<Map<String, dynamic>>(
                          FluentPageRoute(
                            builder: (_) => const GroupCreateScreen(),
                          ),
                        );
                        if (conversation != null && context.mounted) {
                          Navigator.of(context).pop(conversation);
                        }
                      },
                      child: _btnChild(
                        const Icon(FluentIcons.add_group, size: 15),
                        Text(UiText.t(context, 'Buat grup')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 34,
              child: TextBox(
                controller: _search,
                style: const TextStyle(fontSize: 12.5),
                onChanged: _onQueryChanged,
                onSubmitted: (value) {
                  FocusScope.of(context).unfocus();
                  if (value.trim().startsWith('@')) _lookupExact();
                },
                placeholder: UiText.t(context, 'Cari kontak atau @username…'),
                prefix: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 9),
                  child: Icon(FluentIcons.search, size: 16),
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (loading)
              const Expanded(child: Center(child: ProgressRing(strokeWidth: 2)))
            else if (visible.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              _schemeOf(context).surfaceContainerHighest,
                              _schemeOf(context).surface,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _showingSearch
                                ? FluentIcons.contact
                                : FluentIcons.people,
                            size: 22,
                            color: _schemeOf(context).onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_showingSearch) ...[
                          Text(
                            UiText.t(context, 'Akun tidak ditemukan'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            UiText.t(
                              context,
                              'Periksa kembali username-nya. Pencarian harus '
                              'sama persis dan tidak perlu menulis @.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: _schemeOf(context).onSurfaceVariant,
                            ),
                          ),
                        ] else
                          Text(
                            UiText.t(
                              context,
                              'Belum ada kontak personal.\nKetik nama atau @username untuk mencari.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final account = item['account'] is Map
                        ? Map<String, dynamic>.from(item['account'] as Map)
                        : item;
                    final type = account['type_code'] as String?;
                    final online = _isOnline(account);
                    return HoverButton(
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        _start(item);
                      },
                      builder: (context, states) => Container(
                        height: 46,
                        padding: const EdgeInsets.only(left: 8, right: 0),
                        color: states.isHovered
                            ? FluentTheme.of(context)
                                .resources
                                .subtleFillColorSecondary
                            : Colors.transparent,
                        child: Row(
                          children: [
                            AccountTypeAvatar(
                              account: account,
                              radius: 17,
                              token:
                                  context.read<AuthStore>().api.accessToken,
                              showStatusDot: online,
                              backgroundColor: typeColor(context, type)
                                  .withValues(alpha: 0.15),
                              foregroundColor: typeColor(context, type),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item['alias'] ?? account['display_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13.5),
                                  ),
                                  Text(
                                    '@${account['handle'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            _callAction(
                              context,
                              tooltip: UiText.t(context, 'Panggilan suara'),
                              icon: FluentIcons.phone,
                              onPressed:
                                  _calling ? null : () => _call(item, 'voice'),
                            ),
                            _callAction(
                              context,
                              tooltip: UiText.t(context, 'Panggilan video'),
                              icon: FluentIcons.video,
                              onPressed:
                                  _calling ? null : () => _call(item, 'video'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _callAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 34,
        height: 34,
        child: IconButton(
          icon: Icon(icon, size: 18),
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
      ),
    );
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
  EdgeInsetsGeometry? padding, TextStyle? textStyle,
}) {
  return ButtonStyle(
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
