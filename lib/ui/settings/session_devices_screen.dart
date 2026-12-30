import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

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
      showAppToast(context, UiText.t(context, 'Perangkat dikeluarkan.'));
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
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final others = _devices.where((item) => item['current'] != true).length;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Perangkat & sesi'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: ProgressRing())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding:
                      const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 28),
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
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: Icon(
                            '${device['platform']}' == 'ios'
                                ? FluentIcons.cell_phone
                                : FluentIcons.devices2,
                            color: device['current'] == true
                                ? accent
                                : muted,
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
                                    color: accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    UiText.t(context, 'Perangkat ini'),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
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
                              if ('${device['last_seen_at'] ?? ''}'
                                  .isNotEmpty)
                                timeAgo(device['last_seen_at']),
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: device['current'] == true
                              ? null
                              : Button(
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
                      OutlinedButton(onPressed: _busy ? null : _revokeOthers, child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(FluentIcons.sign_out, size: 18), const SizedBox(width: 6), Flexible(child: Text(UiText.t(
                            context, 'Keluarkan semua perangkat lain'), overflow: TextOverflow.ellipsis))])),
                    ],
                  ],
                ),
              ),
            ),
      ),
    );
  }
}
