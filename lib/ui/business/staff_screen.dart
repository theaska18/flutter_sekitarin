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
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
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

  IconData _roleIcon(String role) {
    return switch (role) {
      'owner' => FluentIcons.shield,
      'manager' => FluentIcons.contact_info,
      'cashier' => FluentIcons.money,
      'courier' => FluentIcons.delivery_truck,
      _ => FluentIcons.contact,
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
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Text(
          UiText.t(
            dialogContext,
            'Manajer selalu memiliki semua izin.',
          ),
          style: TextStyle(
            fontSize: 11.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 5,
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
      ),
    );
  }

  Widget _fieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _roleCombo(
    BuildContext dialogContext,
    String role,
    ValueChanged<String> onChanged,
  ) {
    return ComboBox<String>(
      value: ['staff', 'manager', 'cashier', 'courier'].contains(role)
          ? role
          : 'staff',
      isExpanded: true,
      items: [
        for (final item in const ['staff', 'manager', 'cashier', 'courier'])
          ComboBoxItem(
            value: item,
            child: Row(
              children: [
                Icon(_roleIcon(item), size: 15),
                const SizedBox(width: 7),
                Text(_roleLabel(item)),
              ],
            ),
          ),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }

  Future<void> _add() async {
    final email = TextEditingController();
    final commission = TextEditingController(text: '0');
    var role = 'staff';
    final permissions = <String>{'orders', 'catalog', 'bookings'};
    String? emailError;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Row(
            children: [
              Icon(
                FluentIcons.add_friend,
                size: 18,
                color: FluentTheme.of(dialogContext).accentColor.normal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Tambah anggota'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Builder(
            builder: (context) {
              final media = MediaQuery.sizeOf(dialogContext);
              final landscape = media.width > media.height;
              final emailField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Email anggota'),
                  ),
                  TextBox(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    placeholder: 'nama@email.com',
                    prefix: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 10),
                      child: Icon(FluentIcons.mail, size: 15),
                    ),
                    suffix: emailError == null
                        ? null
                        : Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: Icon(
                              FluentIcons.error_badge,
                              size: 15,
                              color: dialogContext.sekitar.danger,
                            ),
                          ),
                    onChanged: (_) {
                      if (emailError != null) {
                        setDialogState(() => emailError = null);
                      }
                    },
                  ),
                  if (emailError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        emailError!,
                        style: TextStyle(
                          fontSize: 11,
                          color: dialogContext.sekitar.danger,
                        ),
                      ),
                    ),
                ],
              );
              final roleField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(dialogContext, UiText.t(dialogContext, 'Peran')),
                  _roleCombo(
                    dialogContext,
                    role,
                    (value) => setDialogState(() => role = value),
                  ),
                ],
              );
              final commissionField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Komisi (%)'),
                  ),
                  TextBox(
                    controller: commission,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    suffix: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Text(
                        '%',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _Scheme(dialogContext).onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              );
              final permissionsField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Izin akses'),
                  ),
                  _permissionChips(
                    dialogContext,
                    role,
                    permissions,
                    (key) => setDialogState(() {
                      if (!permissions.remove(key)) permissions.add(key);
                    }),
                  ),
                ],
              );
              if (landscape) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          emailField,
                          const SizedBox(height: 10),
                          roleField,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          commissionField,
                          const SizedBox(height: 10),
                          permissionsField,
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  emailField,
                  const SizedBox(height: 10),
                  roleField,
                  const SizedBox(height: 10),
                  commissionField,
                  const SizedBox(height: 10),
                  permissionsField,
                ],
              );
            },
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () {
                final value = email.text.trim();
                if (value.isEmpty ||
                    !value.contains('@') ||
                    !value.contains('.')) {
                  setDialogState(
                    () => emailError = UiText.t(dialogContext, 'Email tidak valid'),
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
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
      await _load(silent: true);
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
          title: Row(
            children: [
              Icon(
                FluentIcons.edit_contact,
                size: 18,
                color: FluentTheme.of(dialogContext).accentColor.normal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  UiText.t(dialogContext, 'Ubah anggota'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Builder(
            builder: (context) {
              final media = MediaQuery.sizeOf(dialogContext);
              final landscape = media.width > media.height;
              final header = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ('${member['display_name'] ?? ''}'.isNotEmpty) ...[
                    Text(
                      '${member['display_name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if ('${member['email'] ?? ''}'.isNotEmpty)
                      Text(
                        '${member['email']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _Scheme(dialogContext).onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
              final roleField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(dialogContext, UiText.t(dialogContext, 'Peran')),
                  _roleCombo(
                    dialogContext,
                    role,
                    (value) => setDialogState(() => role = value),
                  ),
                ],
              );
              final commissionField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Komisi (%)'),
                  ),
                  TextBox(
                    controller: commission,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 13),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    suffix: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Text(
                        '%',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _Scheme(dialogContext).onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              );
              final permissionsField = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(
                    dialogContext,
                    UiText.t(dialogContext, 'Izin akses'),
                  ),
                  _permissionChips(
                    dialogContext,
                    role,
                    permissions,
                    (key) => setDialogState(() {
                      if (!permissions.remove(key)) permissions.add(key);
                    }),
                  ),
                ],
              );
              if (landscape) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          header,
                          roleField,
                          const SizedBox(height: 10),
                          commissionField,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: permissionsField),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  roleField,
                  const SizedBox(height: 10),
                  commissionField,
                  const SizedBox(height: 10),
                  permissionsField,
                ],
              );
            },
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
      await _load(silent: true);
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
      await _load(silent: true);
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
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${member['display_name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if ('${member['email'] ?? ''}'.isNotEmpty)
              Text(
                '${member['email']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: _Scheme(dialogContext).onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              UiText.t(
                dialogContext,
                'Anggota akan kehilangan akses ke akun ini.',
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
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
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Anggota dihapus.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _initialOf(Map<String, dynamic> member) {
    final name = '${member['display_name'] ?? ''}'.trim();
    if (name.isEmpty) return '?';
    return name.characters.first.toUpperCase();
  }

  List<String> _permissionsOf(Map<String, dynamic> member) {
    if (member['permissions'] is List) {
      return [for (final item in member['permissions'] as List) '$item'];
    }
    return const [];
  }

  Future<void> _openMemberActions(
    BuildContext context,
    Map<String, dynamic> member,
  ) async {
    final name = '${member['display_name'] ?? ''}';
    final email = '${member['email'] ?? ''}';
    final currentRole = '${member['role'] ?? 'staff'}';
    final value = await showAppSheet<Object>(
      context: context,
      isScrollControlled: true,
      maxWidth: 460,
      builder: (sheetContext) {
        final theme = FluentTheme.of(sheetContext);
        final accent = theme.accentColor.normal;
        final muted = theme.resources.textFillColorSecondary;
        final danger = sheetContext.sekitar.danger;
        final cardColor = _Scheme(sheetContext).surfaceContainerHigh;
        final borderColor = theme.resources.dividerStrokeColorDefault;
        final media = MediaQuery.sizeOf(sheetContext);
        final landscape = media.width > media.height;

        final roles = const ['staff', 'manager', 'cashier', 'courier'];

        Widget roleTile(String role) {
          final selected = role == currentRole;
          final fg = selected
              ? accent
              : theme.resources.textFillColorPrimary;
          return SizedBox(
            height: 46,
            child: Button(
              onPressed: () => Navigator.of(sheetContext).pop(role),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 9),
                ),
                foregroundColor: WidgetStatePropertyAll(fg),
                backgroundColor: WidgetStatePropertyAll(
                  selected
                      ? Color.alphaBlend(
                          accent.withValues(alpha: 0.14),
                          cardColor,
                        )
                      : cardColor,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: selected
                          ? accent.withValues(alpha: 0.6)
                          : borderColor,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(_roleIcon(role), size: 16, color: fg),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _roleLabel(role),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(FluentIcons.check_mark, size: 13, color: fg),
                ],
              ),
            ),
          );
        }

        Widget actionTile({
          required IconData icon,
          required String label,
          required VoidCallback onTap,
          bool destructive = false,
        }) {
          final fg = destructive
              ? danger
              : theme.resources.textFillColorPrimary;
          return SizedBox(
            height: 44,
            child: Button(
              onPressed: onTap,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                foregroundColor: WidgetStatePropertyAll(fg),
                backgroundColor: WidgetStatePropertyAll(
                  destructive
                      ? Color.alphaBlend(
                          danger.withValues(alpha: 0.08),
                          cardColor,
                        )
                      : cardColor,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: destructive
                          ? danger.withValues(alpha: 0.35)
                          : borderColor,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!destructive)
                    Icon(FluentIcons.chevron_right, size: 12, color: muted),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.height * 0.86),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 6),
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 9),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              accent.withValues(alpha: 0.14),
                              cardColor,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            _initialOf(member),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (email.isNotEmpty)
                                Text(
                                  email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              accent.withValues(alpha: 0.12),
                              cardColor,
                            ),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            _roleLabel(currentRole),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    UiText.t(sheetContext, 'Peran'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol =
                          constraints.maxWidth >= 330 || landscape;
                      if (!twoCol) {
                        return Column(
                          children: [
                            for (var i = 0; i < roles.length; i++) ...[
                              if (i > 0) const SizedBox(height: 5),
                              roleTile(roles[i]),
                            ],
                          ],
                        );
                      }
                      return Column(
                        children: [
                          for (var i = 0; i < roles.length; i += 2)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: i + 2 < roles.length ? 5 : 0,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: roleTile(roles[i])),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: i + 1 < roles.length
                                        ? roleTile(roles[i + 1])
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 9),
                  const Divider(),
                  const SizedBox(height: 8),
                  actionTile(
                    icon: FluentIcons.edit_contact,
                    label: UiText.t(sheetContext, 'Ubah anggota'),
                    onTap: () => Navigator.of(sheetContext).pop('edit'),
                  ),
                  const SizedBox(height: 5),
                  actionTile(
                    icon: FluentIcons.delete,
                    label: UiText.t(sheetContext, 'Hapus anggota'),
                    destructive: true,
                    onTap: () => Navigator.of(sheetContext).pop('remove'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (value == null || !mounted) return;
    if (value == 'remove') {
      await _remove(member);
    } else if (value == 'edit') {
      await _editMember(member);
    } else if (value is String) {
      await _updateRole(member, value);
    }
  }

  Widget _memberCard(BuildContext context, Map<String, dynamic> member) {
    final scheme = _Scheme(context);
    final isOwner = member['role'] == 'owner';
    final role = '${member['role'] ?? 'staff'}';
    final name = '${member['display_name'] ?? ''}';
    final email = '${member['email'] ?? ''}';
    final commission = (member['commission_percent'] as num?) ?? 0;
    final permissions = _permissionsOf(member);
    final showPermissions =
        !isOwner && role != 'manager' && permissions.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.14),
                    scheme.surfaceContainerHigh,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  _initialOf(member),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (email.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (commission > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${UiText.t(context, 'Komisi (%)')} '
                          '${commission.toStringAsFixed(commission % 1 == 0 ? 0 : 1)}%',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: isOwner
                      ? Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.12),
                          scheme.surfaceContainerHigh,
                        )
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isOwner
                        ? scheme.primary.withValues(alpha: 0.35)
                        : scheme.outline,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _roleIcon(role),
                      size: 11,
                      color: isOwner
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _roleLabel(role),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isOwner
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isOwner)
                Tooltip(
                  message: UiText.t(context, 'Lainnya'),
                  child: IconButton(
                    iconButtonMode: IconButtonMode.small,
                    onPressed: _busy
                        ? null
                        : () => _openMemberActions(context, member),
                    icon: const Icon(FluentIcons.more_vertical, size: 16),
                  ),
                )
              else
                const SizedBox(width: 4),
            ],
          ),
          if (showPermissions)
            Padding(
              padding: const EdgeInsets.only(top: 7, right: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final key in permissions)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          scheme.primary.withValues(alpha: 0.07),
                          scheme.surfaceContainerHigh,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _permissionLabel(key),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.people_add,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            UiText.t(context, 'Belum ada anggota lain.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: FilledButton(
              onPressed: _busy ? null : _add,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add_friend, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    UiText.t(context, 'Tambah anggota'),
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
    );
  }

  Widget _errorState(BuildContext context) {
    final scheme = _Scheme(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                FluentIcons.error_badge,
                size: 21,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              UiText.t(context, 'Gagal memuat data.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                onPressed: () => _load(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      UiText.t(context, 'Coba lagi'),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final others = _members.where((m) => m['role'] != 'owner').toList();
    final owner = _members.where((m) => m['role'] == 'owner').toList();

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final twoCol = constraints.maxWidth >= 640 &&
              (constraints.maxWidth > constraints.maxHeight ||
                  constraints.maxWidth >= 760);
          const gap = 8.0;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final cardWidth = twoCol
                        ? (box.maxWidth - gap) / 2
                        : box.maxWidth;
                    Widget sized(Widget child) =>
                        SizedBox(width: cardWidth, child: child);

                    final ownerCards = [
                      for (final m in owner) sized(_memberCard(context, m)),
                    ];
                    final otherCards = [
                      for (final m in others) sized(_memberCard(context, m)),
                    ];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 2),
                          child: Row(
                            children: [
                              Icon(
                                FluentIcons.people,
                                size: 15,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${UiText.t(context, 'Anggota')} (${_members.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              if (_busy)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: ProgressRing(strokeWidth: 2),
                                ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            ...ownerCards,
                            ...otherCards,
                            if (others.isEmpty) sized(_emptyState(context)),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      );
    }

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        leading: businessBackButton(context),
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Anggota & staf')
              : '${UiText.t(context, 'Anggota & staf')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Tambah anggota'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : _add,
              icon: const Icon(FluentIcons.add_friend, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ColoredBox(
        color: scheme.surface,
        child: body(),
      ),
    );
  }
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => Color.alphaBlend(
        theme.accentColor.normal.withValues(alpha: 0.16),
        surface,
      );
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => surface;
  Color get surfaceContainerLow => surface;
  Color get surfaceContainer => surface;
  Color get surfaceContainerHigh => surface;
  Color get surfaceContainerHighest => Color.alphaBlend(
        theme.resources.controlFillColorDefault,
        surface,
      );
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
