import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/chat/message_reaction_bar.dart';

void main() {
  testWidgets('reaction bar renders counts and triggers taps', (tester) async {
    String? tapped;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: Center(
            child: MessageReactionBar(
              reactions: const {'👍': 3, '❤️': 1},
              myReaction: '👍',
              onReact: (emoji) => tapped = emoji,
            ),
          ),
        ),
      ),
    );
    expect(find.text('👍'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.text('❤️'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tapped, '❤️');
  });

  testWidgets('reaction picker returns the selected emoji', (tester) async {
    String? selected;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: ReactionPickerRow(
            emojis: const ['❤️', '👍', '😂', '😮', '😢', '🙏'],
            selected: '👍',
            onSelected: (emoji) => selected = emoji,
          ),
        ),
      ),
    );
    await tester.tap(find.text('😂'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(selected, '😂');
  });
}
