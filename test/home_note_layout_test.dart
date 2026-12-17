import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/widgets/home/feeling_input_view.dart';

void main() {
  setUpAll(() async {
    // Ahem does not reproduce the bundled Japanese font's wrapping.
    for (final entry in {
      'Yomogi': 'yomogi/Yomogi-Regular.ttf',
      'Zen Maru Gothic': 'zen_maru_gothic/ZenMaruGothic-Regular.ttf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load('assets/fonts/${entry.value}'))).load();
    }
  });

  for (final width in [390.0, 320.0]) {
    testWidgets('note stays clear of pet artwork at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeelingInputView(
              controller: controller,
              focusNode: focus,
              displayName: null,
              onSubmit: () {},
              onMicrophone: () {},
              onSettings: () {},
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final note = find.text('話してもいいよ。\n話さなくても\nいいよ。');
      final paragraph = tester.renderObject<RenderParagraph>(note);
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 150);
      final lines = painter.computeLineMetrics();
      expect(lines, hasLength(3));
      // The lower lines must remain within the clear area left of x140.
      // The rotated first line is above the cat's opaque silhouette.
      expect(lines[1].width, lessThan(110));
      expect(lines[2].width, lessThan(110));
      expect(painter.height, lessThan(338 - 236.32));
      painter.dispose();
      expect(tester.widget<Text>(note).style!.fontFamily, 'Yomogi');
      expect(tester.widget<Text>(note).style!.fontSize, 15);
      expect(find.byKey(const Key('feeling-input-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
