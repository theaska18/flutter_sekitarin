import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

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
    final scheme = Theme.of(dialogContext).colorScheme;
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
          FilterChip(
            label: Text(
              _permissionLabel(key),
              style: const TextStyle(fontSize: 11.5),
            ),
            selected: selected.contains(key),
            onSelected: (_) => onToggle(key),
          ),
      ],
    );
  }

  Future<void> _add() async {
    final email = TextEditingController();
    final commission = TextEditingController(text: '0');
    var role = 'staff';
    final permissions = <String>{'orders', 'catalog', 'bookings'};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Tambah anggota')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Email anggota'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Peran'),
                    isDense: true,
                  ),
                  items: [
                    for (final item in const [
                      'staff',
                      'manager',
                      'cashier',
                      'courier',
                    ])
                      DropdownMenuItem(
                        value: item,
                        child: Text(_roleLabel(item)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commission,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Komisi (%)'),
                    isDense: true,
                  ),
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
            TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Anggota ditambahkan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editMember(Map<String, dynamic> member) async {
    var role = '${member['role'] ?? 'staff'}';
    final commission = TextEditingController(
      text: '${((member['commission_percent'] as num?) ?? 0).toStringAsFixed(0)}',
    );
    final permissions = <String>{
      if (member['permissions'] is List)
        for (final item in member['permissions'] as List) '$item',
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Ubah anggota')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: ['staff', 'manager', 'cashier', 'courier']
                          .contains(role)
                      ? role
                      : 'staff',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Peran'),
                    isDense: true,
                  ),
                  items: [
                    for (final item in const [
                      'staff',
                      'manager',
                      'cashier',
                      'courier',
                    ])
                      DropdownMenuItem(
                        value: item,
                        child: Text(_roleLabel(item)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commission,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Komisi (%)'),
                    isDense: true,
                  ),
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
            TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Peran diperbarui.'))),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Peran diperbarui.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> member) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus anggota')),
        content: Text('${member['display_name'] ?? ''}'),
        actions: [
          TextButton(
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Anggota dihapus.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final others = _members.where((m) => m['role'] != 'owner').toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.accountName.isEmpty
              ? UiText.t(context, 'Anggota & staf')
              : '${UiText.t(context, 'Anggota & staf')} · ${widget.accountName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Tambah anggota'),
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.person_add_alt_1),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              itemCount: _members.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final member = _members[index];
                final isOwner = member['role'] == 'owner';
                return ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.primaryContainer,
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
                      ? Chip(
                          label: Text(
                            _roleLabel('owner'),
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        )
                      : PopupMenuButton<String>(
                          enabled: !_busy,
                          onSelected: (value) {
                            if (value == 'remove') {
                              _remove(member);
                            } else if (value == 'edit') {
                              _editMember(member);
                            } else {
                              _updateRole(member, value);
                            }
                          },
                          itemBuilder: (_) => [
                            for (final role in const ['staff', 'manager', 'cashier', 'courier'])
                              PopupMenuItem(
                                height: 40,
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
                            PopupMenuItem(
                              height: 40,
                              value: 'edit',
                              child: Text(UiText.t(context, 'Ubah anggota')),
                            ),
                            const PopupMenuDivider(height: 1),
                            PopupMenuItem(
                              height: 40,
                              value: 'remove',
                              child: Text(
                                UiText.t(context, 'Hapus anggota'),
                                style: TextStyle(color: scheme.error),
                              ),
                            ),
                          ],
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
