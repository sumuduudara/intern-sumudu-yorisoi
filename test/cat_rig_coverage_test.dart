import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_rig_posture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ui.Image source;
  late CatRigArt art;
  setUpAll(() async {
    final bytes = await rootBundle.load(catRigSourceAsset);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    source = (await codec.getNextFrame()).image;
    codec.dispose();
    art = await CatRigArt.prepare(source);
  });
  tearDownAll(() {
    art.dispose();
    source.dispose();
  });

  test(
    'complete masks retain every originally visible opaque source pixel',
    () async {
      final original = (await source.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final maximum = Uint8List(288 * 240);
      for (final part in [
        art.body,
        art.chest,
        art.head,
        art.tail,
        ...art.legs.values,
      ]) {
        final rgba = (await part.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        for (var i = 0; i < maximum.length; i++) {
          final a = rgba.getUint8(i * 4 + 3);
          if (a > maximum[i]) maximum[i] = a;
        }
      }
      var lost = 0;
      for (var i = 0; i < maximum.length; i++) {
        if (original.getUint8(i * 4 + 3) - maximum[i] > 80) lost++;
      }
      expect(
        lost,
        0,
        reason: 'Previously 506 visible pixels were cut out by the masks.',
      );
    },
  );

  test(
    'limb texture bounds contain their whole alpha mask, including all paws',
    () async {
      for (final leg in CatLeg.values) {
        final rgba = (await art.legs[leg]!.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final alpha = Uint8List(288 * 240);
        for (var i = 0; i < alpha.length; i++) {
          alpha[i] = rgba.getUint8(i * 4 + 3);
        }
        expect(
          _largeComponents(alpha),
          1,
          reason: '$leg must contain one complete connected limb',
        );
        final bounds = catLegSpecs[leg]!.bounds;
        for (var y = 0; y < 240; y++) {
          for (var x = 0; x < 288; x++) {
            if (rgba.getUint8((y * 288 + x) * 4 + 3) > 80) {
              expect(
                bounds.contains(Offset(x.toDouble(), y.toDouble())),
                true,
                reason: '$leg pixel $x,$y must not be cropped by its mesh',
              );
            }
          }
        }
      }
    },
  );

  test('joint skin weights are continuous across knee rows in walking and seated poses', () {
    for (final seated in [0.0, .5, 1.0]) {
      for (final leg in CatLeg.values) {
        final spec = catLegSpecs[leg]!;
        for (final x in [
          spec.bounds.left + 3,
          spec.root.dx,
          spec.bounds.right - 3,
        ]) {
          final before = catSkinPoint(
            leg,
            Offset(spec.root.dx, 220),
            0,
            Offset(x, spec.sourceJoint.dy - .0001),
            seated: seated,
          );
          final after = catSkinPoint(
            leg,
            Offset(spec.root.dx, 220),
            0,
            Offset(x, spec.sourceJoint.dy + .0001),
            seated: seated,
          );
          expect(
            (after - before).distance,
            lessThan(.01),
            reason: '$leg cannot split at its knee seam',
          );
        }
      }
    }
  });

  test('torso and head proportions stay rigid while haunches lower', () {
    const a = Offset(93, 124), b = Offset(143, 161);
    for (var i = 0; i <= 48; i++) {
      final pose = CatRigPosture(i / 48);
      expect(
        (pose.torsoPoint(a) - pose.torsoPoint(b)).distance,
        closeTo((a - b).distance, 1e-9),
      );
      expect(
        (pose.chestPoint(a) - pose.chestPoint(b)).distance,
        closeTo((a - b).distance, 1e-9),
      );
    }
  });

  test('forepaws stay planted and hindpaws move only while lifted during both transitions', () {
    for (final reverse in [false, true]) {
      final previous = <CatLeg, Offset>{};
      for (var i = 0; i <= 100; i++) {
        final t = reverse ? 1 - i / 100 : i / 100;
        final p = CatGroundedRigPainter(
          art: art,
          cycles: .37,
          seconds: 0,
          mouth: MouthState.closed,
          seated: t,
          gaitBlend: 0,
        );
        for (final leg in CatLeg.values) {
          final foot = p.foot(leg), last = previous[leg];
          expect(foot.dy, lessThanOrEqualTo(220.00001));
          if (leg == CatLeg.nearFront || leg == CatLeg.farFront) {
            expect(foot.dy, 220);
          }
          if (last != null && last.dy == 220 && foot.dy == 220) {
            expect(
              foot.dx,
              closeTo(last.dx, 1e-9),
              reason: 'A planted paw must not slide during $leg transition',
            );
          }
          previous[leg] = foot;
        }
      }
    }
  });

  test('all 147 walking/lowering/rising renders stay connected, covered and above the floor', () async {
    for (final sequence in ['walk', 'sit', 'rise']) {
      for (var frame = 0; frame <= 48; frame++) {
        final progress = frame / 48,
            eased = progress * progress * (3 - 2 * progress);
        final sit = sequence == 'sit'
            ? eased
            : sequence == 'rise'
            ? 1 - eased
            : 0.0;
        final recorder = ui.PictureRecorder();
        // Use one recorder for the actual frame; no background can hide holes.
        final actual = Canvas(recorder);
        CatGroundedRigPainter(
          art: art,
          cycles: sequence == 'walk' ? progress : .37,
          seconds: progress * 1.5,
          mouth: MouthState.closed,
          seated: sit,
          walking: sequence == 'walk',
          gaitBlend: sequence == 'walk' ? 1 : 0,
        ).paint(actual, catRigSize);
        final picture = recorder.endRecording(),
            image = await picture.toImage(288, 240);
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final alpha = Uint8List(288 * 240);
        for (var i = 0; i < alpha.length; i++) {
          alpha[i] = rgba.getUint8(i * 4 + 3);
        }
        var below = 0;
        for (var y = 221; y < 240; y++) {
          for (var x = 0; x < 288; x++) {
            if (alpha[y * 288 + x] > 80) below++;
          }
        }
        expect(below, 0, reason: '$sequence/$frame penetrated the floor');
        expect(
          _largeComponents(alpha),
          1,
          reason: '$sequence/$frame has a disconnected body, tail or paw',
        );
        final pose = CatRigPosture(sit);
        for (final original in [
          const Offset(104, 130),
          const Offset(122, 140),
          const Offset(142, 155),
          const Offset(83, 153),
        ]) {
          final point = pose.torsoPoint(original);
          var maximum = 0;
          for (var yy = -1; yy <= 1; yy++) {
            for (var xx = -1; xx <= 1; xx++) {
              final x = point.dx.round() + xx, y = point.dy.round() + yy;
              final value = alpha[y * 288 + x];
              if (value > maximum) maximum = value;
            }
          }
          expect(
            maximum,
            greaterThan(180),
            reason: '$sequence/$frame erased torso at $original',
          );
        }
        picture.dispose();
        image.dispose();
      }
    }
  });
}

int _largeComponents(Uint8List alpha) {
  final seen = Uint8List(alpha.length), queue = Int32List(alpha.length);
  var count = 0;
  for (var start = 0; start < alpha.length; start++) {
    if (seen[start] != 0 || alpha[start] <= 80) continue;
    var head = 0, tail = 1, area = 0;
    queue[0] = start;
    seen[start] = 1;
    while (head < tail) {
      final i = queue[head++], x = i % 288, y = i ~/ 288;
      area++;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx, yy = y + dy;
          if (xx < 0 || xx >= 288 || yy < 0 || yy >= 240) continue;
          final n = yy * 288 + xx;
          if (seen[n] == 0 && alpha[n] > 80) {
            seen[n] = 1;
            queue[tail++] = n;
          }
        }
      }
    }
    if (area > 16) count++;
  }
  return count;
}
