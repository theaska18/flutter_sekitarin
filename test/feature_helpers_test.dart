import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  test('traffic level follows rush hours', () {
    expect(trafficLevel(DateTime(2026, 1, 5, 7, 30)), 2);
    expect(trafficLevel(DateTime(2026, 1, 5, 12, 0)), 1);
    expect(trafficLevel(DateTime(2026, 1, 5, 17, 15)), 2);
    expect(trafficLevel(DateTime(2026, 1, 5, 20, 0)), 1);
    expect(trafficLevel(DateTime(2026, 1, 5, 23, 0)), 0);
    expect(trafficFactor(DateTime(2026, 1, 5, 7, 30)), 1.35);
    expect(trafficFactor(DateTime(2026, 1, 5, 12, 0)), 1.15);
    expect(trafficFactor(DateTime(2026, 1, 5, 23, 0)), 1.0);
  });

  test('messagePreview hides encrypted bodies and labels GIF/sticker', () {
    String? prev;
    // messagePreview uses UiText.global which works without bindings.
    prev = messagePreview({
      'type': 'text',
      'body': 'e2ee:v1:abcdef',
    } as Map<String, dynamic>);
    expect(prev, isNot(contains('e2ee:')));
    expect(prev, isNotEmpty);
    expect(
      messagePreview({'type': 'text', 'body': 'sticker:🔥'} as Map<String, dynamic>),
      '🔥',
    );
    expect(
      messagePreview({'type': 'text', 'body': 'gif:https://x/y.gif'} as Map<String, dynamic>),
      'GIF',
    );
  });
}
