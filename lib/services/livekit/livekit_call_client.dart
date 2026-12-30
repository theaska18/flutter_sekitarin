import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../l10n/ui_text.dart';
import 'livekit_participant.dart';

/// LiveKit-backed call client with the same surface the existing call screen
/// uses from the old Jitsi client (renderers, participant names, mute/camera,
/// speaker routing, reactions and duration).
class LiveKitCallClient {
  LiveKitCallClient({
    required this.serverUrl,
    required this.host,
    required this.xmppDomain,
    required this.room,
    required this.token,
    required this.displayName,
    this.avatarUrl = '',
    this.startWithVideo = false,
    this.onUpdate,
    this.onConnected,
    this.onEnded,
    this.onFailed,
    this.onDebug,
    this.onReaction,
  });

  final String serverUrl;
  final String host;
  final String xmppDomain;
  final String room;
  final String token;
  final String displayName;
  final String avatarUrl;
  final bool startWithVideo;
  final VoidCallback? onUpdate;
  final VoidCallback? onConnected;
  final VoidCallback? onEnded;
  final void Function(String message)? onFailed;
  void Function(String stage, String payload)? onDebug;
  void Function(String owner, List<String> keys)? onReaction;

  final List<LiveKitParticipant> participants = [];
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final Map<String, RTCVideoRenderer> remoteRenderers = {};

  bool audioMuted = false;
  bool videoMuted = true;
  bool speakerOn = true;
  bool screenSharing = false;

  /// Whether the active local camera is front-facing (mirror the preview)
  /// or rear-facing (do not mirror). Derived from the actual camera track
  /// settings so it can never drift from the real lens.
  bool frontCamera = true;
  bool connected = false;
  bool closed = false;
  String stage = '';
  String? error;
  String callDuration = '';
  String dominantSpeakerOwner = '';
  String nick = '';

  final Map<String, VideoTrack> _remoteTracks = {};
  final Map<String, EventsListener<TrackEvent>> _remoteTrackListeners = {};
  EventsListener<TrackEvent>? _localTrackListener;
  final Set<String> _initializingRemote = {};
  final Map<String, bool> _peerAudioMuted = {};
  final Map<String, bool> _peerVideoMuted = {};
  final Map<String, String> _peerDisplayNames = {};
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  VideoTrack? _localTrack;
  DateTime? _connectedAt;
  Timer? _durationTimer;
  Timer? _syncTimer;
  bool _ended = false;

  Map<String, String> get rendererOwners {
    final out = <String, String>{};
    for (final entry in remoteRenderers.entries) {
      final id = entry.value.srcObject?.id;
      if (id != null && id.isNotEmpty) out[id] = entry.key;
    }
    return out;
  }

  bool audioMutedFor(String owner) => _peerAudioMuted[owner] ?? false;

  bool videoMutedFor(String owner) => _peerVideoMuted[owner] ?? false;

  String nameForOwner(String owner) {
    if (owner.isEmpty) return '';
    final mapped = _peerDisplayNames[owner];
    if (mapped != null && mapped.trim().isNotEmpty) return mapped.trim();
    final local = _room?.localParticipant;
    if (local != null && local.identity == owner) return displayName;
    return '';
  }

  List<RTCVideoRenderer> get activeVideoRenderers => remoteRenderers.values
      .where((renderer) => renderer.srcObject != null)
      .toList(growable: false);

  RTCVideoRenderer? get remoteRenderer {
    final active = activeVideoRenderers;
    return active.isEmpty ? null : active.first;
  }

  bool get remoteVideoActive {
    final owners = rendererOwners;
    for (final renderer in activeVideoRenderers) {
      final id = renderer.srcObject?.id ?? '';
      final owner = owners[id] ?? '';
      if (owner.isNotEmpty && !videoMutedFor(owner)) return true;
    }
    return false;
  }

  Future<void> connect() async {
    if (closed) return;
    try {
      await localRenderer.initialize();
      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            maxFrameRate: 24,
            params: VideoParametersPresets.h540_169,
          ),
        ),
      );
      _room = room;
      final listener = room.createListener();
      _listener = listener;
      listener
        ..on<ParticipantConnectedEvent>((_) => _syncAll())
        ..on<ParticipantDisconnectedEvent>((_) => _syncAll())
        ..on<TrackSubscribedEvent>((_) => _syncAll())
        ..on<TrackUnsubscribedEvent>((_) => _syncAll())
        ..on<TrackMutedEvent>((_) => _syncAll())
        ..on<TrackUnmutedEvent>((_) => _syncAll())
        ..on<LocalTrackPublishedEvent>((_) => _syncAll())
        ..on<LocalTrackUnpublishedEvent>((_) => _syncAll())
        ..on<ActiveSpeakersChangedEvent>(_onActiveSpeakers)
        ..on<DataReceivedEvent>(_onDataReceived)
        ..on<RoomDisconnectedEvent>((_) {
          if (closed || _ended) return;
          _fail(UiText.global('Tidak dapat terhubung ke server'));
        });
      await room.connect(
        serverUrl,
        token,
        connectOptions: const ConnectOptions(autoSubscribe: true),
      );
      if (closed) return;
      final local = room.localParticipant;
      if (local != null) {
        nick = local.identity;
        _peerDisplayNames[nick] = displayName;
        await local.setMicrophoneEnabled(true);
        audioMuted = false;
        if (startWithVideo) {
          await local.setCameraEnabled(true);
          videoMuted = false;
        } else {
          videoMuted = true;
        }
      }
      if (closed) return;
      connected = true;
      error = null;
      stage = '';
      _connectedAt = DateTime.now();
      speakerOn = startWithVideo;
      _applySpeakerRoute();
      _durationTimer?.cancel();
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _tickDuration();
      });
      _syncTimer?.cancel();
      _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        _syncAll();
      });
      await _syncAll();
      _notify();
      onConnected?.call();
    } catch (e) {
      debugPrint('LiveKit call connect failed: $e');
      _fail(UiText.global('Tidak dapat terhubung ke server'));
    }
  }

  void _tickDuration() {
    final started = _connectedAt;
    if (started == null) return;
    final seconds = DateTime.now().difference(started).inSeconds;
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    callDuration = '$m:$s';
    _notify();
  }

  void _onActiveSpeakers(ActiveSpeakersChangedEvent event) {
    final localId = _room?.localParticipant?.identity ?? '';
    String next = '';
    for (final speaker in event.speakers) {
      if (speaker.identity == localId) continue;
      next = speaker.identity;
      break;
    }
    if (next != dominantSpeakerOwner) {
      dominantSpeakerOwner = next;
      _notify();
    }
  }

  void _onDataReceived(DataReceivedEvent event) {
    try {
      final text = utf8.decode(event.data);
      final decoded = jsonDecode(text);
      if (decoded is! Map) return;
      if ('${decoded['type']}' != 'reaction') return;
      final key = '${decoded['key'] ?? ''}';
      if (key.isEmpty) return;
      final owner = event.participant?.identity.isNotEmpty == true
          ? event.participant!.identity
          : event.participantIdentity;
      onReaction?.call(owner, [key]);
    } catch (_) {}
  }

  Future<void> _syncAll() async {
    if (closed || _room == null) return;
    await _syncLocal();
    _syncParticipants();
  }

  Future<void> _syncLocal() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    VideoTrack? found;
    var muted = true;
    for (final publication in local.videoTrackPublications) {
      if (publication.source == TrackSource.screenShareVideo) continue;
      final track = publication.track;
      if (track is VideoTrack) {
        found = track;
        muted = publication.muted;
        break;
      }
    }
    if (found == null) {
      _localTrack = null;
      await _localTrackListener?.dispose();
      _localTrackListener = null;
      if (localRenderer.srcObject != null) {
        try {
          localRenderer.srcObject = null;
        } catch (_) {}
      }
      videoMuted = true;
      return;
    }
    if (!identical(_localTrack, found)) {
      _localTrack = found;
      await _localTrackListener?.dispose();
      final listener = found.createListener();
      _localTrackListener = listener;
      listener.listen((event) {
        if (event.runtimeType.toString() != 'TrackStreamUpdatedEvent') return;
        final stream = (event as dynamic).stream;
        if (closed || !identical(_localTrack, found)) return;
        try {
          localRenderer.srcObject = stream;
        } catch (_) {}
      });
    }
    try {
      if (!identical(localRenderer.srcObject, found.mediaStream)) {
        localRenderer.srcObject = found.mediaStream;
      }
    } catch (_) {}
    videoMuted = muted;
    frontCamera = _detectFrontCamera(found);
  }

  /// Reads the live camera facing from the track settings; falls back to the
  /// selected device label/name when the platform does not report facingMode.
  bool _detectFrontCamera(VideoTrack track) {
    try {
      final settings = track.mediaStreamTrack.getSettings();
      final facing = '${settings['facingMode'] ?? ''}'.toLowerCase();
      if (facing == 'user') return true;
      if (facing == 'environment') return false;
    } catch (_) {}
    try {
      final selected = Hardware.instance.selectedVideoInput;
      final label = '${selected?.label ?? ''}'.toLowerCase();
      if (label.contains('front') || label.contains('depan')) return true;
      if (label.contains('back') ||
          label.contains('rear') ||
          label.contains('belakang')) {
        return false;
      }
      final name = '${selected?.deviceId ?? ''}'.toLowerCase();
      if (name.contains('front')) return true;
      if (name.contains('back') || name.contains('rear')) return false;
    } catch (_) {}
    return frontCamera;
  }

  void _syncParticipants() {
    final room = _room;
    if (room == null) return;
    final list = <LiveKitParticipant>[];
    final activeOwners = <String>{};
    for (final participant in room.remoteParticipants.values) {
      final identity = participant.identity;
      final name = participant.name.trim();
      _peerDisplayNames[identity] = name;
      var audioMuted = true;
      for (final publication in participant.audioTrackPublications) {
        if (publication.track != null && !publication.muted) {
          audioMuted = false;
          break;
        }
      }
      _peerAudioMuted[identity] = audioMuted;
      var videoMuted = true;
      VideoTrack? videoTrack;
      for (final pass in [false, true]) {
        for (final publication in participant.videoTrackPublications) {
          final isScreen =
              publication.source == TrackSource.screenShareVideo;
          if ((!isScreen) != (!pass)) continue;
          final track = publication.track;
          if (track is VideoTrack) {
            videoTrack = track;
            if (!publication.muted) videoMuted = false;
            break;
          }
        }
        if (videoTrack != null) break;
      }
      _peerVideoMuted[identity] = videoMuted;
      list.add(LiveKitParticipant(
        jid: identity,
        nickName: name,
        audioMute: audioMuted,
        videoMute: videoMuted,
      ));
      if (videoTrack != null) {
        activeOwners.add(identity);
        _attachRemoteVideo(identity, videoTrack);
      } else if (remoteRenderers.containsKey(identity)) {
        _removeRemoteVideo(identity);
      }
    }
    for (final owner in remoteRenderers.keys.toList()) {
      if (!activeOwners.contains(owner)) _removeRemoteVideo(owner);
    }
    participants
      ..clear()
      ..addAll(list);
    _notify();
  }

  Future<void> _bindRemoteTrack(String owner, VideoTrack track) async {
    final oldListener = _remoteTrackListeners.remove(owner);
    await oldListener?.dispose();
    if (closed) return;
    final listener = track.createListener();
    _remoteTrackListeners[owner] = listener;
    listener.listen((event) {
      if (event.runtimeType.toString() != 'TrackStreamUpdatedEvent') return;
      final renderer = remoteRenderers[owner];
      if (renderer == null || closed) return;
      final stream = (event as dynamic).stream;
      try {
        renderer.srcObject = stream;
      } catch (_) {}
    });
  }

  void _attachRemoteVideo(String owner, VideoTrack track) {
    final existing = remoteRenderers[owner];
    if (existing != null) {
      final trackChanged = !identical(_remoteTracks[owner], track);
      if (trackChanged) {
        _remoteTracks[owner] = track;
        unawaited(_bindRemoteTrack(owner, track));
      }
      try {
        if (!identical(existing.srcObject, track.mediaStream)) {
          existing.srcObject = track.mediaStream;
        }
      } catch (_) {}
      return;
    }
    _remoteTracks[owner] = track;
    if (_initializingRemote.contains(owner)) return;
    _initializingRemote.add(owner);
    unawaited(() async {
      final renderer = RTCVideoRenderer();
      try {
        await renderer.initialize();
        if (closed ||
            _room == null ||
            !identical(_remoteTracks[owner], track)) {
          await renderer.dispose();
          return;
        }
        renderer.srcObject = track.mediaStream;
        remoteRenderers[owner] = renderer;
        await _bindRemoteTrack(owner, track);
        _notify();
      } catch (_) {
        try {
          await renderer.dispose();
        } catch (_) {}
      } finally {
        _initializingRemote.remove(owner);
      }
    }());
  }

  void _removeRemoteVideo(String owner) {
    _remoteTracks.remove(owner);
    final listener = _remoteTrackListeners.remove(owner);
    if (listener != null) unawaited(listener.dispose());
    final renderer = remoteRenderers.remove(owner);
    if (renderer != null) {
      try {
        renderer.srcObject = null;
      } catch (_) {}
      unawaited(renderer.dispose());
      _notify();
    }
  }

  Future<void> toggleAudio() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final next = !audioMuted;
    try {
      await local.setMicrophoneEnabled(next);
      audioMuted = !next;
    } catch (_) {}
    _notify();
  }

  Future<void> toggleVideo() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final next = !videoMuted;
    try {
      await local.setCameraEnabled(next);
      videoMuted = !next;
      await _syncLocal();
      _syncParticipants();
    } catch (_) {}
    _notify();
  }

  Future<void> switchCamera() async {
    final room = _room;
    if (room == null) return;
    try {
      final devices = await Hardware.instance.videoInputs();
      if (devices.length < 2) return;
      // Prefer the deviceId of the track that is actually capturing right
      // now; selectedVideoInput can still point at the initial enumeration
      // order and make the next pick target the same lens again.
      String? current;
      final track = _localTrack;
      if (track != null) {
        try {
          final id = track.mediaStreamTrack.getSettings()['deviceId'];
          if (id is String && id.isNotEmpty) current = id;
        } catch (_) {}
      }
      current ??= Hardware.instance.selectedVideoInput?.deviceId ??
          room.roomOptions.defaultCameraCaptureOptions.deviceId;
      MediaDevice? next;
      for (final device in devices) {
        if (device.deviceId != current) {
          next = device;
          break;
        }
      }
      next ??= devices.last;
      await room.setVideoInputDevice(next);
      var detected = false;
      final active = _localTrack;
      if (active != null) {
        try {
          final facing =
              '${active.mediaStreamTrack.getSettings()['facingMode'] ?? ''}'
                  .toLowerCase();
          if (facing == 'user') {
            frontCamera = true;
            detected = true;
          } else if (facing == 'environment') {
            frontCamera = false;
            detected = true;
          }
        } catch (_) {}
      }
      if (!detected) {
        final label = '${next.label}'.toLowerCase();
        if (label.contains('front') || label.contains('depan')) {
          frontCamera = true;
        } else if (label.contains('back') ||
            label.contains('rear') ||
            label.contains('belakang')) {
          frontCamera = false;
        } else {
          frontCamera = !frontCamera;
        }
      }
      _notify();
    } catch (_) {}
  }

  Future<void> toggleScreenShare() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final next = !screenSharing;
    try {
      await local.setScreenShareEnabled(next);
      screenSharing = next;
      _syncParticipants();
    } catch (error) {
      screenSharing = false;
      onFailed?.call(UiText.global('Gagal membagikan layar.'));
    }
    _notify();
  }

  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    await _applySpeakerRoute();
    _notify();
  }

  Future<void> _applySpeakerRoute([int attempt = 0]) async {
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(speakerOn);
    } catch (_) {}
    if (attempt >= 3 || closed) return;
    Future.delayed(Duration(milliseconds: 400 + attempt * 600), () {
      if (!closed) unawaited(_applySpeakerRoute(attempt + 1));
    });
  }

  void sendReaction(String key) {
    final room = _room;
    final local = room?.localParticipant;
    if (room == null || local == null) return;
    final payload = utf8.encode(jsonEncode({'type': 'reaction', 'key': key}));
    unawaited(local.publishData(
      payload,
      reliable: true,
      topic: 'call.reaction',
    ));
    onReaction?.call(local.identity, [key]);
  }

  void _fail(String message) {
    if (closed) return;
    error = message;
    onDebug?.call('livekit-error', message);
    _notify();
    onFailed?.call(message);
  }

  void _notify() {
    if (!closed) onUpdate?.call();
  }

  Future<void> hangUp() async {
    if (closed) return;
    closed = true;
    _durationTimer?.cancel();
    _durationTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    final room = _room;
    _room = null;
    final listener = _listener;
    _listener = null;
    try {
      await listener?.dispose();
    } catch (_) {}
    for (final renderer in remoteRenderers.values) {
      try {
        renderer.srcObject = null;
      } catch (_) {}
      try {
        await renderer.dispose();
      } catch (_) {}
    }
    await _localTrackListener?.dispose();
    _localTrackListener = null;
    for (final listener in _remoteTrackListeners.values) {
      try {
        await listener.dispose();
      } catch (_) {}
    }
    _remoteTrackListeners.clear();
    remoteRenderers.clear();
    _remoteTracks.clear();
    _peerAudioMuted.clear();
    _peerVideoMuted.clear();
    try {
      localRenderer.srcObject = null;
    } catch (_) {}
    try {
      await localRenderer.dispose();
    } catch (_) {}
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }
    if (!_ended) {
      _ended = true;
      onEnded?.call();
    }
  }
}
