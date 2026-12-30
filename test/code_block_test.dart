import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/services/code_block_parser.dart';
import 'package:sekitar_app/ui/widgets/code_block_card.dart';

void main() {
  test('parses fenced code blocks with language', () {
    final segments = parseCodeSegments('Lihat kode ini:\n```dart\nvoid main() {}\n```');
    expect(segments, hasLength(2));
    expect(segments.first.isCode, isFalse);
    expect(segments.first.text.trim(), 'Lihat kode ini:');
    expect(segments.last.isCode, isTrue);
    expect(segments.last.language, 'dart');
    expect(segments.last.text, 'void main() {}');
  });

  test('plain text stays a single text segment', () {
    final segments = parseCodeSegments('halo dunia');
    expect(segments, hasLength(1));
    expect(segments.first.isCode, isFalse);
    expect(segments.first.text, 'halo dunia');
  });

  testWidgets('code card shows line numbers, language and code', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: Center(
            child: CodeBlockCard(
              code: 'line1\nline2\nline3',
              language: 'dart',
              color: const Color(0xFF1D4ED8),
              dark: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('DART'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('line1'), findsOneWidget);
    expect(find.text('line3'), findsOneWidget);
  });
}
