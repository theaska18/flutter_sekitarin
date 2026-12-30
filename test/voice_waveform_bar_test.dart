import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/chat/voice_waveform_bar.dart';

void main() {
  testWidgets('waveform paints bars and reports seek fraction', (tester) async {
    double? seeked;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: Center(
            child: VoiceWaveformBar(
              values: const [0.2, 0.5, 0.8, 0.4, 0.9, 0.1],
              activeColor: const Color(0xFF1D4ED8),
              inactiveColor: const Color(0x441D4ED8),
              progress: 0.4,
              showPlayhead: true,
              width: 160,
              height: 32,
              onSeek: (value) => seeked = value,
            ),
          ),
        ),
      ),
    );
    final customPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(VoiceWaveformBar),
        matching: find.byType(CustomPaint),
      ),
    );
    final painter = customPaint.painter! as VoiceWaveformPainter;
    expect(painter.values.length, 6);
    expect(painter.progress, 0.4);
    expect(painter.showPlayhead, isTrue);

    final box = tester.getRect(find.byType(VoiceWaveformBar));
    await tester.tapAt(Offset(box.left + box.width * 0.75, box.center.dy));
    expect(seeked, closeTo(0.75, 0.01));
  });
}
