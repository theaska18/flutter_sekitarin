import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/widgets/floating_filter_bar.dart';

void main() {
  testWidgets('fitWidth filter bar hugs labels and keeps 44dp targets', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FloatingFilterBar(
              items: const {
                'all': 'Semua',
                'nearby': 'Sekitar',
                'contact': 'Kontak',
              },
              selected: 'all',
              fitWidth: true,
              onChanged: (value) => changed = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final barSize = tester.getSize(find.byType(FloatingFilterBar));
    expect(barSize.width, lessThan(320));
    expect(barSize.height, lessThanOrEqualTo(50));
    final itemRect = tester.getRect(find.byType(InkWell).first);
    expect(itemRect.height, greaterThanOrEqualTo(44));
    final textRect = tester.getRect(find.text('Semua'));
    expect(
      (textRect.center.dy - itemRect.center.dy).abs(),
      lessThanOrEqualTo(1.0),
    );
    await tester.tap(find.text('Kontak'));
    expect(changed, 'contact');
  });
}
