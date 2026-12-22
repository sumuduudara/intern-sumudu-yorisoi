import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_original_body.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_radio_layers.dart';

void main() {
  test('original face/torso stay fixed and fins/tail remain connected through the cycle', () {
    for (var step = 0; step <= 24; step++) {
      final time = step / 4;
      for (final p in [
        const Offset(190, 150),
        const Offset(332, 134),
        const Offset(280, 207),
        const Offset(210, 279),
        const Offset(200, 340),
        const Offset(200, 420),
      ]) {
        expect(DolphinOriginalBodyPainter.pointAt(p, time), p);
      }
      for (var y = 280; y < 660; y += 10) {
        for (var x = 0; x < 380; x += 10) {
          final p = Offset(x.toDouble(), y.toDouble());
          final a = DolphinOriginalBodyPainter.pointAt(p, time);
          final b =
              DolphinOriginalBodyPainter.pointAt(
                p + const Offset(10, 0),
                time,
              ) -
              a;
          final c =
              DolphinOriginalBodyPainter.pointAt(
                p + const Offset(0, 10),
                time,
              ) -
              a;
          expect(
            b.dx * c.dy - b.dy * c.dx,
            greaterThan(0),
            reason: 'No inverted/erased limb mesh.',
          );
        }
      }
    }
    for (final p in [
      const Offset(10, 350),
      const Offset(338, 354),
      const Offset(180, 620),
    ]) {
      expect(
        (DolphinOriginalBodyPainter.pointAt(p, 1.5) - p).distance,
        greaterThan(2),
      );
      expect(
        (DolphinOriginalBodyPainter.pointAt(p, 6) - p).distance,
        lessThan(.00001),
      );
      expect(
        (DolphinOriginalBodyPainter.pointAt(p, 1.51) -
                DolphinOriginalBodyPainter.pointAt(p, 1.5))
            .distance,
        lessThan(.1),
      );
    }
  });

  testWidgets(
    'same original pixels join at the scarf without alpha gaps or a different body',
    (tester) async {
      await tester.runAsync(() async {
        final bytes = await rootBundle.load(dolphinRadioBaseAsset);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final source = (await codec.getNextFrame()).image;
        codec.dispose();
        try {
          expect(source.width, 381);
          expect(source.height, 660);
          final original = (await source.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          for (final time in [0.0, 1.5, 3.0, 4.5, 6.0]) {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.save();
            canvas.clipRect(
              const Rect.fromLTWH(0, 0, 381, 280),
              doAntiAlias: false,
            );
            canvas.drawImage(source, Offset.zero, Paint());
            canvas.restore();
            DolphinOriginalBodyPainter(
              source,
              time,
            ).paint(canvas, const Size(381, 660));
            final picture = recorder.endRecording();
            final image = await picture.toImage(381, 660);
            final painted = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            var maxDifference = 0, checked = 0;
            for (var y = 268; y < 304; y++) {
              for (var x = 150; x < 260; x++) {
                final i = (y * 381 + x) * 4;
                if (original[i + 3] < 250) continue;
                checked++;
                for (var channel = 0; channel < 4; channel++) {
                  maxDifference = math.max(
                    maxDifference,
                    (original[i + channel] - painted[i + channel]).abs(),
                  );
                }
              }
            }
            expect(checked, greaterThan(1000));
            expect(
              maxDifference,
              lessThanOrEqualTo(2),
              reason: 'The identical source neck must not have a visible seam.',
            );
            image.dispose();
            picture.dispose();
          }
        } finally {
          source.dispose();
        }
      });
    },
  );
}
