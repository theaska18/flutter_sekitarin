import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/services/jitsi/xmpp_utils.dart' as xmpp_utils;

void main() {
  test('Conference response reads the focusjid attribute', () {
    final info = xmpp_utils.parseConferenceResponse(
      "<iq type='result' id='c1'><conference room='room@muc.meet.jitsi' "
      "focusjid='focus@auth.meet.jitsi/focus' ready='true'/></iq>",
    );

    expect(info.focusJid, 'focus@auth.meet.jitsi/focus');
    expect(info.ready, isTrue);
  });
}
