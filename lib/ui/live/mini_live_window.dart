import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import '../../services/call_service.dart';
import '../../services/live_host_service.dart';
import 'live_host_preview.dart';
import 'live_host_screen.dart';
import 'live_widgets.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

/// Draggable floating mini live window shown after leaving the host screen
/// with the back button. Streaming keeps running in [LiveHostService].
class MiniLiveWindow extends StatefulWidget {
  const MiniLiveWindow({super.key});

  @override
  State<MiniLiveWindow> createState() => _MiniLiveWindowState();
}

class _MiniLiveWindowState extends State<MiniLiveWindow> {
  Offset? _offset;
  bool _busyEnding = false;

  Future<void> _openFull() async {
    final service = LiveHostService.instance;
    if (!service.isActive || service.account == null) return;
    final nav = CallService.navigatorKey.currentState;
    if (nav == null) return;
    await nav.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
        builder: (_) => LiveHostScreen(
          account: service.account!,
          resumeSession: true,
        ),
      ),
    );
  }

  Future<void> _endFromMini() async {
    if (_busyEnding) return;
    final navContext = CallService.navigatorKey.currentContext ?? context;
    final confirmed = await showDialog<bool>(
      context: navContext,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Akhiri live?')),
        content: Text(
          UiText.t(dialogContext, 'Siaran akan berhenti untuk semua penonton.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya, akhiri')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyEnding = true);
    try {
      final finalLive = await LiveHostService.instance.endLive();
      if (!mounted) return;
      if (finalLive != null) {
        await showLiveSummaryDialog(navContext, finalLive);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(navContext).showSnackBar(
          SnackBar(content: Text(UiText.t(navContext, 'Permintaan gagal.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyEnding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = LiveHostService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.isActive || service.hostScreenVisible) {
          return const SizedBox.shrink();
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            const width = 142.0;
            const height = 198.0;
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final defaultPos = Offset(
              (size.width - width - 12).clamp(8.0, size.width - width - 8),
              (size.height * 0.16).clamp(8.0, size.height - height - 8),
            );
            final pos = _offset ?? defaultPos;
            final left = pos.dx.clamp(8.0, size.width - width - 8);
            final top = pos.dy.clamp(8.0, size.height - height - 8);
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _openFull,
                    onPanUpdate: (drag) {
                      setState(() {
                        _offset = Offset(
                          (left + drag.delta.dx)
                              .clamp(8.0, size.width - width - 8),
                          (top + drag.delta.dy)
                              .clamp(8.0, size.height - height - 8),
                        );
                      });
                    },
                    child: Material(
                      color: Colors.black,
                      elevation: 10,
                      shadowColor: Colors.black54,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (service.cameraReady)
                              HostLivePreview(
                                room: service.room,
                                fit: BoxFit.cover,
                              )
                            else
                              const ColoredBox(
                                color: Colors.black,
                                child: Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0, 0.55, 1],
                                    colors: [
                                      Colors.black.withValues(alpha: 0.4),
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.8),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 7,
                              top: 7,
                              child: Row(
                                children: [
                                  const LiveBadge(compact: true),
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                    child: LiveDurationText(
                                      startedAt: _startedAt(service),
                                      alwaysHours: false,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              right: 4,
                              top: 4,
                              child: GestureDetector(
                                onTap: _busyEnding ? null : _endFromMini,
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: context.sekitar.dangerOverlay
                                        .withValues(alpha: 0.9),
                                    shape: BoxShape.circle,
                                  ),
                                  child: _busyEnding
                                      ? const Padding(
                                          padding: EdgeInsets.all(6),
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.stop_rounded,
                                          color: Colors.white,
                                          size: 17,
                                        ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 7,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${service.live?['title'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.remove_red_eye_outlined,
                                        size: 11,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${service.viewerCount}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const Spacer(),
                                      const Icon(
                                        Icons.open_in_full_rounded,
                                        size: 11,
                                        color: Colors.white70,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  DateTime? _startedAt(LiveHostService service) {
    final raw = '${service.live?['started_at'] ?? ''}';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }
}
