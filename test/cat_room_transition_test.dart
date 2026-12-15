import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';

// Retained choreography is tested only in an explicit, non-app host.
import 'support/experimental_cat_room.dart' show openExperimentalCatRoom;
import 'cat_room_walker_test.dart' show diagnostic, pumpRoomTime;

CatGroundedRigPainter currentRig(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<CatGroundedRigPainter>()
    .single;

Future<void> captureFrame(WidgetTester tester, int frame) async {
  const output = String.fromEnvironment('CAT_TRANSITION_CAPTURE_DIR');
  if (output.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('cat-room-test-capture')),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(output).create(recursive: true);
    await File('$output/frame-${frame.toString().padLeft(4, '0')}.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('Zen Maru Gothic')..addFont(
          rootBundle.load(
            'assets/fonts/zen_maru_gothic/ZenMaruGothic-Regular.ttf',
          ),
        ))
        .load();
  });
  testWidgets(
    'one continuous rig rises, walks, decelerates, stands, lowers and sits without resetting gait',
    (tester) async {
      await openExperimentalCatRoom(tester, reduced: false);
      final original = tester.state(
        find.byType(CatSpeechPortrait, skipOffstage: false),
      );
      final source = currentRig(tester).art.source;
      expect(currentRig(tester).seated, 1);
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      final postures = <PetRoomPosture>[];
      var walked = false, lowered = false, ended = false;
      var previousX = diagnostic<double>(tester, 'roomX');
      var previousCycles = diagnostic<double>(tester, 'roomGaitCycles');
      final previousFeet = <CatLeg, Offset>{};
      var previousPosture = PetRoomPosture.seated;
      for (var frame = 0; frame < 400; frame++) {
        await tester.pump();
        final behavior = diagnostic<PetRoomBehavior>(tester, 'roomBehavior');
        final posture = diagnostic<PetRoomPosture>(tester, 'roomPosture');
        final painter = currentRig(tester),
            x = diagnostic<double>(tester, 'roomX');
        final cycles = diagnostic<double>(tester, 'roomGaitCycles');
        if (postures.isEmpty || postures.last != posture) postures.add(posture);
        walked |= behavior == PetRoomBehavior.walking;
        lowered |= posture == PetRoomPosture.lowering;
        expect(
          (x - previousX).abs(),
          lessThan(.004),
          reason: 'Room movement cannot teleport',
        );
        expect(
          cycles,
          greaterThanOrEqualTo(previousCycles - 1e-10),
          reason: 'Walk phases must not restart at every stop',
        );
        expect(painter.art.source, same(source));
        expect(
          find.byType(CatSpeechPortrait),
          findsNothing,
          reason: 'The front portrait must never crossfade over the side rig',
        );
        expect(
          tester.state(find.byType(CatSpeechPortrait, skipOffstage: false)),
          same(original),
        );
        if (posture == PetRoomPosture.rising ||
            posture == PetRoomPosture.lowering) {
          expect(x, closeTo(previousX, 1e-9));
          if (posture == previousPosture) {
            for (final leg in CatLeg.values) {
              final foot = painter.foot(leg), last = previousFeet[leg];
              if (last != null && last.dy == 220 && foot.dy == 220) {
                expect(
                  foot.dx,
                  closeTo(last.dx, 1e-9),
                  reason: 'Planted $leg may not slide while lowering/rising',
                );
              }
            }
          }
        }
        await captureFrame(tester, frame);
        previousX = x;
        previousCycles = cycles;
        previousPosture = posture;
        for (final leg in CatLeg.values) {
          previousFeet[leg] = painter.foot(leg);
        }
        if (walked && lowered && posture == PetRoomPosture.seated) {
          ended = true;
          for (var hold = 1; hold <= 8; hold++) {
            await pumpRoomTime(tester, const Duration(milliseconds: 50));
            await captureFrame(tester, frame + hold);
          }
          break;
        }
        await pumpRoomTime(tester, const Duration(milliseconds: 50));
      }
      expect(ended, true);
      expect(postures, [
        PetRoomPosture.seated,
        PetRoomPosture.rising,
        PetRoomPosture.standing,
        PetRoomPosture.lowering,
        PetRoomPosture.seated,
      ]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  for (final transition in [PetRoomPosture.rising, PetRoomPosture.lowering]) {
    testWidgets(
      '$transition freezes exactly on pause and resumes without wall-clock catch-up',
      (tester) async {
        await openExperimentalCatRoom(tester, reduced: false);
        await tester.tap(find.byKey(const Key('preview-audio-toggle')));
        await tester.pump();
        for (
          var i = 0;
          i < 500 &&
              diagnostic<PetRoomPosture>(tester, 'roomPosture') != transition;
          i++
        ) {
          await pumpRoomTime(tester, const Duration(milliseconds: 50));
        }
        expect(diagnostic<PetRoomPosture>(tester, 'roomPosture'), transition);
        await pumpRoomTime(tester, const Duration(milliseconds: 500));
        await tester.tap(find.byKey(const Key('preview-audio-toggle')));
        await tester.pump();
        final before = currentRig(tester);
        final progress = before.seated;
        final feet = {for (final l in CatLeg.values) l: before.foot(l)};
        await tester.pump(const Duration(seconds: 15));
        final frozen = currentRig(tester);
        expect(frozen.seated, progress);
        for (final l in CatLeg.values) {
          expect(frozen.foot(l), feet[l]);
        }
        expect(frozen.audible, false);
        await tester.tap(find.byKey(const Key('preview-audio-toggle')));
        await tester.pump();
        await pumpRoomTime(tester, const Duration(milliseconds: 50));
        expect(
          (currentRig(tester).seated - progress).abs(),
          inExclusiveRange(0, .12),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
