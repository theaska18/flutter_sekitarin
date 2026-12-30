import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/common.dart';

void main() {
  test('parses legacy shared contact text', () {
    final card = parseContactCardBody('👤 Asep Kamaludin\n@aska');
    expect(card, {'name': 'Asep Kamaludin', 'handle': 'aska'});
  });

  test('ignores ordinary text and malformed contact text', () {
    expect(parseContactCardBody('halo'), isNull);
    expect(parseContactCardBody('👤 Only name'), isNull);
    expect(parseContactCardBody('Asep\n@aska'), isNull);
    expect(parseContactCardBody('👤 Asep\nbukan handle'), isNull);
    expect(parseContactCardBody('👤 Asep\n@aska\nextra'), isNull);
  });
}
