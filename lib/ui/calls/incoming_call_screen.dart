import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../widgets/fluent/app_scaffold.dart';

import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../widgets/account_type_avatar.dart';
import '../theme.dart';

/// Incoming call screen for web and desktop clients where CallKit is not
/// available. Shown while the app is open; accepting opens the WebRTC call.
class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key, required this.call});

  final Map<String, dynamic> call;

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  static const Color _surface = Color(0xFF111214);
  Color get _acceptColor => context.sekitar.success;
  Color get _dangerColor => context.sekitar.danger;

  bool _closed = false;

  int? get _callId {
    final raw = widget.call['call_id'];
    return raw is int ? raw : int.tryParse('$raw');
  }

  @override
  void initState() {
    super.initState();
    CallService.instance.addListener(_onChanged);
  }

  @override
  void dispose() {
    CallService.instance.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted || _closed) return;
    final incoming = CallService.instance.incomingCall;
    final current = incoming == null ? null : incoming['call_id'];
    if (incoming == null ||
        (current != null && _callId != null && '$current' != '$_callId')) {
      _close();
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    if (mounted) Navigator.of(context).maybePop();
  }

  void _accept() {
    final id = _callId;
    if (id == null) return;
    _close();
    unawaited(CallService.instance.acceptIncomingCall(id));
  }

  void _decline() {
    final id = _callId;
    _close();
    if (id != null) unawaited(CallService.instance.declineIncomingCall(id));
  }

  @override
  Widget build(BuildContext context) {
    final caller = widget.call['caller'] is Map
        ? Map<String, dynamic>.from(widget.call['caller'] as Map)
        : <String, dynamic>{};
    final name = '${caller['display_name'] ?? UiText.t(context, 'Panggilan')}';
    final handle = '${caller['handle'] ?? ''}'.trim();
    final video = '${widget.call['kind'] ?? 'voice'}' == 'video';
    return PopScope(
      canPop: false,
      child: AppScaffold(
        backgroundColor: _surface,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AccountTypeAvatar(
                      account: caller,
                      radius: 56,
                      token: CallService.instance.accessToken,
                      showStatusDot: false,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (handle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '@$handle',
                        style: const TextStyle(
                          color: Color(0xFFB8C0C8),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      video
                          ? UiText.t(context, 'Panggilan video masuk')
                          : UiText.t(context, 'Panggilan suara masuk'),
                      style: const TextStyle(
                        color: Color(0xFFD5DCE3),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 44),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallAction(
                          color: _dangerColor,
                          icon: FluentIcons.decline_call,
                          label: UiText.t(context, 'Tolak'),
                          onTap: _decline,
                        ),
                        _CallAction(
                          color: _acceptColor,
                          icon: video ? FluentIcons.video : FluentIcons.phone,
                          label: UiText.t(context, 'Terima'),
                          onTap: _accept,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallAction extends StatelessWidget {
  const _CallAction({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Button(
          onPressed: onTap,
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(color),
            shape: const WidgetStatePropertyAll(CircleBorder()),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: SizedBox(
            width: 68,
            height: 68,
            child: Icon(icon, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
      ],
    );
  }
}
