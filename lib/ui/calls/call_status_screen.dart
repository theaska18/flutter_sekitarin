import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../widgets/fluent/app_scaffold.dart';

import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../widgets/account_type_avatar.dart';
import '../theme.dart';

/// Outgoing direct call screen. Once the callee answers it opens the WebRTC
/// call UI and closes when the call ends.
///
/// The layout mirrors the InfinityOne/WhatsApp style ringing screen: full dark
/// background, centred avatar and name, the call state below and a single red
/// hang-up button at the bottom.
class CallStatusScreen extends StatefulWidget {
  const CallStatusScreen({
    super.key,
    required this.call,
    required this.jitsi,
  });

  final Map<String, dynamic> call;
  final Map<String, dynamic> jitsi;

  @override
  State<CallStatusScreen> createState() => _CallStatusScreenState();
}

class _CallStatusScreenState extends State<CallStatusScreen> {
  static const Color _surface = Color(0xFF111214);
  Color get _danger => context.sekitar.danger;

  bool _joined = false;
  bool _closing = false;
  Timer? _poll;

  int? get _callId => widget.call['call_id'] as int?;

  @override
  void initState() {
    super.initState();
    CallService.instance.addListener(_onCallChanged);
    final callId = _callId;
    if (callId != null) {
      _poll = Timer.periodic(
        const Duration(seconds: 3),
        (_) => CallService.instance.refreshCall(callId),
      );
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    CallService.instance.removeListener(_onCallChanged);
    super.dispose();
  }

  Future<void> _onCallChanged() async {
    if (!mounted) return;
    setState(() {});
    if (_joined || _closing) return;
    final active = CallService.instance.activeCall;
    if (active != null && active['call_id'] == _callId) {
      _joined = true;
      _poll?.cancel();
      await CallService.instance.joinJitsi(
        widget.jitsi,
        kind: '${widget.call['kind'] ?? 'voice'}',
        callId: _callId,
      );
      if (mounted && !_closing) {
        _closing = true;
        Navigator.of(context).maybePop();
      }
      return;
    }
    if (CallService.instance.outgoingCall == null) {
      // The callee declined or the call expired before it was answered.
      _closing = true;
      _poll?.cancel();
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  Future<void> _hangUp() async {
    if (_closing) return;
    _closing = true;
    final callId = _callId;
    if (callId != null) await CallService.instance.cancelOutgoing(callId);
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.call['peer'] is Map
        ? Map<String, dynamic>.from(widget.call['peer'] as Map)
        : <String, dynamic>{};
    final kind = '${widget.call['kind'] ?? 'voice'}';
    final name = '${peer['display_name'] ?? UiText.t(context, 'Panggilan')}';
    return AppScaffold(
      backgroundColor: _surface,
      body: Stack(
        children: [
          PositionedDirectional(
            start: 8,
            top: 8,
            child: SafeArea(
              bottom: false,
              child: Tooltip(
                message: UiText.t(context, 'Batalkan panggilan'),
                child: IconButton(
                  icon: const Icon(FluentIcons.cancel, color: Colors.white),
                  onPressed: _closing ? null : _hangUp,
                ),
              ),
            ),
          ),
          SizedBox.expand(
            child: SafeArea(
              child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Spacer(),
                AccountTypeAvatar(
                  account: peer,
                  radius: 52,
                  token: CallService.instance.accessToken,
                  showStatusDot: false,
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: Text(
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
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(
                        strokeWidth: 1.8,
                        activeColor: Color(0x8AFFFFFF),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CallService.instance.outgoingRinging
                          ? UiText.t(context, 'Berdering…')
                          : (kind == 'video'
                              ? UiText.t(context, 'Panggilan video…')
                              : UiText.t(context, 'Memanggil…')),
                      style: TextStyle(
                        color: CallService.instance.outgoingRinging
                            ? context.sekitar.success
                            : Color(0x99FFFFFF),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Semantics(
                  button: true,
                  label: UiText.t(context, 'Akhiri panggilan'),
                  child: Button(
                    onPressed: _hangUp,
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll(_danger),
                      shape: const WidgetStatePropertyAll(CircleBorder()),
                      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                    ),
                    child: const SizedBox(
                      width: 68,
                      height: 68,
                      child: Icon(FluentIcons.decline_call,
                          color: Colors.white, size: 30),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  UiText.t(context, 'Ketuk untuk mengakhiri'),
                  style: const TextStyle(color: Color(0x61FFFFFF), fontSize: 11),
                ),
                const SizedBox(height: 36),
              ],
            ),
              ),
            ),
          ),
            ),
          ),
        ],
      ),
    );
  }
}
