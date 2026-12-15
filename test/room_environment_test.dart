import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/domain/stories/story_draft.dart';
import 'package:yorisoi/presentation/widgets/stories/original_cloud_layers.dart';
import 'package:yorisoi/presentation/widgets/stories/pet_environment_integration.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_garden_life.dart';

void main() {
  test(
    'rigid cloud drift loops smoothly, preserves shape and uses parallax',
    () {
      for (final edge in ['free', 'left', 'right']) {
        final slow = OriginalCloudMotion(24, 1, edge);
        final far = OriginalCloudMotion(11, 3, edge);
        expect(slow.offsetAt(0), closeTo(slow.offsetAt(1), .000001));
        expect(slow.offsetAt(.125), isNot(closeTo(far.offsetAt(.125), .01)));
        for (var frame = 0; frame < 600; frame++) {
          final t = frame / 600;
          final dx = slow.offsetAt(t);
          expect(dx.abs(), lessThanOrEqualTo(24));
          if (edge == 'left') expect(dx, lessThanOrEqualTo(0));
          if (edge == 'right') expect(dx, greaterThanOrEqualTo(0));
          expect((slow.offsetAt(t + 1 / 600) - dx).abs(), lessThan(.26));
        }
      }
    },
  );

  test(
    'three occasional birds flap, stay distant, and never wrap on screen',
    () {
      for (var bird = 0; bird < 3; bird++) {
        expect(gardenBirdAt(bird, 0).opacity, 0);
        expect(gardenBirdAt(bird, 1).opacity, 0);
        if (bird == 0) {
          expect(
            gardenBirdAt(bird, 4 / 60).opacity,
            1,
            reason: 'A visitor should be visible soon after entering the room.',
          );
        }
        final active = <GardenBirdPose>[];
        for (var frame = 0; frame <= 1200; frame++) {
          final a = gardenBirdAt(bird, frame / 1200);
          final b = gardenBirdAt(bird, (frame + 1) / 1200);
          if (a.opacity > .1) {
            active.add(a);
            expect(a.position.dy, inInclusiveRange(.20, .29));
            expect(a.scale, inInclusiveRange(.98, 1.28));
            expect(
              16 * a.scale,
              greaterThan(15),
              reason: 'Distant birds must remain identifiable at 390px width.',
            );
            expect((a.position - b.position).distance, lessThan(.005));
            expect((a.wing - b.wing).abs(), lessThan(.75));
          }
        }
        expect(active.length, greaterThan(200));
        expect(active.any((a) => a.wing > .9), true);
        expect(active.any((a) => a.wing < -.9), true);
        expect(active.first.right, bird != 2);
      }
    },
  );

  for (final room in ['rabbit', 'dog', 'dolphin']) {
    testWidgets(
      '$room original clouds load, reconstruct exactly and have no looping jump',
      (tester) async {
        await tester.runAsync(() async {
          final bytes = await rootBundle.load(
            'assets/images/story_list/${room}_room_background.png',
          );
          final codec = await ui.instantiateImageCodec(
            bytes.buffer.asUint8List(),
          );
          final original = (await codec.getNextFrame()).image;
          codec.dispose();
          final layers = await OriginalCloudLayers.load(room, original);
          try {
            expect(
              layers.clouds.length,
              room == 'dog'
                  ? 4
                  : room == 'rabbit'
                  ? 3
                  : 2,
            );
            expect(layers.foreground != null, room == 'dog');
            final fitScale = 844 / original.height;
            final travelAfterTenSeconds = layers.clouds
                .map((c) => c.motion.offsetAt(10 / 60).abs() * fitScale)
                .reduce((a, b) => a > b ? a : b);
            expect(
              travelAfterTenSeconds,
              greaterThan(17),
              reason: 'Visible movement is required, not only a ticking clock.',
            );
            expect(identical(layers.textureAt(original, 0), original), true);
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.drawImage(layers.background, Offset.zero, Paint());
            layers.paint(
              canvas,
              1,
            ); // Identical cloud placement at either loop endpoint.
            final picture = recorder.endRecording();
            final result = await picture.toImage(
              original.width,
              original.height,
            );
            final actual = (await result.toByteData())!.buffer.asUint8List();
            final expected = (await original.toByteData())!.buffer
                .asUint8List();
            var maxError = 0;
            for (var i = 0; i < actual.length; i++) {
              final error = (actual[i] - expected[i]).abs();
              if (error > maxError) maxError = error;
            }
            expect(
              maxError,
              lessThanOrEqualTo(1),
              reason: 'Original RGB clouds must appear once, with no missing sky seam.',
            );
            result.dispose();
            picture.dispose();
          } finally {
            layers.dispose();
            original.dispose();
          }
        });
      },
    );
  }

  testWidgets(
    'ground contact is stable, Dolphin has no ground shadow, reduced motion and hidden lifecycle freeze',
    (tester) async {
      var reduced = false;
      Widget host(StoryPet pet) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(
            child: PetEnvironmentIntegration(
              pet: pet,
              child: const SizedBox(key: Key('unchanged-pet')),
            ),
          ),
        ),
      );
      PetEnvironmentPainter painter() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<PetEnvironmentPainter>()
          .first;
      for (final pet in [StoryPet.rabbit, StoryPet.dog, StoryPet.dolphin]) {
        await tester.pumpWidget(host(pet));
        await tester.pump();
        final rect = tester.getRect(find.byKey(const Key('unchanged-pet')));
        expect(rect.height, pet == StoryPet.dolphin ? 288 : 240);
        expect(painter().hasGroundShadow, pet != StoryPet.dolphin);
        await tester.pump(const Duration(seconds: 10));
        expect(tester.getRect(find.byKey(const Key('unchanged-pet'))), rect);
        expect(painter().progress, greaterThan(0));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        final frozen = painter().progress;
        await tester.pump(const Duration(seconds: 5));
        expect(painter().progress, frozen);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      reduced = true;
      await tester.pumpWidget(host(StoryPet.rabbit));
      await tester.pump(const Duration(seconds: 30));
      expect(painter().progress, 0);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
