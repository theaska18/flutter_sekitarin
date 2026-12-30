import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Owner-facing staff management for a business account: add members by
/// email, change their role (manager/staff), or remove them.
class StaffScreen extends StatefulWidget {
  const StaffScreen({
    super.key,
    required this.accountId,
    this.accountName = '',
  });

  final int accountId;
  final String accountName;

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'accounts/${widget.accountId}/members',
            accountId: '${widget.accountId}',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _members = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _roleLabel(String role) {
    return switch (role) {
      'owner' => UiText.t(context, 'Pemilik'),
      'manager' => UiText.t(context, 'Manajer'),
      'cashier' => UiText.t(context, 'Kasir'),
      'courier' => UiText.t(context, 'Kurir'),
      _ => UiText.t(context, 'Staf'),
    };
  }

  static const _permissionKeys = [
    'orders',
    'catalog',
    'finance',
    'outlets',
    'staff',
    'shifts',
    'bookings',
  ];

  String _permissionLabel(String key) {
    return switch (key) {
      'orders' => UiText.t(context, 'Pesanan'),
      'catalog' => UiText.t(context, 'Katalog'),
      'finance' => UiText.t(context, 'Keuangan'),
      'outlets' => UiText.t(context, 'Outlet'),
      'staff' => UiText.t(context, 'Staf'),
      'shifts' => UiText.t(context, 'Shift'),
      'bookings' => UiText.t(context, 'Booking'),
      _ => key,
    };
  }

  Widget _permissionChips(
    BuildContext dialogContext,
    String role,
    Set<String> selected,
    ValueChanged<String> onToggle,
  ) {
    final scheme = _Scheme(dialogContext);
    if (role == 'manager') {
      return Text(
        UiText.t(
          dialogContext,
          'Manajer selalu memiliki semua izin.',
        ),
        style: TextStyle(
          fontSize: 11.5,
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final key in _permissionKeys)
          ToggleButton(
            checked: selected.contains(key),
            onChanged: (_) => onToggle(key),
            child: Text(
              _permissionLabel(key),
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
      ],
    );
  }

  Future<void> _add() async {
    final email = TextEditingController();
    final commission = TextEditingController(text: '0');
    var role = 'staff';
    final permissions = <String>{'orders', 'catalog', 'bookings'};
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Tambah anggota')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(UiText.t(dialogContext, 'Email anggota'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                Text(UiText.t(dialogContext, 'Peran'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                ComboBox<String>(
                  value: role,
                  isExpanded: true,
                  items: [
                    for (final item in const [
                      'staff',
                      'manager',
                      'cashier',
                      'courier',
                    ])
                      ComboBoxItem(
                        value: item,
                        child: Text(_roleLabel(item)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                const SizedBox(height: 8),
                Text(UiText.t(dialogContext, 'Komisi (%)'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: commission,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 10),
                Text(
                  UiText.t(dialogContext, 'Izin akses'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                _permissionChips(
                  dialogContext,
                  role,
                  permissions,
                  (key) => setDialogState(() {
                    if (!permissions.remove(key)) permissions.add(key);
                  }),
                ),
              ],
            ),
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
      ),
    );
    final commissionValue = double.tryParse(commission.text.trim()) ?? 0;
    if (confirmed != true || !mounted) {
      email.dispose();
      commission.dispose();
      return;
    }
    final value = email.text.trim();
    email.dispose();
    commission.dispose();
    if (value.isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/members',
            {
              'email': value,
              'role': role,
              'commission_percent': commissionValue.clamp(0, 100),
              'permissions': permissions.toList(),
            },
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Anggota ditambahkan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editMember(Map<String, dynamic> member) async {
    var role = (member['role'] ?? 'staff').toString();
    final commission = TextEditingController(
      text: ((member['commission_percent'] as num?) ?? 0).toStringAsFixed(0),
    );
    final permissions = <String>{
      if (member['permissions'] is List)
        for (final item in member['permissions'] as List) '$item',
    };
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Ubah anggota')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(UiText.t(dialogContext, 'Peran'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                ComboBox<String>(
                  value: ['staff', 'manager', 'cashier', 'courier']
                          .contains(role)
                      ? role
                      : 'staff',
                  isExpanded: true,
                  items: [
                    for (final item in const [
                      'staff',
                      'manager',
                      'cashier',
                      'courier',
                    ])
                      ComboBoxItem(
                        value: item,
                        child: Text(_roleLabel(item)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                const SizedBox(height: 8),
                Text(UiText.t(dialogContext, 'Komisi (%)'),
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: commission,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 10),
                Text(
                  UiText.t(dialogContext, 'Izin akses'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                _permissionChips(
                  dialogContext,
                  role,
                  permissions,
                  (key) => setDialogState(() {
                    if (!permissions.remove(key)) permissions.add(key);
                  }),
                ),
              ],
            ),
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
      ),
    );
    final commissionValue =
        (double.tryParse(commission.text.trim()) ?? 0).clamp(0, 100);
    commission.dispose();
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/members/${member['user_id']}',
            {
              'role': role,
              'commission_percent': commissionValue,
              'permissions': permissions.toList(),
            },
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Peran diperbarui.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateRole(Map<String, dynamic> member, String role) async {
    if (role == member['role']) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.patch(
            'accounts/${widget.accountId}/members/${member['user_id']}',
            {'role': role},
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Peran diperbarui.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> member) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus anggota')),
        content: Text('${member['display_name'] ?? ''}'),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'accounts/${widget.accountId}/members/${member['user_id']}',
            accountId: '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Anggota dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final others = _members.where((m) => m['role'] != 'owner').toList();
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Anggota & staf')
              : '${UiText.t(context, 'Anggota & staf')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Tambah anggota'),
            child: IconButton(
              onPressed: _busy ? null : _add,
              icon: const Icon(FluentIcons.add_friend),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : ListView.separated(
              itemCount: _members.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (context, index) {
                final member = _members[index];
                final isOwner = member['role'] == 'owner';
                return ListTile(
                  leading: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${member['display_name'] ?? '?'}'
                          .characters
                          .first
                          .toUpperCase(),
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  title: Text(
                    '${member['display_name'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${member['email'] ?? ''}${((member['commission_percent'] as num?) ?? 0) > 0 ? ' · ${UiText.t(context, 'Komisi (%)')} ${(member['commission_percent'] as num).toStringAsFixed(0)}%' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: isOwner
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: scheme.outline),
                          ),
                          child: Text(
                            _roleLabel('owner'),
                            style: const TextStyle(fontSize: 11),
                          ),
                        )
                      : Tooltip(
                          message: UiText.t(context, 'Lainnya'),
                          child: IconButton(
                            icon: const Icon(FluentIcons.more_vertical),
                            onPressed: _busy
                                ? null
                                : () async {
                                    final value =
                                        await _showActionMenu<String>(context, [
                                      for (final role in const [
                                        'staff',
                                        'manager',
                                        'cashier',
                                        'courier'
                                      ])
                                        (
                                          value: role,
                                          child: Text(
                                            _roleLabel(role),
                                            style: TextStyle(
                                              fontWeight: member['role'] == role
                                                  ? FontWeight.w700
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                        ),
                                      (
                                        value: 'edit',
                                        child: Text(
                                            UiText.t(context, 'Ubah anggota')),
                                      ),
                                      (
                                        value: 'remove',
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Divider(),
                                            Text(
                                              UiText.t(context, 'Hapus anggota'),
                                              style:
                                                  TextStyle(color: scheme.error),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ]);
                                    if (value == null || !mounted) return;
                                    if (value == 'remove') {
                                      _remove(member);
                                    } else if (value == 'edit') {
                                      _editMember(member);
                                    } else {
                                      _updateRole(member, value);
                                    }
                                  },
                          ),
                        ),
                );
              },
            ),
      floatingActionButton: others.isEmpty && !_loading
          ? null
          : null,
    );
  }
}

Future<T?> _showActionMenu<T>(
  BuildContext context,
  List<({T value, Widget child})> items,
) {
  return showAppSheet<T>(
    context: context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              ListTile(
                title: item.child,
                onPressed: () => Navigator.of(sheetContext).pop(item.value),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
