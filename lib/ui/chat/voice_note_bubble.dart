import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/e2ee_service.dart';
import '../common.dart';
import 'voice_waveform_bar.dart';

const List<double> _fallbackVoiceBars = [
  0.35, 0.55, 0.42, 0.68, 0.5, 0.3, 0.62, 0.48,
  0.7, 0.38, 0.56, 0.44, 0.64, 0.33, 0.58, 0.46,
  0.72, 0.4, 0.52, 0.36, 0.6, 0.45, 0.66, 0.34,
  0.5, 0.42, 0.58, 0.38,
];

final ValueNotifier<int?> _activeVoiceMediaId = ValueNotifier<int?>(null);

class VoiceNoteBubble extends StatefulWidget {
  const VoiceNoteBubble({
    required this.mediaId,
    required this.token,
    required this.color,
    this.waveform = const [],
    this.e2eeConversationId,
  });

  final int mediaId;
  final String? token;
  final Color color;
  final List<int> waveform;
  final int? e2eeConversationId;

  @override
  State<VoiceNoteBubble> createState() => VoiceNoteBubbleState();
}

class VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  bool _loading = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<Duration>? _posSub;

  @override
  void initState() {
    super.initState();
    _activeVoiceMediaId.addListener(_onActiveChanged);
  }

  void _onActiveChanged() {
    if (!mounted) return;
    if (_activeVoiceMediaId.value != widget.mediaId && _playing) {
      _player.pause();
      setState(() => _playing = false);
    }
  }

  @override
  void dispose() {
    _activeVoiceMediaId.removeListener(_onActiveChanged);
    if (_activeVoiceMediaId.value == widget.mediaId) {
      _activeVoiceMediaId.value = null;
    }
    _stateSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
    try {
      if (_playing) {
        await _player.pause();
        if (_activeVoiceMediaId.value == widget.mediaId) {
          _activeVoiceMediaId.value = null;
        }
        if (mounted) setState(() => _playing = false);
        return;
      }
      if (_activeVoiceMediaId.value != widget.mediaId) {
        _activeVoiceMediaId.value = widget.mediaId;
      }
      if (_duration <= Duration.zero) {
        setState(() => _loading = true);
        final token = widget.token;
        if (widget.e2eeConversationId != null) {
          final request = http.Request(
            'GET',
            Uri.parse(AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}')),
          );
          if (token != null && token.isNotEmpty) {
            request.headers['Authorization'] = 'Bearer $token';
          }
          final response = await request.send();
          if (response.statusCode != 200) {
            throw Exception('Media tidak dapat diputar.');
          }
          final encrypted = await response.stream.toBytes();
          final decrypted = E2eeService.decryptBytes(
              widget.e2eeConversationId!, encrypted);
          if (decrypted == null) {
            throw Exception('Kunci rahasia diperlukan untuk membuka media ini.');
          }
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/voice_${widget.mediaId}.m4a');
          await file.writeAsBytes(decrypted, flush: true);
          await _player.setFilePath(file.path);
        } else {
          await _player.setUrl(
            AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}'),
            headers: token == null || token.isEmpty
                ? null
                : {'Authorization': 'Bearer $token'},
          );
        }
        _posSub?.cancel();
        _posSub = _player.positionStream.listen((pos) {
          if (mounted) setState(() => _position = pos);
        });
        _stateSub?.cancel();
        _stateSub = _player.playerStateStream.listen((state) {
          if (!mounted) return;
          if (state.processingState == ProcessingState.completed) {
            if (_activeVoiceMediaId.value == widget.mediaId) {
              _activeVoiceMediaId.value = null;
            }
            setState(() {
              _playing = false;
              _position = Duration.zero;
            });
            _player.seek(Duration.zero).then((_) => _player.pause());
          }
        });
        if (mounted) {
          setState(() {
            _loading = false;
            _duration = _player.duration ?? Duration.zero;
          });
        }
      }
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (mounted) setState(() => _playing = true);
      // play() completes only when playback ends; do not block the UI state.
      unawaited(_player.play());
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _playing = false;
        });
        showErrorSnack(
            context, UiText.t(context, 'Media tidak dapat diputar.'));
      }
    }
  }

  void _seekTo(double ratio) {
    final total = _duration.inMilliseconds;
    if (total <= 0) return;
    final clamped = ratio.clamp(0.0, 1.0);
    final target = Duration(milliseconds: (total * clamped).round());
    setState(() => _position = target);
    _player.seek(target);
  }

  String _fmt(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height;
    final waveWidth = wide ? 168.0 : 120.0;
    final total = _duration.inMilliseconds;
    final progress = total > 0
        ? (_position.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    final bars = widget.waveform.isEmpty
        ? _fallbackVoiceBars
        : widget.waveform.map((value) => value / 9.0).toList();
    final timeLabel = () {
      if (total > 0) return '${_fmt(_position)} / ${_fmt(_duration)}';
      if (_duration > Duration.zero) return _fmt(_duration);
      return UiText.t(context, 'Pesan suara');
    }();
    final playTooltip = _playing
        ? UiText.t(context, 'Jeda')
        : UiText.t(context, 'Putar');
    final interactive = color.withValues(alpha: dark ? 0.16 : 0.14);

    Widget playControl = _loading
        ? SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: ProgressRing(strokeWidth: 2, activeColor: color),
            ),
          )
        : Tooltip(
            message: playTooltip,
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _toggle,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.isPressed) {
                    return color.withValues(alpha: dark ? 0.26 : 0.22);
                  }
                  if (states.isHovered || states.isFocused) {
                    return interactive;
                  }
                  return Colors.transparent;
                }),
                foregroundColor: WidgetStatePropertyAll(color),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              icon: Icon(
                _playing ? FluentIcons.pause : FluentIcons.play_solid,
                size: 22,
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 34, height: 34, child: Center(child: playControl)),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeLabel,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 2),
              Semantics(
                slider: true,
                label: UiText.t(context, 'Pesan suara'),
                value: total > 0 ? timeLabel : null,
                child: SizedBox(
                  width: waveWidth,
                  child: VoiceWaveformBar(
                    values: bars,
                    activeColor: color,
                    inactiveColor: color.withValues(
                      alpha: dark ? 0.34 : 0.3,
                    ),
                    progress: progress,
                    height: 26,
                    showPlayhead: _playing || _position > Duration.zero,
                    onSeek: _seekTo,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

