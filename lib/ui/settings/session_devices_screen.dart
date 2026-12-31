import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/inline_message.dart';

class SessionDevicesScreen extends StatefulWidget {
  const SessionDevicesScreen({super.key});

  @override
  State<SessionDevicesScreen> createState() => _SessionDevicesScreenState();
}

class _SessionDevicesScreenState extends State<SessionDevicesScreen> {
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _devices = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final manual = !_loading;
    if (manual) setState(() => _refreshing = true);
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
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(context, error);
      });
    } finally {
      if (mounted && manual) setState(() => _refreshing = false);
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
      showAppToast(context, UiText.t(context, 'Perangkat dikeluarkan.'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _platformLabel(String raw) {
    switch (raw.toLowerCase()) {
      case 'ios':
        return 'iOS';
      case 'android':
        return 'Android';
      case 'web':
        return 'Web';
      case 'macos':
        return 'macOS';
      case 'windows':
        return 'Windows';
      case 'linux':
        return 'Linux';
      default:
        return raw.isEmpty ? '—' : raw.toUpperCase();
    }
  }

  IconData _platformIcon(String raw) {
    switch (raw.toLowerCase()) {
      case 'ios':
      case 'android':
        return FluentIcons.cell_phone;
      case 'web':
        return FluentIcons.globe;
      default:
        return FluentIcons.devices2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final danger = context.sekitar.danger;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final others = _devices.where((item) => item['current'] != true).length;
    final bottomPad = 18 + MediaQuery.viewPaddingOf(context).bottom;

    Widget deviceCard(Map<String, dynamic> device) {
      final current = device['current'] == true;
      final platform = '${device['platform'] ?? ''}';
      final meta = [
        if ('${device['app_version'] ?? ''}'.isNotEmpty)
          'v${device['app_version']}',
        if ('${device['last_seen_at'] ?? ''}'.isNotEmpty)
          timeAgo(device['last_seen_at']),
      ].join(' · ');

      return Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: current ? accent.withValues(alpha: 0.4) : borderColor,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: (current ? accent : muted).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _platformIcon(platform),
                size: 18,
                color: current ? accent : muted,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _platformLabel(platform),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (current) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            UiText.t(context, 'Perangkat ini'),
                            maxLines: 1,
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
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ],
              ),
            ),
            if (!current) ...[
              const SizedBox(width: 6),
              SizedBox(
                height: 34,
                child: Button(
                  onPressed: _busy ? null : () => _revoke(device),
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                    foregroundColor: WidgetStatePropertyAll(danger),
                    backgroundColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(color: danger.withValues(alpha: 0.35)),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.sign_out, size: 13),
                      const SizedBox(width: 4),
                      Text(
                        UiText.t(context, 'Keluarkan'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget content() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null && _devices.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InlineMessage(_error!, isError: true),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: OutlinedButton(
                      onPressed: _refreshing ? null : _load,
                      child: Text(UiText.t(context, 'Coba lagi')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return ListView(
        padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 640 ? 2 : 1;
                  final itemWidth = columns == 2
                      ? (constraints.maxWidth - 10) / 2
                      : constraints.maxWidth;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        InlineMessage(_error!, isError: true),
                        const SizedBox(height: 10),
                      ],
                      if (_devices.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 28,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                FluentIcons.devices2,
                                size: 30,
                                color: muted,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                UiText.t(context, 'Tidak ada perangkat lain'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (columns == 2 && _devices.length == 1)
                        Center(
                          child: SizedBox(
                            width: constraints.maxWidth > 460
                                ? 460
                                : constraints.maxWidth,
                            child: deviceCard(_devices.first),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final device in _devices)
                              SizedBox(
                                width: itemWidth,
                                child: deviceCard(device),
                              ),
                          ],
                        ),
                      if (others > 0) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: SizedBox(
                              height: 38,
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: _busy ? null : _revokeOthers,
                                style: ButtonStyle(
                                  foregroundColor:
                                      WidgetStatePropertyAll(danger),
                                  shape: WidgetStatePropertyAll(
                                    RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      side: BorderSide(
                                        color: danger.withValues(alpha: 0.4),
                                      ),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_busy)
                                      const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: ProgressRing(strokeWidth: 2),
                                      )
                                    else
                                      const Icon(
                                        FluentIcons.sign_out,
                                        size: 16,
                                      ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        UiText.t(
                                          context,
                                          'Keluarkan semua perangkat lain',
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      );
    }

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Perangkat & sesi'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Tooltip(
              message: UiText.t(context, 'Muat ulang'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: (_loading || _refreshing) ? null : _load,
                icon: _refreshing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    : const Icon(FluentIcons.refresh, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(top: false, child: content()),
    );
  }
}
