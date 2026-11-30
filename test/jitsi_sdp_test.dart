import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/services/jitsi/jitsi_participant.dart';
import 'package:sekitar_app/services/jitsi/jitsi_sdp_helper.dart';

class _Session implements JitsiSessionView {
  @override
  final List<JitsiParticipant> participants = [
    JitsiParticipant(
      jid: 'focus@auth.meet.jitsi/focus',
      nickName: 'focus',
      sid: 'sid-1',
      sessionInitiateData: '''
<iq><jingle sid="sid-1">
  <content name="audio"><description media="audio"/></content>
  <content name="video"><description media="video"/></content>
  <content name="data"><description media="application"/></content>
</jingle></iq>
''',
    ),
  ];

  @override
  String sdpApplication = '''
 m=application 9 UDP/DTLS/SCTP webrtc-datachannel
 a=ice-ufrag:remote-data
 a=ice-pwd:remote-data-password
 a=fingerprint:sha-256 00:11:22
 a=setup:actpass
 a=mid:2
 ''';

  @override
  String sdpDataMid = '2';
}

void main() {
  test('Jingle answer retains recvonly video content and per-m-line ICE',
      () async {
    const sdp = '''v=0
    o=- 1 2 IN IP4 127.0.0.1
    s=-
    t=0 0
    a=group:BUNDLE 0 1
    m=audio 9 UDP/TLS/RTP/SAVPF 111
    a=mid:0
    a=ice-ufrag:audioU
    a=ice-pwd:audioPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    a=sendrecv
    a=rtpmap:111 opus/48000/2
    a=msid:stream-a track-a
    a=ssrc:123456 cname:audio-cname
    m=video 9 UDP/TLS/RTP/SAVPF 100
    a=mid:1
    a=ice-ufrag:videoU
    a=ice-pwd:videoPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    a=recvonly
    a=rtpmap:100 VP8/90000
    m=application 9 UDP/DTLS/SCTP webrtc-datachannel
    a=mid:2
    a=ice-ufrag:dataU
    a=ice-pwd:dataPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    ''';
    final helper = JitsiSdpHelper(_Session());
    final result = await helper.sdpToJingleSessionAccept(
      sdp,
      'focus@auth.meet.jitsi/focus',
      '12345678@meet.jitsi/resource',
      'sid-1',
      0,
      false,
    );

    expect(
        result,
        contains(
            '<content creator="responder" name="video" senders="initiator">'));
    expect(result, contains('<content name="video"/>'));
    expect(result, contains('media="video"'));
    expect(
        result,
        contains(
            '<content creator="responder" name="audio" senders="both">'));
    expect(result, contains('media="audio" ssrc="123456"'));
    expect(result, contains('<content name="audio"/>'));
    expect(result, contains('ufrag="audioU"'));
    expect(result, contains('pwd="audioPassword"'));
    expect(result, contains('ufrag="videoU"'));
    expect(result, contains('pwd="videoPassword"'));
    expect(result, contains('ufrag="dataU"'));
    expect(result, contains('pwd="dataPassword"'));
  });

  test('Remote SDP bundles the data content before it is generated', () async {
    final session = _Session();
    // Mirrors the real call order: parseRemoteSdpFromJitsiXml runs before
    // sdpApplication is populated.
    session.sdpApplication = '';
    session.participants[0] = JitsiParticipant(
      jid: 'focus@auth.meet.jitsi/focus',
      nickName: 'focus',
      sid: 'sid-1',
      sessionInitiateData: '''
<iq><jingle sid="sid-1">
  <content creator="initiator" name="audio">
    <description media="audio"><payload-type id="111" name="opus" clockrate="48000" channels="2"/></description>
    <transport ufrag="u" pwd="p" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><fingerprint xmlns="urn:xmpp:jingle:apps:dtls:0" hash="sha-256">00:11</fingerprint></transport>
  </content>
  <content creator="initiator" name="video">
    <description media="video"><payload-type id="100" name="VP8" clockrate="90000"/></description>
    <transport ufrag="u" pwd="p" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><fingerprint xmlns="urn:xmpp:jingle:apps:dtls:0" hash="sha-256">00:11</fingerprint></transport>
  </content>
  <content creator="initiator" name="data">
    <description media="application"/>
    <transport ufrag="u" pwd="p" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><sctpmap number="5000" protocol="webrtc-datachannel" xmlns="urn:xmpp:jingle:transports:dtls-sctp:1" streams="0"/></transport>
  </content>
</jingle></iq>
''',
    );
    final helper = JitsiSdpHelper(session);
    final sdp = await helper.parseRemoteSdpFromJitsiXml(0);

    expect(sdp, isNotNull);
    expect(sdp!, contains('a=group:BUNDLE 0 1 2'));
    expect(session.sdpDataMid, '2');
    // The client answer must keep the data m-line on the bundled transport;
    // an unbundled data transport never completes DTLS/SCTP with JVB.
    expect(sdp, contains('m=audio'));
    expect(sdp, contains('m=video'));
  });

  test('Remote SDP lets the first audio and video m-line send media', () async {
    const contents = '''
  <content creator="initiator" name="audio">
    <description media="audio"><payload-type id="111" name="opus" clockrate="48000" channels="2"/></description>
    <transport ufrag="u-a" pwd="p-a" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><fingerprint xmlns="urn:xmpp:jingle:apps:dtls:0" hash="sha-256">00:11</fingerprint></transport>
  </content>
  <content creator="initiator" name="video">
    <description media="video"><payload-type id="100" name="VP8" clockrate="90000"/></description>
    <transport ufrag="u-v" pwd="p-v" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><fingerprint xmlns="urn:xmpp:jingle:apps:dtls:0" hash="sha-256">00:11</fingerprint></transport>
  </content>
  <content creator="initiator" name="data">
    <description media="application"/>
    <transport ufrag="u-d" pwd="p-d" xmlns="urn:xmpp:jingle:transports:ice-udp:1"><sctpmap number="5000" protocol="webrtc-datachannel" xmlns="urn:xmpp:jingle:transports:dtls-sctp:1" streams="0"/></transport>
  </content>
''';
    final session = _Session();
    session.participants[0] = JitsiParticipant(
      jid: 'focus@auth.meet.jitsi/focus',
      nickName: 'focus',
      sid: 'sid-1',
      sessionInitiateData: '''
<iq><jingle sid="sid-1">$contents
  <json-message>${'{"sources":{"peerA":[[{"s":"2001","n":"peerA-v0","m":"peerA-v0 peerA-video-0"}],[],[{"s":"1001","n":"peerA-a0","m":"peerA-a0 peerA-audio-0"}]],"peerB":[[{"s":"2002","n":"peerB-v0","m":"peerB-v0 peerB-video-0"}],[],[{"s":"1002","n":"peerB-a0","m":"peerB-a0 peerB-audio-0"}]]}}'}</json-message>
</jingle></iq>
''',
    );
    final helper = JitsiSdpHelper(session);
    final sdp = await helper.parseRemoteSdpFromJitsiXml(0);

    expect(sdp, isNotNull);
    expect(RegExp('m=audio').allMatches(sdp!).length, 2);
    expect(RegExp('m=video').allMatches(sdp).length, 2);
    // The first m-line of each media type must allow local tracks so the
    // answer carries our SSRC; extra participant m-lines stay receive-only.
    expect(RegExp('a=sendrecv').allMatches(sdp).length, 2);
    expect(RegExp('a=sendonly').allMatches(sdp).length, 2);
    expect(sdp, contains('a=group:BUNDLE 0 1 2 3 4'));
  });

  test('Jingle answer keeps a receive-only audio content', () async {
    const sdp = '''v=0
    o=- 1 2 IN IP4 127.0.0.1
    s=-
    t=0 0
    a=group:BUNDLE 0 1
    m=audio 9 UDP/TLS/RTP/SAVPF 111
    a=mid:0
    a=ice-ufrag:audioU
    a=ice-pwd:audioPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    a=recvonly
    a=rtpmap:111 opus/48000/2
    m=video 9 UDP/TLS/RTP/SAVPF 100
    a=mid:1
    a=ice-ufrag:videoU
    a=ice-pwd:videoPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    a=recvonly
    a=rtpmap:100 VP8/90000
    m=application 9 UDP/DTLS/SCTP webrtc-datachannel
    a=mid:2
    a=ice-ufrag:dataU
    a=ice-pwd:dataPassword
    a=fingerprint:sha-256 11:22:33
    a=setup:active
    ''';
    final helper = JitsiSdpHelper(_Session());
    final result = await helper.sdpToJingleSessionAccept(
      sdp,
      'focus@auth.meet.jitsi/focus',
      '12345678@meet.jitsi/resource',
      'sid-1',
      0,
      false,
    );

    expect(
        result,
        contains(
            '<content creator="responder" name="audio" senders="initiator">'));
    expect(result, contains('<content name="audio"/>'));
    expect(result, contains('media="audio"'));
    expect(
        result,
        contains(
            '<content creator="responder" name="video" senders="initiator">'));
  });
}
