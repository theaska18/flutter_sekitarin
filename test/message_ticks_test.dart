import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/widgets/message_ticks.dart';

void main() {
  Future<List<Icon>> pumpTicks(
    WidgetTester tester,
    Widget ticks,
  ) async {
    await tester.pumpWidget(
      FluentApp(
        home: Center(child: ticks),
      ),
    );
    return tester
        .widgetList<Icon>(find.byType(Icon))
        .toList();
  }

  testWidgets('sent shows one neutral check', (tester) async {
    final icons = await pumpTicks(
      tester,
      const MessageTicks(color: Color(0xFF888888)),
    );
    expect(icons.length, 1);
    expect(icons.single.icon, FluentIcons.check_mark);
    expect(icons.single.color, const Color(0xFF888888));
  });

  testWidgets('delivered shows two neutral checks', (tester) async {
    final icons = await pumpTicks(
      tester,
      const MessageTicks(color: Color(0xFF888888), delivered: true),
    );
    expect(icons.length, 2);
    for (final icon in icons) {
      expect(icon.icon, FluentIcons.check_mark);
      expect(icon.color, const Color(0xFF888888));
    }
  });

  testWidgets('read shows two blue checks', (tester) async {
    final icons = await pumpTicks(
      tester,
      const MessageTicks(
        color: Color(0xFF888888),
        delivered: true,
        read: true,
      ),
    );
    expect(icons.length, 2);
    for (final icon in icons) {
      expect(icon.icon, FluentIcons.check_mark);
      expect(icon.color, MessageTicks.readBlue);
    }
  });

  testWidgets('pending and failed show their own icons', (tester) async {
    var icons = await pumpTicks(
      tester,
      const MessageTicks(color: Color(0xFF888888), pending: true),
    );
    expect(icons.single.icon, FluentIcons.clock);

    icons = await pumpTicks(
      tester,
      const MessageTicks(
        color: Color(0xFF888888),
        failed: true,
        errorColor: Color(0xFFCC0000),
      ),
    );
    expect(icons.single.icon, FluentIcons.error_badge);
    expect(icons.single.color, const Color(0xFFCC0000));
  });
}
