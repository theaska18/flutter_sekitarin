import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '../core/api_client.dart';

class LiveGuestVideo {
  const LiveGuestVideo({
    required this.identity,
    required this.name,
    required this.track,
  });

  final String identity;
  final String name;
  final VideoTrack track;
}

/// Small LiveKit wrapper used by live hosts/viewers to watch approved guests
/// and by an approved guest to publish their own camera/microphone.
class LiveGuestRoom extends ChangeNotifier {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  bool _disposed = false;

  int? liveId;
  bool connecting = false;
  bool connected = false;
  bool publishing = false;
  bool _tokenCanPublish = false;
  bool micOn = true;
  bool cameraOn = true;
  String? error;
  List<LiveGuestVideo> videos = [];
  VideoTrack? localVideo;
  VideoTrack? hostVideo;
  String hostName = '';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> connect({
    required ApiClient api,
    required int liveId,
    bool publish = false,
  }) async {
    if (_disposed) return;
    if (_room != null && this.liveId == liveId) {
      if (!publish || publishing) return;
      if (_tokenCanPublish) {
        await _startPublishing();
        return;
      }
      // The room was joined with a viewer (subscribe-only) token. Reconnect
      // with the approved guest token so publishing is permitted.
      await leaveRoom(notify: false);
    }
    await leaveRoom(notify: false);
    if (_disposed) return;
    this.liveId = liveId;
    connecting = true;
    error = null;
    _notify();
    try {
      final data = await api.post('live/$liveId/livekit-token', const {});
      final url = '${data['url'] ?? ''}'.trim();
      final token = '${data['token'] ?? ''}'.trim();
      if (url.isEmpty || token.isEmpty) {
        throw Exception('Token LiveKit tidak tersedia.');
      }
      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            maxFrameRate: 24,
            params: VideoParametersPresets.h360_169,
          ),
        ),
      );
      final listener = room.createListener();
      listener
        ..on<TrackSubscribedEvent>((_) => _sync())
        ..on<TrackUnsubscribedEvent>((_) => _sync())
        ..on<ParticipantConnectedEvent>((_) => _sync())
        ..on<ParticipantDisconnectedEvent>((_) => _sync())
        ..on<LocalTrackPublishedEvent>((_) => _sync())
        ..on<LocalTrackUnpublishedEvent>((_) => _sync())
        ..on<TrackMutedEvent>((_) => _sync())
        ..on<TrackUnmutedEvent>((_) => _sync())
        ..on<RoomDisconnectedEvent>((_) {
          if (identical(_room, room)) {
            _clearState();
            _notify();
          }
        });
      _room = room;
      _listener = listener;
      await room.connect(
        url,
        token,
        connectOptions: const ConnectOptions(autoSubscribe: true),
      );
      if (!identical(_room, room) || _disposed) return;
      connected = true;
      connecting = false;
      _tokenCanPublish = data['can_publish'] == true;
      if (publish) {
        await _startPublishing();
      } else {
        _sync();
      }
      _notify();
    } catch (e) {
      error = '$e';
      connecting = false;
      connected = false;
      await _disposeRoom();
      _notify();
    }
  }

  Future<void> _startPublishing() async {
    final room = _room;
    if (room == null || _disposed) return;
    try {
      await room.localParticipant?.setCameraEnabled(true);
      await room.localParticipant?.setMicrophoneEnabled(true);
      publishing = true;
      micOn = true;
      cameraOn = true;
      _sync();
      _notify();
    } catch (e) {
      error = '$e';
      _notify();
    }
  }

  void _sync() {
    if (_disposed) return;
    final room = _room;
    if (room == null) return;
    final out = <LiveGuestVideo>[];
    VideoTrack? remoteHost;
    var remoteHostName = '';
    for (final participant in room.remoteParticipants.values) {
      final isHost = participant.identity.startsWith('host_');
      final isGuest = participant.identity.startsWith('guest_');
      if (!isHost && !isGuest) continue;
      VideoTrack? track;
      for (final publication in participant.videoTrackPublications) {
        final candidate = publication.track;
        if (candidate is VideoTrack) {
          track = candidate;
          break;
        }
      }
      if (track == null) continue;
      if (isHost) {
        remoteHost = track;
        remoteHostName = participant.name.trim();
        continue;
      }
      out.add(LiveGuestVideo(
        identity: participant.identity,
        name: participant.name.trim().isEmpty
            ? 'Peserta'
            : participant.name.trim(),
        track: track,
      ));
    }
    out.sort((a, b) => a.identity.compareTo(b.identity));
    final videosChanged =
        videos.length != out.length || !_sameVideoList(videos, out);
    videos = out;
    final hostChanged = !identical(hostVideo, remoteHost) ||
        hostName != remoteHostName;
    hostVideo = remoteHost;
    hostName = remoteHostName;
    VideoTrack? local;
    final localParticipant = room.localParticipant;
    if (localParticipant != null) {
      for (final publication in localParticipant.videoTrackPublications) {
        final candidate = publication.track;
        if (candidate is VideoTrack) {
          local = candidate;
          break;
        }
      }
    }
    final localChanged = !identical(localVideo, local);
    localVideo = local;
    if (videosChanged || localChanged || hostChanged) _notify();
  }

  bool _sameVideoList(List<LiveGuestVideo> a, List<LiveGuestVideo> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].identity != b[i].identity ||
          !identical(a[i].track, b[i].track)) {
        return false;
      }
    }
    return true;
  }

  Future<void> toggleMic() async {
    final participant = _room?.localParticipant;
    if (participant == null) return;
    final next = !micOn;
    try {
      await participant.setMicrophoneEnabled(next);
      micOn = next;
      _notify();
    } catch (e) {
      error = '$e';
      _notify();
    }
  }

  Future<void> toggleCamera() async {
    final participant = _room?.localParticipant;
    if (participant == null) return;
    final next = !cameraOn;
    try {
      await participant.setCameraEnabled(next);
      cameraOn = next;
      _sync();
      _notify();
    } catch (e) {
      error = '$e';
      _notify();
    }
  }

  Future<void> switchCamera() async {
    final room = _room;
    if (room == null) return;
    try {
      final devices = await Hardware.instance.videoInputs();
      if (devices.length < 2) return;
      final current = Hardware.instance.selectedVideoInput?.deviceId ??
          room.roomOptions.defaultCameraCaptureOptions.deviceId;
      final next = devices.firstWhere(
        (device) => device.deviceId != current,
        orElse: () => devices.last,
      );
      await room.setVideoInputDevice(next);
    } catch (e) {
      error = '$e';
      _notify();
    }
  }

  void _clearState() {
    _room = null;
    _listener = null;
    connected = false;
    connecting = false;
    publishing = false;
    _tokenCanPublish = false;
    videos = [];
    localVideo = null;
    hostVideo = null;
    hostName = '';
    liveId = null;
  }

  Future<void> _disposeRoom() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await listener?.dispose();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    } else if (listener != null) {
      try {
        await listener.dispose();
      } catch (_) {}
    }
    connected = false;
    connecting = false;
    publishing = false;
    _tokenCanPublish = false;
    videos = [];
    localVideo = null;
    hostVideo = null;
    hostName = '';
    liveId = null;
  }

  Future<void> leaveRoom({bool notify = true}) async {
    await _disposeRoom();
    if (notify) _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_disposeRoom());
    super.dispose();
  }
}
