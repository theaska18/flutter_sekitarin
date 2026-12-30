import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/widgets/fluent/app_dialogs.dart';
import 'package:sekitar_app/ui/widgets/fluent/app_messenger.dart';
import 'package:sekitar_app/ui/widgets/fluent/app_scaffold.dart';

void main() {
  testWidgets('AppScaffold renders title and body', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: AppScaffold(
          appBar: const AppBar(title: Text('Judul')),
          body: const Center(child: Text('Isi')),
        ),
      ),
    );
    expect(find.text('Judul'), findsOneWidget);
    expect(find.text('Isi'), findsOneWidget);
  });

  testWidgets('showAppDialog returns a value', (tester) async {
    int? result = 0;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async {
                result = await showAppDialog<int>(
                  context: context,
                  builder: (dialogContext) => AppDialog(
                    title: const Text('Konfirmasi'),
                    content: const Text('Yakin?'),
                    actions: [
                      Button(
                        onPressed: () => Navigator.pop(dialogContext, 7),
                        child: const Text('Ya'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Yakin?'), findsOneWidget);
    await tester.tap(find.text('Ya'));
    await tester.pumpAndSettle();
    expect(result, 7);
  });

  testWidgets('showAppSheet renders content and closes', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (sheetContext) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Sheet Fluent'),
                ),
              ),
              child: const Text('Sheet'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Sheet Fluent'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Sheet Fluent'), findsNothing);
  });

  testWidgets('showAppToast inserts an InfoBar', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showAppToast(context, 'Tersimpan'),
              child: const Text('Toast'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Toast'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tersimpan'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('AppBar auto-adds a back button on pushed routes', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                FluentPageRoute<void>(
                  builder: (_) => const AppScaffold(
                    appBar: AppBar(title: Text('Halaman kedua')),
                    body: SizedBox.shrink(),
                  ),
                ),
              ),
              child: const Text('Buka halaman'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka halaman'));
    await tester.pumpAndSettle();
    expect(find.byIcon(FluentIcons.back), findsOneWidget);
    await tester.tap(find.byIcon(FluentIcons.back));
    await tester.pumpAndSettle();
    expect(find.text('Buka halaman'), findsOneWidget);
  });
}
