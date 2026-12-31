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

  void _toggleMember(Map<String, dynamic> account, bool checked) {
    final id = account['account_id'];
    if (id is! int) return;
    setState(() {
      if (checked) {
        _selected[id] = account;
      } else {
        _selected.remove(id);
      }
    });
  }

  Widget _fieldLabel(BuildContext context, String text) {
    final theme = FluentTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: theme.resources.textFillColorSecondary,
        ),
      ),
    );
  }

  Widget _formColumn(BuildContext context) {
    final theme = FluentTheme.of(context);
    final boxStyle = TextStyle(
      fontSize: 12.5,
      color: theme.resources.textFillColorPrimary,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(context, UiText.t(context, 'Nama grup')),
        SizedBox(
          height: 36,
          child: TextBox(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            style: boxStyle,
            prefix: const Padding(
              padding: EdgeInsetsDirectional.only(start: 9),
              child: Icon(FluentIcons.group, size: 16),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _fieldLabel(context, UiText.t(context, 'Tambah lewat username')),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextBox(
                  controller: _username,
                  onSubmitted: (_) => _searchUsername(),
                  style: boxStyle,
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
            _iconBtnFilled(
              onPressed: _searchUsername,
              icon: const Icon(FluentIcons.add_friend, size: 18),
            ),
          ],
        ),
      ],
    );
  }

  Widget _selectedCount(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Row(
      children: [
        Icon(
          FluentIcons.people,
          size: 15,
          color: theme.accentColor.defaultBrushFor(theme.brightness),
        ),
        const SizedBox(width: 5),
        Text(
          UiText.t(context, '{0} anggota dipilih', ['${_selected.length}']),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _memberRow(BuildContext context, Map<String, dynamic> account) {
    final theme = FluentTheme.of(context);
    final scheme = _SchemeOf(context);
    final id = account['account_id'];
    final selected = _selected.containsKey(id);
    final type = account['type_code'] as String?;
    return HoverButton(
      onPressed: () => _toggleMember(account, !selected),
      builder: (context, states) => Container(
        height: 46,
        padding: const EdgeInsetsDirectional.only(start: 6, end: 10),
        color: selected
            ? Color.alphaBlend(
                theme.accentColor.defaultBrushFor(theme.brightness)
                    .withValues(alpha: 0.10),
                scheme.panel,
              )
            : (states.isHovered
                ? theme.resources.subtleFillColorSecondary
                : Colors.transparent),
        child: Row(
          children: [
            Checkbox(
              checked: selected,
              onChanged: (checked) =>
                  _toggleMember(account, checked == true),
            ),
            const SizedBox(width: 10),
            _CircleAvatar(
              size: 32,
              backgroundColor:
                  typeColor(context, type).withValues(alpha: 0.15),
              child: TypeGlyph(
                type: type,
                size: 16,
                color: typeColor(context, type),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${account['display_name'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '@${account['handle'] ?? ''}',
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
          ],
        ),
      ),
    );
  }

  Widget _membersPanel(
    BuildContext context,
    List<Map<String, dynamic>> contacts, {
    required bool scrollable,
  }) {
    final scheme = _SchemeOf(context);
    final rows = <Widget>[];
    for (var i = 0; i < contacts.length; i++) {
      if (i > 0) {
        rows.add(Divider(
          size: 1,
          style: DividerThemeData(
            thickness: 0.5,
            decoration: BoxDecoration(color: scheme.outlineVariant),
          ),
        ));
      }
      rows.add(_memberRow(context, contacts[i]));
    }
    final panel = Container(
      decoration: BoxDecoration(
        color: scheme.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: scrollable
          ? ListView(padding: EdgeInsets.zero, children: rows)
          : Column(children: rows),
    );
    if (contacts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentIcons.people,
                size: 30,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 6),
              Text(
                UiText.t(
                  context,
                  'Belum ada kontak. Tambah lewat username.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return panel;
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
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final theme = FluentTheme.of(context);
    final body = _loading
        ? const Center(child: ProgressRing())
        : LayoutBuilder(
            builder: (context, constraints) {
              final wide = landscape || constraints.maxWidth >= 700;
              if (wide) {
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(
                              child: _formColumn(context),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 6,
                            child: Builder(
                              builder: (context) {
                                final rowsHeight = contacts.isEmpty
                                    ? 0.0
                                    : contacts.length * 46.0 +
                                        (contacts.length > 1
                                            ? (contacts.length - 1) * 1.0
                                            : 0.0) +
                                        2.0;
                                final maxPanel = constraints.maxHeight - 60.0;
                                final panelHeight = rowsHeight > maxPanel
                                    ? maxPanel
                                    : rowsHeight;
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _selectedCount(context),
                                    const SizedBox(height: 6),
                                    if (contacts.isEmpty)
                                      _membersPanel(
                                        context,
                                        contacts,
                                        scrollable: false,
                                      )
                                    else
                                      SizedBox(
                                        height: panelHeight,
                                        child: _membersPanel(
                                          context,
                                          contacts,
                                          scrollable: true,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                children: [
                  _formColumn(context),
                  const SizedBox(height: 12),
                  _selectedCount(context),
                  const SizedBox(height: 6),
                  _membersPanel(context, contacts, scrollable: false),
                ],
              );
            },
          );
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
        title: Text(UiText.t(context, 'Buat grup')),
        actions: [
          SizedBox(
            height: 32,
            child: Button(
              onPressed: _creating ? null : _create,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
              child: _creating
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(
                      UiText.t(context, 'Buat'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }
}

class _SchemeOf {
  _SchemeOf(BuildContext context) {
    final t = FluentTheme.of(context);
    primary = t.accentColor.normal;
    onSurfaceVariant = t.resources.textFillColorSecondary;
    outlineVariant = t.resources.dividerStrokeColorDefault;
    panel = Color.alphaBlend(t.cardColor, t.micaBackgroundColor);
  }
  late final Color primary;
  late final Color onSurfaceVariant;
  late final Color outlineVariant;
  late final Color panel;
}

Widget _iconBtnFilled({
  required Widget icon,
  VoidCallback? onPressed,
}) {
  return Builder(builder: (context) {
    final theme = FluentTheme.of(context);
    final base = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(theme.accentColor.normal),
      foregroundColor: WidgetStatePropertyAll(
        theme.accentColor.basedOnLuminance(),
      ),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(icon: icon, onPressed: onPressed, style: base),
    );
  });
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({this.backgroundColor, this.child, this.size = 32});
  final Color? backgroundColor;
  final Widget? child;
  final double size;
  @override
  Widget build(BuildContext context) {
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
