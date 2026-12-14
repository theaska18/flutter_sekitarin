import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

class SessionDevicesScreen extends StatefulWidget {
  const SessionDevicesScreen({super.key});

  @override
  State<SessionDevicesScreen> createState() => _SessionDevicesScreenState();
}

class _SessionDevicesScreenState extends State<SessionDevicesScreen> {
  bool _loading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _devices = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('me/devices');
      if (!mounted) return;
      setState(() {
        _devices = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _revoke(Map<String, dynamic> device) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('me/devices/${device['device_id']}');
      if (!mounted) return;
      setState(() {
        _devices.removeWhere(
          (item) => item['device_id'] == device['device_id'],
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Perangkat dikeluarkan.'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeOthers() async {
    final others = _devices.where((item) => item['current'] != true).toList();
    if (others.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final api = context.read<AuthStore>().api;
      for (final device in others) {
        await api.delete('me/devices/${device['device_id']}');
      }
      if (!mounted) return;
      setState(() {
        _devices = _devices.where((item) => item['current'] == true).toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final others = _devices.where((item) => item['current'] != true).length;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Perangkat & sesi'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
                  children: [
                    if (_devices.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          UiText.t(context, 'Tidak ada perangkat lain'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final device in _devices)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            '${device['platform']}' == 'ios'
                                ? Icons.phone_iphone
                                : Icons.phone_android,
                            color: device['current'] == true
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${device['platform'] ?? ''}'.toUpperCase(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (device['current'] == true) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: scheme.primary
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    UiText.t(context, 'Perangkat ini'),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            [
                              if ('${device['app_version'] ?? ''}'.isNotEmpty)
                                'v${device['app_version']}',
                              if ('${device['last_seen_at'] ?? ''}'.isNotEmpty)
                                timeAgo(device['last_seen_at']),
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: device['current'] == true
                              ? null
                              : TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _revoke(device),
                                  child:
                                      Text(UiText.t(context, 'Keluarkan')),
                                ),
                        ),
                      ),
                    if (others > 0) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _revokeOthers,
                        icon: const Icon(Icons.logout, size: 18),
                        label: Text(
                          UiText.t(
                              context, 'Keluarkan semua perangkat lain'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
