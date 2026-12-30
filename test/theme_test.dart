import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/fluent/theme.dart';

void main() {
  test('light and dark themes keep matching brightness', () {
    final light = buildSekitarFluentTheme(Brightness.light);
    final dark = buildSekitarFluentTheme(Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.micaBackgroundColor, isNot(dark.micaBackgroundColor));
  });
}
