import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/widgets/fluent/app_navigation.dart';

void main() {
  testWidgets('bottom navigation renders badges and selects tabs', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          footer: AppBottomNav(
            currentIndex: 0,
            onSelected: (index) => selected = index,
            destinations: const [
              AppNavDestination(
                icon: FluentIcons.chat,
                label: 'Chat',
                badge: 5,
              ),
              AppNavDestination(
                icon: FluentIcons.map_pin,
                label: 'Map',
              ),
              AppNavDestination(
                icon: FluentIcons.contact,
                label: 'Profile',
                dot: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    await tester.tap(find.text('Map'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(selected, 1);
  });
}
