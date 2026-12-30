import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../theme.dart';
import '../widgets/type_glyph.dart';

class GroupCreateScreen extends StatefulWidget {
  const GroupCreateScreen({super.key});

  @override
  State<GroupCreateScreen> createState() => _GroupCreateScreenState();
}

class _GroupCreateScreenState extends State<GroupCreateScreen> {
  final _title = TextEditingController();
  final _username = TextEditingController();
  final Map<int, Map<String, dynamic>> _selected = {};
  List<Map<String, dynamic>> _contacts = [];
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _title.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    try {
      final data = await context.read<AuthStore>().api.get('contacts');
      if (!mounted) return;
      setState(() {
        _contacts = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (_) {
      // Search by username still works.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _searchUsername() async {
    final handle = normalizeUsername(_username.text);
    if (!validUsername(handle)) {
      showErrorSnack(context, UiText.t(context, 'Username tidak valid.'));
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'accounts/lookup',
        query: {'handle': handle},
      );
      final account = data is Map ? data['account'] : null;
      if (account is! Map) return;
      final map = Map<String, dynamic>.from(account);
      final id = map['account_id'] as int;
      if (_selected.containsKey(id)) {
        if (mounted) {
          showErrorSnack(context, UiText.t(context, 'Akun sudah dipilih.'));
        }
        return;
      }
      setState(() {
        _selected[id] = map;
        _username.clear();
      });
    } on ApiException catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _create() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Judul grup wajib diisi.'));
      return;
    }
    if (_selected.isEmpty) {
      showErrorSnack(
        context,
        UiText.t(context, 'Pilih minimal satu anggota.'),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'group',
        'title': title,
        'member_account_ids': _selected.keys.toList(),
      });
      final conversation = data['conversation'];
      if (!mounted) return;
      if (conversation is Map) {
        Navigator.of(context).pop(Map<String, dynamic>.from(conversation));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = <Map<String, dynamic>>[];
    final seen = <int>{};
    for (final item in _contacts) {
      final account = item['account'] is Map
          ? Map<String, dynamic>.from(item['account'] as Map)
          : item;
      final id = account['account_id'];
      if (id is int && seen.add(id)) contacts.add(account);
    }
    for (final account in _selected.values) {
      final id = account['account_id'];
      if (id is int && seen.add(id)) contacts.add(account);
    }
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(UiText.t(context, 'Buat grup')), actions: [
          Button(
            onPressed: _creating ? null : _create,
            child: _creating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Buat')),
          ),
        ]), body: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(context, 'Nama grup'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: _title, textCapitalization: TextCapitalization.sentences, prefix: const Icon(FluentIcons.group))]),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(context, 'Tambah lewat username'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: _username, onSubmitted: (_) => _searchUsername(), prefix: Text('@'))]),
                    ),
                    const SizedBox(width: 8),
                    _iconBtnFilled(
                      onPressed: _searchUsername,
                      icon: const Icon(FluentIcons.add_friend),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  UiText.t(
                    context,
                    '{0} anggota dipilih',
                    ['${_selected.length}'],
                  ),
                  style: FluentTheme.of(context).typography.bodyStrong,
                ),
                const SizedBox(height: 8),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        UiText.t(
                          context,
                          'Belum ada kontak. Tambah lewat username.',
                        ),
                      ),
                    ),
                  )
                else
                  Card(child: Column(
                      children: [
                        for (final account in contacts)
                          ListTile(contentPadding: EdgeInsets.zero, title: Text('${account['display_name'] ?? ''}'), subtitle: Text('@${account['handle'] ?? ''}'), leading: Row(mainAxisSize: MainAxisSize.min, children: [Checkbox(checked: _selected.containsKey(account['account_id']), onChanged: (checked) {
                              final id = account['account_id'] as int;
                              setState(() {
                                if (checked == true) {
                                  _selected[id] = account;
                                } else {
                                  _selected.remove(id);
                                }
                              });
                            }), const SizedBox(width: 8), _CircleAvatar(backgroundColor:
                                  typeColor(context, account['type_code'] as String?)
                                      .withValues(alpha: 0.15), child: TypeGlyph(
                                type: account['type_code'] as String?,
                                size: 18,
                                color:
                                    typeColor(context, account['type_code'] as String?),
                              ))])),
                      ],
                    )),
              ],
            ));
  }
}

Widget _iconBtn({
  required Widget icon, VoidCallback? onPressed, ButtonStyle? style,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
    style: style,
  );
  return button;
}

Widget _iconBtnFilled({
  required Widget icon, VoidCallback? onPressed,
}) {
  return Builder(builder: (context) {
    final theme = FluentTheme.of(context);
    final base = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(theme.accentColor.normal),
      foregroundColor: WidgetStatePropertyAll(theme.accentColor.basedOnLuminance()),
    );
    return _iconBtn(icon: icon, onPressed: onPressed, style: base);
  });
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({this.backgroundColor, this.child});
  final Color? backgroundColor;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final size = 20.0 * 2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: backgroundColor ?? context.sekitar.muted.withValues(alpha: 0.15),
      ),
      child: child,
    );
  }
}
