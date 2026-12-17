import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'each stance paw stays at the same world point while the body moves',
    () {
      for (final leg in CatLeg.values) {
        final phase = catLegSpecs[leg]!.phase;
        final base = phase;
        double world(double p) =>
            (base + p) * catRigStridePixels + catGroundedFoot(leg, base + p).dx;
        expect(world(.1), closeTo(world(.2), 1e-9));
        expect(world(.2), closeTo(world(.5), 1e-9));
        expect(catGroundedFoot(leg, base + .2).dy, 220);
        expect(catGroundedFoot(leg, base + .85).dy, lessThan(220));
      }
    },
  );
  test('lateral walk lands left hind, left front, right hind, right front in order', () {
    final landed = <CatLeg>[];
    for (var i = 1; i <= 400; i++) {
      for (final leg in CatLeg.values) {
        final previous = catGroundedFoot(leg, (i - 1) / 400).dy;
        final current = catGroundedFoot(leg, i / 400).dy;
        if (previous < 219.999 && current == 220) landed.add(leg);
      }
    }
    // Cycle starts immediately after left-hind contact and returns to it.
    expect(landed, [
      CatLeg.nearFront,
      CatLeg.farHind,
      CatLeg.farFront,
      CatLeg.nearHind,
    ]);
  });
  test('four footfalls are staggered with at least two supporting feet', () {
    for (var i = 0; i < 100; i++) {
      final grounded = CatLeg.values
          .where((leg) => catGroundedFoot(leg, i / 100).dy == 220)
          .length;
      expect(grounded, greaterThanOrEqualTo(2));
    }
  });
  test(
    'paw lift, reach, contact, follow and release share one contact instant',
    () {
      const edge = Offset(230, 200);
      expect(
        catYarnPaw(const Duration(milliseconds: 600), edge),
        const Offset(171, 220),
      );
      expect(
        catYarnPaw(const Duration(milliseconds: 1000), edge).dy,
        lessThan(220),
      );
      expect(catYarnPaw(catYarnContact, edge), edge);
      expect(
        catYarnPaw(
          const Duration(milliseconds: 1700),
          edge + const Offset(6, 0),
        ),
        edge + const Offset(6, 0),
      );
      expect(
        catYarnPaw(const Duration(milliseconds: 2600), edge),
        const Offset(171, 220),
      );
    },
  );
  test('skinned original toe reaches the ball surface over all gentle reach angles', () {
    for (final edge in [
      const Offset(215, 200),
      const Offset(240, 203),
      const Offset(265, 202),
    ]) {
      for (final bob in [-.35, 0.0, .35]) {
        final sole = catContactSole(edge, bob);
        final actual = catSkinPoint(CatLeg.nearFront, sole, bob, catFrontToe);
        expect((actual - edge).distance, lessThan(.002));
      }
    }
  });
  test('original source pixels form a fixed body with independently skinned limbs', () async {
    final bytes = await rootBundle.load(catRigSourceAsset);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final source = (await codec.getNextFrame()).image;
    final art = await CatRigArt.prepare(source);
    expect(art.legs.length, 4);
    const output = String.fromEnvironment('CAT_RIG_CAPTURE_DIR');
    if (output.isNotEmpty) {
      await Directory(output).create(recursive: true);
      for (final entry in {
        'source': source,
        'body': art.body,
        'chest': art.chest,
        'head': art.head,
        'tail': art.tail,
        for (final leg in CatLeg.values) leg.name: art.legs[leg]!,
      }.entries) {
        final bytes = await entry.value.toByteData(
          format: ui.ImageByteFormat.png,
        );
        await File('$output/mask-${entry.key}.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      }
      for (var i = 0; i < 16; i++) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(const Color(0xFFF9EEE6), BlendMode.src);
        canvas.scale(2);
        CatGroundedRigPainter(
          art: art,
          cycles: i / 16,
          seconds: i / 16 * 1.5,
          mouth: MouthState.closed,
          walking: true,
          audible: true,
        ).paint(canvas, catRigSize);
        final pic = recorder.endRecording();
        final image = await pic.toImage(576, 480);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$output/rig-${i.toString().padLeft(2, '0')}.png')
            .writeAsBytes(data!.buffer.asUint8List());
        pic.dispose();
        image.dispose();
      }
    }
    if (output.isNotEmpty) {
      for (final sequence in ['walk', 'sit', 'rise']) {
        for (var i = 0; i <= 48; i++) {
          final p = i / 48, eased = p * p * (3 - 2 * p);
          final seated = sequence == 'sit'
              ? eased
              : sequence == 'rise'
              ? 1 - eased
              : 0.0;
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          CatGroundedRigPainter(
            art: art,
            cycles: sequence == 'walk' ? p : .37,
            seconds: p * 1.5,
            mouth: MouthState.closed,
            walking: sequence == 'walk',
            gaitBlend: sequence == 'walk' ? 1 : 0,
            seated: seated,
            audible: true,
          ).paint(canvas, catRigSize);
          final picture = recorder.endRecording();
          final image = await picture.toImage(288, 240);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$output/$sequence-${i.toString().padLeft(2, '0')}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          picture.dispose();
          image.dispose();
        }
      }
    }
    // Original source is never overwritten and the same head/body textures are
    // reused through every leg phase. Each resource has explicit ownership.
    expect(art.source, same(source));
    art.dispose();
    source.dispose();
    codec.dispose();
  });
}
