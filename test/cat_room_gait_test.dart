import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_gait.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('room speed and physical stride use the same 1.5 second gait cycle', () {
    const unit = 390 * .45 * catRoomVisualScale / catRigHeight;
    expect(
      catWalkSpeed * 390 * catWalkCycleSeconds,
      closeTo(catRigStridePixels * unit, 1e-10),
    );
    expect(catWalkCycleSeconds, 1.5);
    expect(catWalkRamp, inExclusiveRange(0, .5));
  });
  test('original source alpha confirms floor, fixed height and visible contact toe', () async {
    final bytes = await rootBundle.load(catRigSourceAsset);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final pixels = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    var top = image.height, bottom = -1;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (pixels.getUint8((y * image.width + x) * 4 + 3) > 80) {
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
    }
    expect(bottom + 1, catRigAnchor.dy);
    expect(bottom - top + 1, catRigHeight);
    expect(
      pixels.getUint8(
        (catFrontToe.dy.toInt() * image.width + catFrontToe.dx.toInt()) * 4 + 3,
      ),
      greaterThan(80),
    );
    image.dispose();
    codec.dispose();
  });
  test('awake neck gaze moves smoothly up, down, then returns neutral', () {
    expect(catRigGazeAngle(Duration.zero), 0);
    expect(catRigGazeAngle(const Duration(milliseconds: 1100)), lessThan(0));
    expect(catRigGazeAngle(const Duration(milliseconds: 2000)), greaterThan(0));
    expect(
      catRigGazeAngle(const Duration(milliseconds: 3200)),
      closeTo(0, .001),
    );
    expect(
      (catRigGazeAngle(const Duration(milliseconds: 1401)) -
              catRigGazeAngle(const Duration(milliseconds: 1400)))
          .abs(),
      lessThan(.001),
    );
  });
}
