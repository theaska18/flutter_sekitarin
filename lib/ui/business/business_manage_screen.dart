import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../profile/business_location_screen.dart';

/// Business workspace opened from the Akun tab. Non-driver businesses manage
/// their products/services here; the gear in the app bar opens the full
/// profile/location settings.
class BusinessManageScreen extends StatefulWidget {
  const BusinessManageScreen({super.key, required this.accountId});

  final int accountId;

  @override
  State<BusinessManageScreen> createState() => _BusinessManageScreenState();
}

class _BusinessManageScreenState extends State<BusinessManageScreen> {
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _services = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}'),
        api.get(
          'accounts/${widget.accountId}/services',
          query: {'include_inactive': '1'},
        ),
      ]);
      if (!mounted) return;
      final account = results[0] is Map ? results[0]['account'] : null;
      final services = results[1] is Map && results[1]['data'] is List
          ? (results[1]['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _account = account is Map
            ? Map<String, dynamic>.from(account)
            : _account;
        _services = services;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        showErrorSnack(context, error);
      }
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BusinessLocationScreen(accountId: widget.accountId),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _editService([Map<String, dynamic>? service]) async {
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ServiceDialog(service: service),
    );
    if (payload == null || !mounted) return;
    final api = context.read<AuthStore>().api;
    try {
      if (service == null) {
        await api.post('accounts/${widget.accountId}/services', payload);
      } else {
        await api.patch('services/${service['service_id']}', payload);
      }
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).serviceSaved)),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteService(Map<String, dynamic> service) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.delete),
        content: Text('${service['name'] ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete(
            'services/${service['service_id']}',
          );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.serviceDeleted)),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _kindLabel(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'product' => l10n.serviceProduct,
      'ride' => l10n.serviceRide,
      _ => l10n.serviceService,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final name = '${_account?['display_name'] ?? ''}';
    final typeCode = '${_account?['type_code'] ?? ''}';
    final isDriver =
        typeCode.startsWith('driver_') || typeCode == 'courier';
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? l10n.sectionAccount : name),
        actions: [
          IconButton(
            tooltip: l10n.businessSettings,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: (_loading || isDriver)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _editService(),
              icon: const Icon(Icons.add),
              label: Text(l10n.addService),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : isDriver
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline,
                            size: 42, color: scheme.primary),
                        const SizedBox(height: 14),
                        Text(
                          l10n.driverNoCatalog,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Text(
                      l10n.businessServices,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_services.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: Text(l10n.emptyServices)),
                    ),
                  for (final service in _services)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          '${service['name'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${_kindLabel(l10n, '${service['kind'] ?? 'service'}')}'
                          ' · ${rupiah(service['price'] as num? ?? 0)}'
                          '${service['unit'] == null || '${service['unit']}'.isEmpty ? '' : ' / ${service['unit']}'}'
                          '${service['is_active'] == false ? ' · ${l10n.inactive}' : ''}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') {
                              _editService(service);
                            } else if (value == 'delete') {
                              _deleteService(service);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(l10n.editService),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(l10n.delete),
                            ),
                          ],
                        ),
                        onTap: () => _editService(service),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _ServiceDialog extends StatefulWidget {
  const _ServiceDialog({this.service});

  final Map<String, dynamic>? service;

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  late final TextEditingController _name =
      TextEditingController(text: '${widget.service?['name'] ?? ''}');
  late final TextEditingController _price = TextEditingController(
    text: widget.service == null
        ? ''
        : '${(widget.service?['price'] as num? ?? 0).toStringAsFixed(0)}',
  );
  late final TextEditingController _description = TextEditingController(
    text: '${widget.service?['description'] ?? ''}',
  );
  late final TextEditingController _unit =
      TextEditingController(text: '${widget.service?['unit'] ?? ''}');
  late String _kind = '${widget.service?['kind'] ?? 'service'}';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final price = double.tryParse(_price.text.replaceAll('.', ''));
    if (name.isEmpty) {
      setState(() => _error = AppLocalizations.of(context).serviceName);
      return;
    }
    if (price == null || price < 0) {
      setState(() => _error = AppLocalizations.of(context).servicePrice);
      return;
    }
    Navigator.of(context).pop({
      'name': name,
      'price': price,
      'kind': _kind,
      'description': _description.text.trim(),
      'unit': _unit.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(
        widget.service == null ? l10n.addService : l10n.editService,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.serviceName),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.servicePrice),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: InputDecoration(labelText: l10n.serviceKind),
              items: [
                DropdownMenuItem(
                  value: 'product',
                  child: Text(l10n.serviceProduct),
                ),
                DropdownMenuItem(
                  value: 'service',
                  child: Text(l10n.serviceService),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _kind = value);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _unit,
              decoration: InputDecoration(labelText: l10n.serviceUnit),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.serviceDescription),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}
