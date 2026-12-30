import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/services/link_preview_service.dart';
import 'package:sekitar_app/ui/widgets/link_preview_card.dart';

void main() {
  test('extracts and normalises links from message text', () {
    expect(
      firstLinkInText('Cek ini https://example.com/a?b=1.'),
      'https://example.com/a?b=1',
    );
    expect(
      firstLinkInText('Buka www.example.com/path ya'),
      'https://www.example.com/path',
    );
    expect(firstLinkInText('Cek byderr.com ya'), 'https://byderr.com');
    expect(firstLinkInText('tanpa link di sini'), isNull);
  });

  testWidgets('link preview card shows metadata and opens the URL', (
    tester,
  ) async {
    Uri? opened;
    const preview = LinkPreview(
      url: 'https://example.com/article',
      domain: 'example.com',
      title: 'Contoh Artikel',
      description: 'Deskripsi singkat halaman.',
    );
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: Center(
            child: LinkPreviewCard(
              url: preview.url,
              color: const Color(0xFF1D4ED8),
              dark: false,
              previewOverride: preview,
              launcher: (uri) async {
                opened = uri;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('example.com'), findsOneWidget);
    expect(find.text('Contoh Artikel'), findsOneWidget);
    expect(find.text('Deskripsi singkat halaman.'), findsOneWidget);

    await tester.tap(find.text('Contoh Artikel'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(opened?.toString(), 'https://example.com/article');
  });
}
