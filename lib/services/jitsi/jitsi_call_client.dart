import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xml/xml.dart';

import 'jitsi_participant.dart';
import 'jitsi_sdp_helper.dart';
import 'xmpp_utils.dart' as xmpp_utils;

/// Minimal Jitsi client: connects to the Jitsi XMPP websocket, joins the MUC,
/// negotiates Jingle with Jicofo and renders media with flutter_webrtc.
///
/// This is a trimmed port of the InfinityOne implementation used on branch
/// ISP-2194; it intentionally supports a single 1:1/group room without the
/// extra Jitsi features (transcription, screen share, E2EE, ...).
class JitsiCallClient implements JitsiSessionView {
  JitsiCallClient({
    required this.serverUrl,
    required this.host,
    required this.xmppDomain,
    required this.room,
    required this.token,
    required this.displayName,
    this.avatarUrl = '',
    this.startWithVideo = false,
    this.warm = false,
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
  final bool warm;
  final VoidCallback? onUpdate;
  final VoidCallback? onConnected;
  final VoidCallback? onEnded;
  final void Function(String message)? onFailed;
  void Function(String stage, String payload)? onDebug;

  /// Called with the endpoint id and reaction keys whenever someone (local or
  /// remote) sends a Jitsi endpoint reaction.
  void Function(String owner, List<String> reactions)? onReaction;

  final Uuid _uuid = const Uuid();
  late final JitsiSdpHelper _sdp = JitsiSdpHelper(this);

  @override
  final List<JitsiParticipant> participants = [];
  @override
  String sdpApplication = '';
  @override
  String sdpDataMid = '2';

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  RTCPeerConnection? pc;
  MediaStream? localStream;
  RTCDataChannel? _dataChannel;
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final Map<String, RTCVideoRenderer> remoteRenderers = {};
  RTCVideoRenderer? remoteRenderer;

  String jid = '';
  String nick = '';
  String focusJid = '';
  String? jingleSid;
  String? bridgeSession;
  List<Map<String, dynamic>> _iceServers = [];
  Map<String, Map<String, dynamic>> _sdpMap = {};
  Map<String, Map<String, dynamic>> _sdpTemplate = {};
  bool _negotiating = false;
  bool _negotiationPending = false;
  final Map<String, String> _sourceOwners = {};
  final Map<String, Map<String, dynamic>> _remoteVideoSources = {};
  final Set<String> _peerEndpoints = {};
  String _lastConstraintSignature = '';
  bool _dataChannelAnnounced = false;
  bool _iceConnected = false;
  Timer? _connectTimer;
  Timer? _durationTimer;
  DateTime? _connectedAt;

  bool audioMuted = false;
  bool videoMuted = true;
  bool speakerOn = true;
  bool connected = false;
  bool closed = false;
  String stage = 'Menyiapkan panggilan';
  String? error;
  String callDuration = '';
  final List<String> diagnostics = [];
  String debugInfo = '';
  Timer? _statsTimer;
  Timer? _keepAliveTimer;
  int _pingSeq = 0;
  int remoteVideoTracks = 0;
  int remoteAudioTracks = 0;

  bool _remoteVideoActive = false;
  int _lastVideoBytes = 0;
  DateTime _lastVideoAt = DateTime.now();

  /// True while the bridge is actually delivering remote video frames. Used as
  /// a fallback when a peer's presence mute state is missing.
  bool get remoteVideoActive => _remoteVideoActive;

  /// Endpoint id of the current dominant speaker as reported by the bridge.
  String dominantSpeakerOwner = '';
  final Map<String, String> _syntheticSourceNames = {};
  final Map<String, String> _syntheticOwners = {};
  final Map<String, bool> _peerAudioMuted = {};
  final Map<String, String> _peerDisplayNames = {};
  final Map<String, bool> _peerVideoMuted = {};

  /// Synthetic msid (`remote-video-N`) to endpoint id, for mapping renderers to
  /// participants.
  Map<String, String> get rendererOwners => Map.unmodifiable(_syntheticOwners);

  bool audioMutedFor(String owner) => _peerAudioMuted[owner] ?? false;

  bool videoMutedFor(String owner) => _peerVideoMuted[owner] ?? false;

  /// Display name of the participant that owns [owner] (endpoint id).
  String nameForOwner(String owner) {
    if (owner.isEmpty) return '';
    final mapped = _peerDisplayNames[owner];
    if (mapped != null && mapped.trim().isNotEmpty) return mapped.trim();
    for (final participant in participants) {
      if (participant.jid.endsWith('/$owner')) return participant.nickName;
    }
    return '';
  }

  /// Remote video renderers that currently carry a stream, in arrival order.
  ///
  /// JVB's legacy mixed track (`mixedmslabel`) never carries RTP when the
  /// bridge uses SSRC rewriting, so real source-map tracks (`remote-video-N`)
  /// take precedence whenever they exist.
  List<RTCVideoRenderer> get activeVideoRenderers {
    final all = remoteRenderers.values
        .where((renderer) => renderer.srcObject != null)
        .toList(growable: false);
    final mapped = all
        .where((renderer) =>
            '${renderer.srcObject?.id ?? ''}'.startsWith('remote-video-'))
        .toList(growable: false);
    return mapped.isNotEmpty ? mapped : all;
  }

  String get _roomJid => '$room@muc.$xmppDomain';

  Future<void> connect() async {
    await localRenderer.initialize();
    await _openMedia();
    _connectTimer = Timer(const Duration(seconds: 25), () {
      if (!connected) {
        _fail('Server tidak merespons ($stage).');
      }
    });
    _connectSocket();
  }

  Future<void> _openMedia() async {
    try {
      // Always capture a camera track so the in-call camera button can turn
      // video on without a renegotiation; voice calls simply start with the
      // track disabled.
      final constraints = <String, dynamic>{
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        if (!warm)
          'video': {
            'facingMode': 'user',
            'width': {'ideal': 1280},
            'height': {'ideal': 720},
          },
      };
      localStream = await navigator.mediaDevices.getUserMedia(constraints);
      if (warm) {
        // Pre-join: negotiate signalling/media paths but send no audio/video
        // before the user answers.
        audioMuted = true;
        videoMuted = true;
        for (final track in localStream!.getTracks()) {
          track.enabled = false;
        }
      } else if (!startWithVideo) {
        videoMuted = true;
        for (final track in localStream!.getVideoTracks()) {
          track.enabled = false;
        }
      } else {
        videoMuted = false;
      }
      localRenderer.srcObject = localStream;
      _notify();
    } catch (e) {
      _fail('Tidak dapat mengakses mikrofon/kamera: $e');
    }
  }

  void _connectSocket() {
    final url =
        'wss://$host/xmpp-websocket?room=${Uri.encodeQueryComponent(room)}&token=${Uri.encodeQueryComponent(token)}';
    try {
      final channel = IOWebSocketChannel.connect(
        Uri.parse(url),
        protocols: const ['xmpp'],
        connectTimeout: const Duration(seconds: 15),
      );
      _channel = channel;
      _sub = channel.stream.listen(
        (raw) => _onStanza('$raw'),
        onError: (e) {
          _diag('WS error: $e');
          _transportClosed('$e');
        },
        onDone: () {
          _diag('WS ditutup server');
          _keepAliveTimer?.cancel();
          // Without the signaling socket Jicofo removes this participant and
          // the bridge stops forwarding media, so end instead of freezing.
          if (connected && !closed) {
            onDebug?.call('ws-closed', 'socket closed while connected');
            error = 'Koneksi sinyal terputus.';
            _notify();
            onFailed?.call(error!);
            return;
          }
          _transportClosed('closed');
        },
      );
      _send(
        '<open to="$xmppDomain" version="1.0" xmlns="urn:ietf:params:xml:ns:xmpp-framing"/>',
      );
      _setStage('Menghubungkan ke server');
    } catch (e) {
      _fail('Gagal menghubungkan ke server: $e');
    }
  }

  void _send(String xml) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.sink.add(xml);
    } catch (_) {}
  }

  String _iqId() => '${_uuid.v4()}:sendIQ';
  String _bindId = '';
  String _sessionId = '';
  String _discoId = '';
  String _conferenceId = '';

  void _onStanza(String msg) {
    if (msg.trim().isEmpty) return;
    final tag = RegExp(r'<([a-zA-Z0-9:_-]+)').firstMatch(msg)?.group(1) ?? '?';
    _diag('Terima <$tag>');
    try {
      if (msg.contains('<iq') && xmpp_utils.isPingQuery(msg)) {
        final doc = XmlDocument.parse(msg);
        final id = doc.rootElement.getAttribute('id');
        final from = doc.rootElement.getAttribute('from');
        if (id != null && from != null) {
          _send(xmpp_utils.buildPingResult(id: id, to: from));
        }
        return;
      }
      if (msg.contains('<iq') && xmpp_utils.isDiscoInfoQuery(msg)) {
        _answerDisco(msg);
      }
      if (msg.contains('<stream:features') || msg.contains('<features')) {
        if (msg.contains('<mechanism>ANONYMOUS</mechanism>')) {
          _send(
            '<auth mechanism="ANONYMOUS" xmlns="urn:ietf:params:xml:ns:xmpp-sasl"/>',
          );
        } else if (jid.isEmpty) {
          _bindId = _iqId();
          _send(
            '<iq id="$_bindId" type="set" xmlns="jabber:client"><bind xmlns="urn:ietf:params:xml:ns:xmpp-bind"/></iq>',
          );
        } else {
          _sessionId = _iqId();
          _send(
            '<iq id="$_sessionId" type="set" xmlns="jabber:client"><session xmlns="urn:ietf:params:xml:ns:xmpp-session"/></iq>',
          );
          _setStage('Menyiapkan sesi');
        }
        return;
      }
      if (msg.contains('<success')) {
        _send(
          '<open to="$xmppDomain" version="1.0" xmlns="urn:ietf:params:xml:ns:xmpp-framing"/>',
        );
        return;
      }
      if (msg.contains('<stream:error') || msg.contains('<failure')) {
        _fail('Autentikasi Jitsi gagal.');
        return;
      }
      if (msg.contains('type="error"') && msg.contains('jingle')) {
        error = 'Negosiasi media ditolak server.';
        _notify();
      }
      if (_bindId.isNotEmpty && msg.contains(_bindId)) {
        final doc = XmlDocument.parse(msg);
        final jidEl = doc.findAllElements('jid').firstOrNull;
        if (jidEl != null) {
          jid = jidEl.innerText;
          nick = jid.split('@').first.split('-').first;
          _send(
            '<iq id="$_sessionId" type="set" xmlns="jabber:client"><session xmlns="urn:ietf:params:xml:ns:xmpp-session"/></iq>',
          );
          _afterBind();
        }
        return;
      }
      if (msg.contains('<iq') && msg.contains('<services')) {
        _handleIceServices(msg);
      }
      if (_conferenceId.isNotEmpty && msg.contains(_conferenceId)) {
        _handleConference(msg);
        return;
      }
      if (msg.contains('<presence')) {
        _handlePresence(msg);
      }
      if (msg.contains('<jingle') && msg.contains('session-initiate')) {
        unawaited(_handleSessionInitiate(msg));
      }
      if (msg.contains('<jingle') && msg.contains('session-terminate')) {
        hangUp();
      }
    } catch (e) {
      debugPrint('Jitsi stanza error: $e');
    }
  }

  Future<void> _answerDisco(String msg) async {
    try {
      final doc = XmlDocument.parse(msg);
      final id = doc.rootElement.getAttribute('id');
      final from = doc.rootElement.getAttribute('from');
      if (id == null || from == null) return;
      _send(
        xmpp_utils.buildDiscoInfoResult(
          id: id,
          to: from,
          identities: JitsiSdpHelper.jitsiCapsIdentities,
          features: JitsiSdpHelper.jitsiCapsFeatures,
        ),
      );
    } catch (_) {}
  }

  void _startKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (closed) return;
      _send(
        '<iq id="ping-${++_pingSeq}" to="$xmppDomain" type="get" xmlns="jabber:client">'
        '<ping xmlns="urn:xmpp:ping"/></iq>',
      );
    });
  }

  void _afterBind() {
    _startKeepAlive();
    _discoId = _iqId();
    _send(
      '<iq id="$_discoId" to="$xmppDomain" type="get" xmlns="jabber:client"><services xmlns="urn:xmpp:extdisco:2"/></iq>',
    );
    _conferenceId = _iqId();
    final tokenAttr = token.isNotEmpty ? ' token="$token"' : '';
    _send(
      '<iq id="$_conferenceId" to="focus.$xmppDomain" type="set" xmlns="jabber:client">'
      '<conference machine-uid="${_uuid.v4().replaceAll('-', '')}" room="$_roomJid"$tokenAttr '
      'xmlns="http://jitsi.org/protocol/focus">'
      '<property name="startAudioMuted" value="10"/>'
      '<property name="startVideoMuted" value="10"/>'
      '<property name="rtcstatsEnabled" value="false"/>'
      '<property name="disableP2P" value="true"/>'
      '</conference></iq>',
    );
    _setStage('Meminta ruang panggilan');
  }

  void _handleConference(String msg) {
    if (xmpp_utils.isIqError(msg)) {
      _fail(
          'Server menolak panggilan (${xmpp_utils.extractErrorCondition(msg)}).');
      return;
    }
    final info = xmpp_utils.parseConferenceResponse(msg);
    if (info.focusJid != null) focusJid = info.focusJid!;
    if (info.ready == false) {
      Future.delayed(const Duration(seconds: 1), () {
        if (!closed) {
          final id = _iqId();
          _conferenceId = id;
          _send(
            '<iq id="$id" to="focus.$xmppDomain" type="set" xmlns="jabber:client">'
            '<conference machine-uid="${_uuid.v4().replaceAll('-', '')}" room="$_roomJid"'
            '${token.isNotEmpty ? ' token="$token"' : ''} '
            'xmlns="http://jitsi.org/protocol/focus">'
            '<property name="startAudioMuted" value="10"/>'
            '<property name="startVideoMuted" value="10"/>'
            '<property name="rtcstatsEnabled" value="false"/>'
            '<property name="disableP2P" value="true"/>'
            '</conference></iq>',
          );
        }
      });
      return;
    }
    _sendPresence();
    _setStage('Masuk ke ruang panggilan');
  }

  /// Reports the current mute state to the room. Sent twice because MUC
  /// presence updates are occasionally coalesced/lost.
  void _broadcastPresenceState() {
    _sendPresence();
    _sendMuteState();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!closed) {
        _sendPresence();
        _sendMuteState();
      }
    });
  }

  /// Belt-and-braces mute signalling over the data channel: some bridges drop
  /// MUC presence updates, and without this the peer kept showing a frozen or
  /// black frame instead of the avatar/initials.
  void _sendMuteState() {
    _sendData({
      'colibriClass': 'EndpointMessage',
      'to': '',
      'msg': {
        'name': 'sekitarin-mute',
        'audio': audioMuted,
        'video': videoMuted,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
    });
  }

  void _sendPresence() {
    final caps = JitsiSdpHelper.jitsiCapsVer;
    _send(
      '<presence to="$_roomJid/$nick" xmlns="jabber:client">'
      '<x xmlns="http://jabber.org/protocol/muc"/>'
      '<stats-id>${nick.isEmpty ? 'sekitarin' : nick}</stats-id>'
      '<c hash="sha-1" node="https://jitsi.org/jitsi-meet" ver="$caps" xmlns="http://jabber.org/protocol/caps"/>'
      '<features><feature var="https://jitsi.org/meet/e2ee"/></features>'
      '<jitsi_participant_codecList>vp9,h264,vp8,av1</jitsi_participant_codecList>'
      '<SourceInfo>{"$nick-a0":{"muted":$audioMuted},"$nick-v0":{"muted":$videoMuted}}</SourceInfo>'
      '<nick xmlns="http://jabber.org/protocol/nick">$displayName</nick>'
      '<p2p xmlns="http://jitsi.org/protocol/p2p"><enabled>false</enabled><stun>false</stun><turn>false</turn><backToP2PDelay>0</backToP2PDelay></p2p>'
      '<videoType xmlns="http://jitsi.org/jitmeet/video">camera</videoType>'
      '<videomuted xmlns="http://jitsi.org/jitmeet/video">$videoMuted</videomuted>'
      '<audiomuted xmlns="http://jitsi.org/jitmeet/audio">$audioMuted</audiomuted>'
      '</presence>',
    );
  }

  void _handlePresence(String msg) {
    try {
      final doc = XmlDocument.parse(msg);
      final from = doc.rootElement.getAttribute('from') ?? '';
      final type = doc.rootElement.getAttribute('type');
      if (type == 'error') {
        _fail(
            'Tidak bisa masuk ruang (${xmpp_utils.extractErrorCondition(msg)}).');
        return;
      }
      if (type == 'unavailable') {
        participants.removeWhere((p) => p.jid == from);
        if (from.startsWith('$_roomJid/')) {
          _peerEndpoints.remove(from.substring('$_roomJid/'.length));
        }
        _sendReceiverVideoConstraints(force: true);
        _notify();
        return;
      }
      final self = doc
          .findAllElements('status',
              namespace: 'http://jabber.org/protocol/muc#user')
          .any((s) => s.getAttribute('code') == '110');
      if (self) {
        _setStage('Menunggu media dari server');
        return;
      }
      if (from.contains('focus') ||
          (focusJid.isNotEmpty && from.startsWith(focusJid))) {
        if (!participants.any((p) => p.jid == from)) {
          participants.add(JitsiParticipant(jid: from, nickName: 'focus'));
          _notify();
        }
        return;
      }
      if (from.startsWith('$_roomJid/')) {
        final endpoint = from.substring('$_roomJid/'.length);
        if (endpoint.isEmpty || endpoint == nick) return;
        final nickElement = doc
            .findAllElements('nick',
                namespace: 'http://jabber.org/protocol/nick')
            .firstOrNull;
        final statsId =
            doc.findAllElements('stats-id').firstOrNull?.innerText.trim() ?? '';
        final endpointKey = statsId.isNotEmpty ? statsId : endpoint;
        final name = nickElement?.innerText ?? endpoint;
        final audioText = doc
            .findAllElements('audiomuted')
            .firstOrNull
            ?.innerText
            .toLowerCase();
        final videoText = doc
            .findAllElements('videomuted')
            .firstOrNull
            ?.innerText
            .toLowerCase();
        final audioMuted = audioText == 'true' || audioText == '1';
        final videoMuted = videoText == 'true' || videoText == '1';
        _peerAudioMuted[endpointKey] = audioMuted;
        _peerVideoMuted[endpointKey] = videoMuted;
        _peerDisplayNames[endpointKey] = name;
        final existing = participants.indexWhere((p) => p.jid == from);
        if (existing < 0) {
          participants.add(
            JitsiParticipant(
              jid: from,
              nickName: name,
              audioMute: audioMuted,
              videoMute: videoMuted,
            ),
          );
          _diag('Peserta masuk: $endpoint');
        } else {
          participants[existing] = participants[existing].copyWith(
            nickName: name,
            audioMute: audioMuted,
            videoMute: videoMuted,
          );
        }
        _peerEndpoints.add(endpoint);
        _sendReceiverVideoConstraints(force: true);
        // Jitsi clients ask again shortly after a peer joins; the bridge may
        // not have built its source map yet on the first request.
        unawaited(_refreshConstraintsLater());
        _notify();
      }
    } catch (_) {}
  }

  void _handleIceServices(String msg) {
    try {
      final doc = XmlDocument.parse(msg);
      final servers = <Map<String, dynamic>>[];
      final seen = <String>{};
      for (final service in doc.findAllElements('service')) {
        final type = service.getAttribute('type')?.toLowerCase();
        final host = service.getAttribute('host');
        if (type == null || host == null || host.isEmpty) continue;
        final port = service.getAttribute('port');
        final suffix = (port == null || port.isEmpty) ? '' : ':$port';
        if (type == 'stun' || type == 'stuns') {
          final url = '${type == 'stuns' ? 'stuns' : 'stun'}:$host$suffix';
          if (seen.add(url)) servers.add({'urls': url});
        } else if (type == 'turn' || type == 'turns') {
          final username = service.getAttribute('username');
          final password = service.getAttribute('password');
          if (username == null || password == null) continue;
          final transport = service.getAttribute('transport')?.toLowerCase();
          final query =
              type == 'turn' && transport != null && transport.isNotEmpty
                  ? '?transport=$transport'
                  : '';
          final url = '$type:$host$suffix$query';
          if (seen.add(url)) {
            servers.add(
                {'urls': url, 'username': username, 'credential': password});
          }
        }
      }
      if (servers.isNotEmpty) _iceServers = servers;
    } catch (_) {}
  }

  Future<void> _setupPeerConnection() async {
    if (pc != null) return;
    final config = <String, dynamic>{
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceServers': _iceServers,
    };
    final constraints = <String, dynamic>{
      'mandatory': {'OfferToReceiveAudio': false, 'OfferToReceiveVideo': false},
      'optional': [
        {'DtlsSrtpKeyAgreement': true},
        {'googEchoCancellation': true},
        {'googNoiseSuppression': true},
        {'googAutoGainControl': true},
      ],
    };
    pc = await createPeerConnection(config, constraints);
    final stream = localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        if (track.kind == 'video' && videoMuted) {
          track.enabled = false;
        }
        await pc!.addTrack(track, stream);
      }
    }
    // Use the same unordered auxiliary channel as the working
    // InfinityOne ISP-2194 client. The stock browser's "JVB data channel"
    // label/protocol does not receive source maps on this custom XMPP path.
    _dataChannel = await pc!.createDataChannel(
      'custom',
      RTCDataChannelInit()
        ..ordered = false
        ..maxRetransmits = 0,
    );
    _diag('Data channel dibuat: ${_dataChannel?.label}');
    onDebug?.call(
      'data-channel-created',
      'label=${_dataChannel?.label}; protocol=http://jitsi.org/protocols/colibri',
    );
    pc!.onDataChannel = (channel) {
      _dataChannel = channel;
      _diag('Data channel dari JVB: ${channel.label}');
      onDebug?.call(
        'data-channel-remote',
        'label=${channel.label}',
      );
      channel.onMessage = (message) => _handleDataMessage(message.text);
      channel.onDataChannelState = (state) {
        _diag('Remote data channel: ${state.name}');
        onDebug?.call('data-channel-state', 'remote=${state.name}');
        if (state == RTCDataChannelState.RTCDataChannelOpen) {
          _onDataChannelOpen();
          _onMediaConnected();
        }
      };
    };
    _dataChannel?.onMessage = (message) {
      _handleDataMessage(message.text);
    };
    _dataChannel?.onDataChannelState = (state) {
      _diag('Local data channel: ${state.name}');
      onDebug?.call('data-channel-state', 'local=${state.name}');
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        _onDataChannelOpen();
        _onMediaConnected();
      }
    };
    pc!.onIceConnectionState = (state) {
      _diag('ICE: ${state.name}');
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _iceConnected = true;
        _diag('ICE tersambung; menunggu DTLS/data channel');
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _fail('Koneksi media gagal (ICE).');
      }
    };
    pc!.onTrack = (event) async {
      onDebug?.call(
        'track',
        'kind=${event.track.kind};id=${event.track.id};'
            'streams=${event.streams.length}',
      );
      if (event.track.kind == 'video') {
        remoteVideoTracks++;
      } else if (event.track.kind == 'audio') {
        remoteAudioTracks++;
        _diag('Track audio diterima');
      }
      // ISP-2194 sends ReceiverVideoConstraints on every remote track event,
      // not only for video: the first request often arrives before the bridge
      // knows the source map, so each new track is another chance to ask.
      _sendReceiverVideoConstraints(force: true);
      if (event.track.kind != 'video') {
        _notify();
        return;
      }
      final streams = event.streams;
      // JVB delivers a single mixed video track whose msid is often empty on
      // the answer side; do not drop it just because no MediaStream is
      // attached to the event.
      final key = streams.isNotEmpty
          ? streams.first.id
          : (event.track.id ?? 'remote-${remoteVideoTracks}');
      if (key.isEmpty || remoteRenderers.containsKey(key)) {
        _notify();
        return;
      }
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      if (streams.isNotEmpty) {
        renderer.srcObject = streams.first;
      } else {
        final fallback = await createLocalMediaStream('remote-$key');
        await fallback.addTrack(event.track);
        renderer.srcObject = fallback;
      }
      _diag('Track video diterima: $key');
      remoteRenderers[key] = renderer;
      // JVB's legacy mixed source (msid "mixedmslabel") never carries RTP in
      // ssrc-rewriting mode; the real peer source arrives on a source-map
      // m-line with a "remote-video-N" msid. Show the real one, but keep the
      // mixed renderer as the initial placeholder.
      final isMixed = key.contains('mixedlabel') || key == 'mixedmslabel';
      if (!isMixed || remoteRenderer == null) {
        remoteRenderer = renderer;
      }
      _sendReceiverVideoConstraints(force: true);
      _notify();
    };
  }

  void _onMediaConnected() {
    if (connected) return;
    connected = true;
    error = null;
    stage = '';
    _connectedAt = DateTime.now();
    _connectTimer?.cancel();
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final started = _connectedAt;
      if (started == null) return;
      final seconds = DateTime.now().difference(started).inSeconds;
      final m = (seconds ~/ 60).toString().padLeft(2, '0');
      final s = (seconds % 60).toString().padLeft(2, '0');
      callDuration = '$m:$s';
      _notify();
    });
    // Video calls start on the speaker, voice calls on the earpiece.
    speakerOn = startWithVideo;
    unawaited(_applySpeakerRoute());
    _startStats();
    _sendReceiverVideoConstraints(force: true);
    unawaited(_refreshConstraintsLater());
    _notify();
    onConnected?.call();
  }

  Future<void> _handleSessionInitiate(String msg) async {
    try {
      final doc = XmlDocument.parse(msg);
      final from = doc.rootElement.getAttribute('from') ?? focusJid;
      final iqId = doc.rootElement.getAttribute('id');
      if (iqId != null && from.isNotEmpty) {
        _send(
            '<iq id="$iqId" to="$from" type="result" xmlns="jabber:client"/>');
      }
      if (!from.contains('focus') &&
          !(focusJid.isNotEmpty && from.startsWith(focusJid))) return;
      final jingle = doc.findAllElements('jingle').firstOrNull;
      final sid = jingle?.getAttribute('sid');
      if (sid == null) return;
      if (jingleSid == sid) return;
      jingleSid = sid;
      bridgeSession =
          doc.findAllElements('bridge-session').firstOrNull?.getAttribute('id');
      var index = participants.indexWhere((p) => p.jid == from);
      if (index == -1) {
        participants.add(JitsiParticipant(jid: from, nickName: 'focus'));
        index = participants.length - 1;
      }
      participants[index] =
          participants[index].copyWith(sessionInitiateData: msg, sid: sid);
      onDebug?.call('offer', msg);
      stage = 'Menyiapkan media';
      _notify();
      await _setupPeerConnection();
      await _answerJingle(index, msg);
    } catch (e) {
      _fail('Gagal memproses panggilan: $e');
    }
  }

  Future<void> _answerJingle(int idx, String msg) async {
    final peer = pc;
    if (peer == null) return;
    var remoteSdp = await _sdp.parseRemoteSdpFromJitsiXml(idx);
    if (remoteSdp == null) {
      _fail('Server tidak mengirim media.');
      return;
    }
    sdpApplication = await _sdp.jingleToSDP(msg, mediaType: 'data', mid: '2');
    sdpApplication = await _sdp.jingleToSDP(
      msg,
      mediaType: 'data',
      mid: sdpDataMid,
    );
    final doc = XmlDocument.parse(msg);
    String? focusIp;
    String? focusPort;
    for (final c in doc.findAllElements('candidate')) {
      final ip = c.getAttribute('ip') ?? '';
      final port = c.getAttribute('port') ?? '';
      if (!_sdp.isIPv4(ip)) continue;
      if (!_sdp.isPrivateIp(ip)) {
        focusIp = ip;
        focusPort = port;
        break;
      }
    }
    focusIp ??= doc
        .findAllElements('candidate')
        .map((c) => c.getAttribute('ip'))
        .whereType<String>()
        .firstOrNull;
    focusPort ??= doc
        .findAllElements('candidate')
        .map((c) => c.getAttribute('port'))
        .whereType<String>()
        .firstOrNull;
    _sdpMap = await _sdp.extactDataSDP(
      remoteSdp + sdpApplication,
      focusIp ?? '',
      focusPort ?? '',
    );
    onDebug?.call('remote-sdp', remoteSdp + sdpApplication);
    await peer.setRemoteDescription(RTCSessionDescription(
      remoteSdp + sdpApplication,
      'offer',
    ));
    var midIndex = 0;
    for (final content in doc.findAllElements('content')) {
      final description = content.findElements('description').firstOrNull;
      final media = description?.getAttribute('media') ??
          content.getAttribute('name') ??
          'audio';
      final localType = media == 'application' ? 'data' : media;
      String? sdpMid;
      for (final entry in _sdpMap.entries) {
        if (entry.key != 'master' && entry.value['type'] == localType) {
          sdpMid = entry.key;
          break;
        }
      }
      sdpMid ??= midIndex.toString();
      final candidates = content.findAllElements('candidate');
      for (final c in candidates) {
        final ip = c.getAttribute('ip');
        final port = c.getAttribute('port');
        final type = c.getAttribute('type');
        final protocol = c.getAttribute('protocol');
        if (ip == null || port == null || type == null || protocol == null) {
          continue;
        }
        final foundation = c.getAttribute('id') ?? '0';
        final component = c.getAttribute('component') ?? '1';
        final priority = c.getAttribute('priority') ?? '0';
        var candidate =
            'candidate:$foundation $component $protocol $priority $ip $port typ $type';
        final raddr = c.getAttribute('rel-addr');
        final rport = c.getAttribute('rel-port');
        if (raddr != null && rport != null) {
          candidate += ' raddr $raddr rport $rport';
        }
        try {
          await peer.addCandidate(RTCIceCandidate(candidate, sdpMid, midIndex));
        } catch (_) {}
      }
      midIndex++;
    }
    final answer = await peer.createAnswer({'voiceActivityDetection': true});
    await peer.setLocalDescription(answer);
    final localDescription = await peer.getLocalDescription();
    final localSdp = localDescription?.sdp ?? answer.sdp ?? '';
    onDebug?.call('answer-sdp', localSdp);
    final reordered = await _sdp.reorderSdpForVP8OrVP9(localSdp);
    _sdpTemplate = await _sdp.extactTemplateSDP(reordered);
    final xml = await _sdp.sdpToJingleSessionAccept(
      reordered,
      participants[idx].jid,
      jid,
      participants[idx].sid,
      idx,
      false,
    );
    onDebug?.call('accept', xml);
    _send(xml);
    _setStage('Menghubungkan media');
  }

  void _onDataChannelOpen() {
    if (_dataChannelAnnounced) return;
    _dataChannelAnnounced = true;
    _sendData({
      'colibriClass': 'SourceVideoTypeMessage',
      'sourceName': '$nick-v0',
      'videoType': 'camera'
    });
    _sendReceiverVideoConstraints(force: true);
    _sendMuteState();
    _diag(
      _iceConnected
          ? 'Data channel + ICE siap; meminta audio/video peserta'
          : 'Data channel siap; menunggu ICE dan meminta audio/video peserta',
    );
  }

  /// Sends a Jitsi endpoint reaction (`like`, `clap`, `laugh`, ...).
  void sendReaction(String key) {
    _sendData({
      'colibriClass': 'EndpointMessage',
      'to': '',
      'msg': {
        'name': 'endpoint-reaction',
        'reactions': [key],
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
    });
    onReaction?.call(nick, [key]);
  }

  void _sendData(Map<String, dynamic> data) {
    final channel = _dataChannel;
    if (channel == null ||
        channel.state != RTCDataChannelState.RTCDataChannelOpen) return;
    try {
      channel.send(RTCDataChannelMessage(jsonEncode(data)));
      onDebug?.call('sent-${data['colibriClass']}', jsonEncode(data));
    } catch (e) {
      _diag('Gagal mengirim data channel: $e');
    }
  }

  void _sendReceiverVideoConstraints({bool force = false}) {
    // Match InfinityOne ISP-2194: request the camera source of every peer
    // endpoint (`<endpoint>-v0`) together with any source names announced by
    // the bridge's VideoSourcesMap. The JVB's mixed `jvb-v0` source is kept as
    // a fallback while the endpoint source map is not known yet.
    final sourceNames = <String>{
      'jvb-v0',
      for (final endpoint in _peerEndpoints)
        if (endpoint.isNotEmpty) '$endpoint-v0',
      ..._remoteVideoSources.keys,
    }.toList();
    final constraints = <String, dynamic>{
      for (final source in sourceNames) source: {'maxHeight': 720},
    };
    final message = <String, dynamic>{
      'colibriClass': 'ReceiverVideoConstraints',
      'constraints': constraints,
      'defaultConstraints': {'maxHeight': 0},
      'lastN': -1,
      'onStageSources': sourceNames,
      'selectedSources': <String>[],
    };
    final signature = jsonEncode(message);
    if (!force && signature == _lastConstraintSignature) return;
    _lastConstraintSignature = signature;
    _sendData(message);
  }

  /// Jitsi resends receiver constraints ~2.5s and ~4.5s after a peer joins
  /// because the bridge may build its source map after the first request.
  Future<void> _refreshConstraintsLater() async {
    await Future.delayed(const Duration(milliseconds: 2500));
    if (closed || _dataChannel == null) return;
    _sendReceiverVideoConstraints(force: true);
    await Future.delayed(const Duration(milliseconds: 2000));
    if (closed || _dataChannel == null) return;
    _sendReceiverVideoConstraints(force: true);
  }

  void _handleDataMessage(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return;
      final cls = '${decoded['colibriClass'] ?? ''}';
      onDebug?.call('data-$cls', text);
      if (cls == 'VideoSourcesMap') {
        _onSources(decoded['mappedSources'] ?? decoded['sources'], 'video');
      } else if (cls == 'AudioSourcesMap') {
        _onSources(decoded['mappedSources'] ?? decoded['sources'], 'audio');
      } else if (cls == 'DominantSpeakerEndpointChangeEvent') {
        final owner = '${decoded['dominantSpeakerEndpoint'] ?? ''}';
        if (owner.isNotEmpty && owner != dominantSpeakerOwner) {
          dominantSpeakerOwner = owner;
          _notify();
        }
      } else if (cls == 'EndpointMessage') {
        final msg = decoded['msg'];
        if (msg is Map && '${msg['name']}' == 'sekitarin-mute') {
          final owner = '${decoded['from'] ?? ''}';
          if (owner.isNotEmpty && owner != nick) {
            _peerAudioMuted[owner] = msg['audio'] == true;
            _peerVideoMuted[owner] = msg['video'] == true;
            _notify();
          }
        } else if (msg is Map && '${msg['name']}' == 'endpoint-reaction') {
          final list = msg['reactions'];
          final keys = list is List
              ? list
                  .map((item) => '$item')
                  .where((item) => item.isNotEmpty)
                  .toList()
              : <String>[];
          if (keys.isNotEmpty) {
            onReaction?.call('${decoded['from'] ?? ''}', keys);
          }
        }
      } else if (cls == 'ReceiverVideoConstraints') {
        // Not required for basic media.
      }
    } catch (_) {}
  }

  void _onSources(dynamic raw, String sourceType) {
    if (raw is! List) return;
    var changed = false;
    for (final item in raw) {
      if (item is! Map) continue;
      final ownerId = '${item['owner'] ?? ''}';
      final sourceName = '${item['source'] ?? ''}';
      final ssrc = '${item['ssrc'] ?? ''}';
      if (ownerId.isEmpty || sourceName.isEmpty || ssrc.isEmpty) continue;
      if (ownerId == nick) continue;
      _sourceOwners[sourceName] = ownerId;
      if (ownerId.isNotEmpty) _peerEndpoints.add(ownerId);
      if (sourceType == 'video') {
        _remoteVideoSources[sourceName] = Map<String, dynamic>.from(item);
      }
      final rtx = '${item['rtx'] ?? ''}';
      if (sourceType == 'audio') {
        // Audio keeps a single receiver: replace the audio m-line's SSRC and
        // msid with the bridge-mapped source. Adding a second audio m-line
        // sometimes left the mapped SSRC unbound (no inbound audio at all).
        MapEntry<String, Map<String, dynamic>>? audioEntry;
        for (final entry in _sdpMap.entries) {
          if (entry.key == 'master') continue;
          if (entry.value['type'] == 'audio') {
            audioEntry = entry;
            break;
          }
        }
        if (audioEntry == null) continue;
        final synthetic = 'remote-audio-${++_remoteAudioSourceCount}';
        _syntheticSourceNames[sourceName] = synthetic;
        _syntheticOwners[synthetic] = ownerId;
        final entry = audioEntry.value;
        entry['msid'] = '$synthetic $synthetic';
        entry['ssrc'] = ['a=ssrc:$ssrc msid:$synthetic $synthetic'];
        entry['direction'] = 'sendrecv';
        _sdpMap[audioEntry.key] = entry;
        changed = true;
        onDebug?.call(
          'source-map',
          'type=audio;source=$sourceName;ssrc=$ssrc;mid=${audioEntry.key};merged=true',
        );
        continue;
      }
      // lib-jitsi's processSourceMap() puts every mapped SSRC on its own
      // m-line (addMlineForNewSource), with a fresh mid and a synthetic
      // "remote-video-N" msid. Appending the SSRC to the existing m-line does
      // not work: libwebrtc keeps a single receiver per m-line and never
      // creates a track for the extra SSRC, so no frames are ever decoded.
      final existingMid = _midForSource(sourceName);
      if (existingMid != null) continue;
      final mid = _nextMid();
      final synthetic = sourceType == 'video'
          ? 'remote-video-${++_remoteVideoSourceCount}'
          : 'remote-audio-${++_remoteAudioSourceCount}';
      _syntheticSourceNames[sourceName] = synthetic;
      _syntheticOwners[synthetic] = ownerId;
      final ssrcLines = <String>[
        'a=ssrc:$ssrc msid:$synthetic $synthetic',
      ];
      if (rtx.isNotEmpty) {
        ssrcLines.add('a=ssrc:$rtx msid:$synthetic $synthetic');
        ssrcLines.add('a=ssrc-group:FID $ssrc $rtx');
      }
      _sdpMap[mid] = <String, dynamic>{
        'type': sourceType,
        'direction': 'sendonly',
        'ssrc': ssrcLines,
        'msid': null,
        'source': sourceName,
      };
      changed = true;
      onDebug?.call(
        'source-map',
        'type=$sourceType;source=$sourceName;ssrc=$ssrc;mid=$mid;msid=$synthetic',
      );
    }
    if (changed) {
      _scheduleNegotiation();
      if (sourceType == 'video') _sendReceiverVideoConstraints(force: true);
    }
  }

  int _remoteVideoSourceCount = 0;
  int _remoteAudioSourceCount = 0;
  int _statsUploadTick = 0;
  DateTime? _lastConstraintRetryAt;

  String? _midForSource(String sourceName) {
    for (final entry in _sdpMap.entries) {
      if (entry.key == 'master') continue;
      if ('${entry.value['source'] ?? ''}' == sourceName) return entry.key;
    }
    return null;
  }

  String _nextMid() {
    var maxMid = 0;
    _sdpMap.forEach((key, _) {
      if (key == 'master') return;
      final value = int.tryParse(key);
      if (value != null && value > maxMid) maxMid = value;
    });
    return '${maxMid + 1}';
  }

  void _scheduleNegotiation() {
    if (pc == null || _negotiating) return;
    _negotiationPending = true;
    Future.delayed(const Duration(milliseconds: 200), _flushNegotiation);
  }

  Future<void> _flushNegotiation() async {
    if (_negotiating || !_negotiationPending) return;
    final peer = pc;
    if (peer == null) return;
    if (_sdpTemplate.isEmpty || _sdpMap['master'] == null) return;
    if (peer.signalingState != RTCSignalingState.RTCSignalingStateStable) {
      Future.delayed(const Duration(milliseconds: 300), _flushNegotiation);
      return;
    }
    _negotiating = true;
    _negotiationPending = false;
    onDebug?.call('negotiation', 'start');
    try {
      final master = _sdpMap['master']!;
      final buffer = StringBuffer();
      buffer.writeln('v=0');
      final noNego = (int.tryParse('${master['lastNegotiation']}') ?? 0) + 1;
      buffer.writeln('o=- ${master['sid']} $noNego IN IP4 127.0.0.1');
      buffer.writeln('s=-');
      buffer.writeln('t=0 0');
      buffer.writeln('a=msid-semantic: WMS mixedmslabel');
      final mids = <String>[];
      _sdpMap.forEach((key, value) {
        if (key != 'master') mids.add(key);
      });
      buffer.writeln('a=group:BUNDLE ${mids.join(' ')}');
      var detectVideo = false;
      for (final entry in _sdpMap.entries) {
        if (entry.key == 'master') continue;
        final value = entry.value;
        final template = _sdpTemplate[value['type']];
        final lines = template?['lines'];
        if (lines is! List) continue;
        for (final rawLine in lines) {
          var line = '$rawLine';
          line = line.replaceAll('{{port}}', '${master['port']}');
          line = line.replaceAll('{{ip}}', '${master['ip']}');
          line = line.replaceAll('{{direction}}', '${value['direction']}');
          line = line.replaceAll('{{setup}}', '${master['setup']}');
          line = line.replaceAll('{{pwd}}', '${master['pwd']}');
          line = line.replaceAll('{{ufrag}}', '${master['ufrag']}');
          line = line.replaceAll(
            '{{fingerprint}}',
            '${master['fingerprint']}',
          );
          line = line.replaceAll('{{mid}}', entry.key);
          buffer.writeln(line);
          if (line.contains('fingerprint')) {
            if (value['msid'] != null)
              buffer.writeln('a=msid:${value['msid']}');
            final candidates = master['candidates'];
            if (candidates is List) {
              for (final candidate in candidates) {
                buffer.writeln('$candidate');
              }
            }
            final ssrcs = value['ssrc'];
            if (ssrcs is List) {
              for (final ssrc in ssrcs) {
                buffer.writeln('$ssrc');
              }
            }
          }
          if (line.contains('video') && !detectVideo) {
            detectVideo = true;
            buffer.writeln('b=AS:400');
          }
        }
      }
      await peer.setRemoteDescription(
        RTCSessionDescription(buffer.toString(), 'offer'),
      );
      final answer = await peer.createAnswer({'voiceActivityDetection': true});
      await peer.setLocalDescription(answer);
      master['lastNegotiation'] = '$noNego';
      onDebug?.call('negotiation-applied', buffer.toString());
      _diag('Renegosiasi media diterapkan');
      _sendReceiverVideoConstraints(force: true);
    } catch (e) {
      onDebug?.call('negotiation-error', '$e');
      _diag('Renegosiasi gagal: $e');
      _negotiationPending = true;
    } finally {
      _negotiating = false;
      if (_negotiationPending) _scheduleNegotiation();
    }
  }

  Future<void> toggleAudio() async {
    audioMuted = !audioMuted;
    final stream = localStream;
    if (stream != null) {
      for (final track in stream.getAudioTracks()) {
        track.enabled = !audioMuted;
      }
    }
    _broadcastPresenceState();
    _notify();
  }

  Future<void> toggleVideo() async {
    videoMuted = !videoMuted;
    _broadcastPresenceState();
    final stream = localStream;
    if (stream != null) {
      final tracks = stream.getVideoTracks();
      if (tracks.isEmpty && !videoMuted) {
        try {
          final media = await navigator.mediaDevices.getUserMedia({
            'audio': false,
            'video': {'facingMode': 'user'},
          });
          final track = media.getVideoTracks().first;
          await pc?.addTrack(track, media);
          localStream = media;
          localRenderer.srcObject = media;
        } catch (_) {
          videoMuted = true;
        }
      }
      for (final track
          in localStream?.getVideoTracks() ?? <MediaStreamTrack>[]) {
        track.enabled = !videoMuted;
      }
    }
    _notify();
  }

  /// Activate microphone (and camera for video) after the call is accepted.
  Future<void> activate({required bool video}) async {
    if (audioMuted) await toggleAudio();
    if (video && videoMuted) await toggleVideo();
  }

  Future<void> switchCamera() async {
    final tracks = localStream?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    await Helper.switchCamera(tracks.first);
  }

  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    await _applySpeakerRoute();
    _notify();
  }

  /// Android's audio switch is created when the audio session starts, so the
  /// route request is retried a few times; a single early call was ignored on
  /// some devices and speaker/earpiece sounded the same.
  Future<void> _applySpeakerRoute([int attempt = 0]) async {
    await Helper.setSpeakerphoneOn(speakerOn);
    if (attempt >= 3 || closed) return;
    Future.delayed(Duration(milliseconds: 500 + attempt * 900), () {
      if (!closed) unawaited(_applySpeakerRoute(attempt + 1));
    });
  }

  void _diag(String line) {
    diagnostics.add(line);
    if (diagnostics.length > 8) diagnostics.removeAt(0);
  }

  void _setStage(String value) {
    stage = value;
    _diag(value);
    _notify();
  }

  void _startStats() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      final peer = pc;
      if (peer == null) return;
      try {
        final reports = await peer.getStats();
        var inAudio = 0, inVideo = 0, outAudio = 0, outVideo = 0;
        var dtls = '', pair = '';
        var inVideoSsrc = '';
        var inAudioSsrc = '';
        var bestVideo = -1;
        var inVideoFrames = 0;
        var inVideoDecoded = 0;
        var inVideoWidth = 0;
        var inVideoHeight = 0;
        var outVideoFrames = 0;
        for (final report in reports) {
          final values = report.values;
          if (report.type == 'inbound-rtp') {
            final kind = '${values['kind'] ?? values['mediaType'] ?? ''}';
            final bytes = _asIntValue(values['bytesReceived']);
            if (kind == 'audio') {
              inAudio += bytes;
              final ssrc = '${values['ssrc'] ?? ''}';
              if (ssrc.isNotEmpty && bytes > 0) inAudioSsrc = ssrc;
            }
            if (kind == 'video') {
              inVideo += bytes;
              if (bytes > bestVideo) {
                bestVideo = bytes;
                inVideoSsrc = '${values['ssrc'] ?? ''}';
              }
              inVideoFrames = _asIntValue(values['framesReceived']);
              inVideoDecoded = _asIntValue(values['framesDecoded']);
              inVideoWidth = _asIntValue(values['frameWidth']);
              inVideoHeight = _asIntValue(values['frameHeight']);
            }
          } else if (report.type == 'outbound-rtp') {
            final kind = '${values['kind'] ?? values['mediaType'] ?? ''}';
            final bytes = _asIntValue(values['bytesSent']);
            if (kind == 'audio') outAudio = bytes;
            if (kind == 'video') {
              outVideo = bytes;
              outVideoFrames = _asIntValue(values['framesEncoded']);
            }
          } else if (report.type == 'transport') {
            dtls = '${values['dtlsState'] ?? ''}';
          } else if (report.type == 'candidate-pair' &&
              '${values['state']}' == 'succeeded') {
            pair = 'ok';
          }
        }
        final now = DateTime.now();
        if (inVideo > _lastVideoBytes) {
          _lastVideoBytes = inVideo;
          _lastVideoAt = now;
          if (!_remoteVideoActive) {
            _remoteVideoActive = true;
            _notify();
          }
        } else if (_remoteVideoActive &&
            now.difference(_lastVideoAt) > const Duration(seconds: 4)) {
          _remoteVideoActive = false;
          _notify();
        }
        // Video can silently stall when the bridge drops the forwarded source
        // (blank frame while the track is still attached). Ask the bridge for
        // the sources again — this does not renegotiate SDP.
        final stalled = remoteVideoTracks > 0 && inVideo == 0 ||
            (inVideo > 0 && now.difference(_lastVideoAt).inSeconds >= 5);
        final lastRetry = _lastConstraintRetryAt;
        if (connected &&
            stalled &&
            _dataChannel?.state == RTCDataChannelState.RTCDataChannelOpen &&
            (lastRetry == null ||
                now.difference(lastRetry) >= const Duration(seconds: 6))) {
          _lastConstraintRetryAt = now;
          _diag('Video macet: meminta ulang constraints');
          onDebug?.call(
            'video-stall',
            'inVideo=$inVideo;frames=$inVideoFrames;tracks=$remoteVideoTracks',
          );
          _sendReceiverVideoConstraints(force: true);
        }
        if (++_statsUploadTick % 2 == 0) {
          onDebug?.call(
            'webrtc-stats',
            jsonEncode({
              'inAudio': inAudio,
              'inAudioSsrc': inAudioSsrc,
              'inVideo': inVideo,
              'inVideoSsrc': inVideoSsrc,
              'inVideoFrames': inVideoFrames,
              'inVideoDecoded': inVideoDecoded,
              'inVideoWidth': inVideoWidth,
              'inVideoHeight': inVideoHeight,
              'outAudio': outAudio,
              'outVideo': outVideo,
              'outVideoFrames': outVideoFrames,
              'renderers': remoteRenderers.keys.toList(),
            }),
          );
        }
        debugInfo = 'ice=${pair.isEmpty ? '-' : 'ok'} dtls=$dtls\n'
            'masuk a=${(inAudio / 1024).round()}KB v=${(inVideo / 1024).round()}KB\n'
            'keluar a=${(outAudio / 1024).round()}KB v=${(outVideo / 1024).round()}KB\n'
            'track v=$remoteVideoTracks a=$remoteAudioTracks';
        _notify();
      } catch (_) {}
    });
  }

  int _asIntValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  void _notify() => onUpdate?.call();

  void _fail(String message) {
    if (closed) return;
    error = message;
    _diag('Gagal: $message');
    _notify();
    onFailed?.call(message);
  }

  void _transportClosed(String reason) {
    if (closed || connected) return;
    _fail('Koneksi ke server terputus.');
  }

  Future<void> hangUp() async {
    if (closed) return;
    closed = true;
    _connectTimer?.cancel();
    _durationTimer?.cancel();
    _keepAliveTimer?.cancel();
    try {
      _send(
          '<presence type="unavailable" to="$_roomJid/$nick" xmlns="jabber:client"/>');
    } catch (_) {}
    try {
      await _dataChannel?.close();
    } catch (_) {}
    try {
      await pc?.close();
    } catch (_) {}
    pc = null;
    try {
      await _sub?.cancel();
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    for (final renderer in remoteRenderers.values) {
      try {
        await renderer.dispose();
      } catch (_) {}
    }
    remoteRenderers.clear();
    remoteRenderer = null;
    try {
      for (final track in localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
    } catch (_) {}
    localStream = null;
    try {
      await localRenderer.dispose();
    } catch (_) {}
    onEnded?.call();
    _notify();
  }
}
