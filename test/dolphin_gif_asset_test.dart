import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_gif_body.dart';

// Decode the original animated source in its own asset-test isolate, separately
// from ticker/player lifecycle tests. Runtime uses the extracted PNG frames.
void main() {
  testWidgets(
    '12 extracted frames preserve actual GIF pixels, alpha and 180ms timing',
    (tester) async {
      await tester.runAsync(() async {
        final frames = await DolphinGifFrames.load();
        final bytes = await rootBundle.load(
          'assets/images/story_list/dolphin_animation/sprite_animation.gif',
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        try {
          expect(codec.frameCount, 12);
          expect(frames.cycleMs, 2160);
          for (var i = 0; i < 12; i++) {
            final original = await codec.getNextFrame();
            expect(original.duration.inMilliseconds, frames.durations[i]);
            final a = (await original.image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            final b = (await frames.images[i].toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            var differences = 0;
            for (var p = 0; p < a.length; p += 4) {
              if (a[p + 3] != b[p + 3]) differences++;
              if (a[p + 3] > 0 &&
                  (a[p] != b[p] ||
                      a[p + 1] != b[p + 1] ||
                      a[p + 2] != b[p + 2])) {
                differences++;
              }
            }
            expect(
              differences,
              0,
              reason: 'Frame $i must match the supplied GIF.',
            );
            original.image.dispose();
          }
          expect(frames.indexAt(const Duration(milliseconds: 179)), 0);
          expect(frames.indexAt(const Duration(milliseconds: 180)), 1);
          expect(frames.indexAt(const Duration(milliseconds: 2159)), 11);
          expect(frames.indexAt(const Duration(milliseconds: 2160)), 0);
        } finally {
          codec.dispose();
          frames.dispose();
        }
      });
    },
  );
  testWidgets('GIF body never paints over the approved mouth or eyes', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final frames = await DolphinGifFrames.load();
      final metadata = jsonDecode(
        await rootBundle.loadString(dolphinGifManifestAsset),
      ) as Map;
      try {
        for (var i = 0; i < 12; i++) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..translate(40, 40);
          DolphinGifBodyPainter(frames, i).paint(canvas, const Size(381, 660));
          final picture = recorder.endRecording();
          final image = await picture.toImage(461, 740);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          var painted = 0, facePixels = 0;
          final row = (metadata['frames'] as List)[i] as Map;
          final probe = row['tailProbe'] as List;
          final expected =
              const Offset(40, 40) +
              const Offset(250, 290) +
              (Offset(
                        (probe[0] as num).toDouble(),
                        (probe[1] as num).toDouble(),
                      ) -
                      frames.anchors[i]) *
                  1.84;
          final alpha =
              bytes[(expected.dy.round() * 461 + expected.dx.round()) * 4 + 3];
          expect(
            alpha,
            greaterThan(0),
            reason: 'Complete source tail tip in frame $i must not be cropped.',
          );
          for (var y = 0; y < 740; y++) {
            for (var x = 0; x < 461; x++) {
              final alpha = bytes[(y * 461 + x) * 4 + 3];
              if (alpha > 0) {
                painted++;
                if (y < 310) facePixels++;
              }
            }
          }
          expect(facePixels, 0);
          expect(painted, greaterThan(10000));
          image.dispose();
          picture.dispose();
        }
      } finally {
        frames.dispose();
      }
    });
  });
}
