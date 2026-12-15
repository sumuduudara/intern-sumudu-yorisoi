import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';

// Retained choreography is tested only in an explicit, non-app host.
import 'support/experimental_cat_room.dart' show openExperimentalCatRoom;
import 'cat_room_walker_test.dart'
    show diagnostic, pumpRoomTime, finishStep, rigPainter;

Future<void> capture(WidgetTester tester, String name) async {
  const directory = String.fromEnvironment('CAT_ROOM_ACTIVITY_CAPTURE_DIR');
  if (directory.isEmpty) return;
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('cat-room-test-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$name.png').writeAsBytes(data!.buffer.asUint8List());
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
    'floor-only Cat room retains controls, awake narration and a genuinely moving ball',
    (tester) async {
      final audio = await openExperimentalCatRoom(tester, reduced: false);
      final originalPortrait = tester.state(
        find.byType(CatSpeechPortrait, skipOffstage: false),
      );
      expect(find.byKey(const Key('cat-room-walking-sprite')), findsNothing);
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      final seen = <PetRoomBehavior>{};
      var ballMoved = false;
      final originalBall = diagnostic<double>(tester, 'roomYarnX');
      for (var i = 0; i < 45; i++) {
        await finishStep(tester);
        final behavior = diagnostic<PetRoomBehavior>(tester, 'roomBehavior');
        final duration = diagnostic<Duration>(tester, 'roomStepDuration');
        await pumpRoomTime(tester, duration ~/ 2);
        if (seen.add(behavior)) await capture(tester, behavior.name);
        expect(behavior, isNot(PetRoomBehavior.sleeping));
        expect(find.byKey(const Key('cat-room-curl-sprite')), findsNothing);
        expect(behavior, isNot(PetRoomBehavior.jumping));
        expect(find.byKey(const Key('cat-room-jump-sprite')), findsNothing);
        ballMoved |=
            (diagnostic<double>(tester, 'roomYarnX') - originalBall).abs() >
            .01;
        if (seen.containsAll([
              PetRoomBehavior.walking,
              PetRoomBehavior.resting,
              PetRoomBehavior.lookingAround,
              PetRoomBehavior.interacting,
            ]) &&
            ballMoved) {
          break;
        }
      }
      expect(
        seen,
        containsAll([
          PetRoomBehavior.walking,
          PetRoomBehavior.resting,
          PetRoomBehavior.lookingAround,
          PetRoomBehavior.interacting,
        ]),
      );
      expect(ballMoved, true);
      expect(
        tester.state(find.byType(CatSpeechPortrait, skipOffstage: false)),
        same(originalPortrait),
      );
      expect(audio.playing, true);
      expect(find.byKey(const Key('cat-room-ball')), findsOneWidget);
      expect(find.byKey(const Key('cat-room-chair')), findsOneWidget);
      expect(
        find.byKey(const Key('cat-radio-room-background')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cat-room-bed')), findsOneWidget);
      final images = tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName);
      expect(
        images.any(
          (p) =>
              p.contains('ball_visible') ||
              p.contains('/tail/tail_') ||
              p.contains('/yarn/yarn_'),
        ),
        false,
      );
      final x = diagnostic<double>(tester, 'roomX');
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 20));
      expect(diagnostic<bool>(tester, 'roomActive'), false);
      expect(diagnostic<double>(tester, 'roomX'), x);
      expect(
        find.byType(CatSpeechPortrait, skipOffstage: false),
        findsOneWidget,
      );
      expect(
        tester.state(find.byType(CatSpeechPortrait, skipOffstage: false)),
        same(originalPortrait),
      );
      audio.processingState = ProcessingState.completed;
      audio.states.add(PlayerState(true, ProcessingState.completed));
      await tester.pump();
      expect(diagnostic<bool>(tester, 'roomActive'), false);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(audio.calls.last, 'dispose');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'both walking directions keep grounded size; optional visual sequence',
    (tester) async {
      await openExperimentalCatRoom(tester, reduced: false);
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      final captured = <bool>{};
      for (var step = 0; step < 40 && captured.length < 2; step++) {
        await finishStep(tester);
        if (diagnostic<PetRoomBehavior>(tester, 'roomBehavior') !=
                PetRoomBehavior.walking ||
            diagnostic<Duration>(tester, 'roomStepDuration') <
                const Duration(seconds: 2)) {
          continue;
        }
        final right = diagnostic<bool>(tester, 'roomFacingRight');
        if (!captured.add(right)) continue;
        final start = diagnostic<double>(tester, 'roomX');
        for (var frame = 0; frame < 16; frame++) {
          await capture(
            tester,
            'walk-${right ? 'right' : 'left'}-${frame.toString().padLeft(2, '0')}',
          );
          await pumpRoomTime(tester, const Duration(milliseconds: 100));
        }
        final end = diagnostic<double>(tester, 'roomX');
        expect(right ? end > start : end < start, true);
        expect(find.byKey(const Key('cat-room-jump-sprite')), findsNothing);
      }
      expect(captured, {true, false});
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'awake gaze poses look around, upward and downward without moving feet',
    (tester) async {
      await openExperimentalCatRoom(tester, reduced: false);
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      for (var step = 0; step < 10; step++) {
        await finishStep(tester);
        if (diagnostic<PetRoomBehavior>(tester, 'roomBehavior') ==
            PetRoomBehavior.lookingAround) {
          break;
        }
      }
      expect(
        diagnostic<PetRoomBehavior>(tester, 'roomBehavior'),
        PetRoomBehavior.lookingAround,
      );
      final x = diagnostic<double>(tester, 'roomX');
      final y = diagnostic<double>(tester, 'roomFloorY');
      const key = Key('cat-room-looking-sprite');
      expect(rigPainter(tester, key: key).headAngle, closeTo(0, .001));
      await capture(tester, 'gaze-around');
      await pumpRoomTime(tester, const Duration(milliseconds: 1100));
      expect(rigPainter(tester, key: key).headAngle, lessThan(0));
      await capture(tester, 'gaze-up');
      await pumpRoomTime(tester, const Duration(milliseconds: 900));
      expect(rigPainter(tester, key: key).headAngle, greaterThan(0));
      await capture(tester, 'gaze-down');
      expect(diagnostic<double>(tester, 'roomX'), closeTo(x, 1e-10));
      expect(diagnostic<double>(tester, 'roomFloorY'), closeTo(y, 1e-10));
      expect(find.byKey(const Key('cat-room-curl-sprite')), findsNothing);
      expect(find.byKey(const Key('cat-room-jump-sprite')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visible paw touches the ball at the exact physics start then follows it',
    (tester) async {
      final audio = await openExperimentalCatRoom(tester, reduced: false);
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      for (var step = 0; step < 30; step++) {
        await finishStep(tester);
        if (diagnostic<PetRoomBehavior>(tester, 'roomBehavior') ==
            PetRoomBehavior.interacting) {
          break;
        }
      }
      expect(
        diagnostic<PetRoomBehavior>(tester, 'roomBehavior'),
        PetRoomBehavior.interacting,
      );
      const pawKey = Key('cat-room-yarn-sprite');
      final start = diagnostic<double>(tester, 'roomYarnX');
      for (final ms in [
        0,
        650,
        950,
        1100,
        1350,
        1550,
        1600,
        1700,
        2000,
        2450,
        3400,
      ]) {
        final elapsed = diagnostic<Duration>(tester, 'roomElapsed');
        await pumpRoomTime(tester, Duration(milliseconds: ms) - elapsed);
        await capture(tester, 'paw-${ms.toString().padLeft(4, '0')}');
        if (ms <= catYarnContact.inMilliseconds) {
          expect(
            diagnostic<double>(tester, 'roomYarnX'),
            closeTo(start, 1e-10),
          );
        }
        if (ms >= 1550 && ms < 1700) {
          final painter = rigPainter(tester, key: pawKey);
          final box = tester.renderObject<RenderBox>(find.byKey(pawKey));
          final unit = box.size.width / 288;
          final toe = box.localToGlobal(painter.pawTip * unit);
          final ballFinder = find.byKey(const Key('cat-room-ball'));
          final ballCenter = tester.getCenter(ballFinder);
          final ballRadius = tester.getSize(ballFinder).width / 2;
          final right = diagnostic<bool>(tester, 'roomFacingRight');
          expect(
            toe.dx,
            closeTo(
              right ? ballCenter.dx - ballRadius : ballCenter.dx + ballRadius,
              .01,
            ),
          );
          expect(toe.dy, closeTo(ballCenter.dy, .01));
        }
        if (ms == 1600) {
          expect(
            diagnostic<double>(tester, 'roomYarnX'),
            isNot(closeTo(start, 1e-5)),
          );
        }
        if (ms == 950) {
          expect(
            rigPainter(tester, key: pawKey).foot(CatLeg.nearFront).dy,
            lessThan(215),
          );
        }
      }
      await tester.tap(find.byKey(const Key('preview-audio-toggle')));
      await tester.pump();
      final ball = diagnostic<double>(tester, 'roomYarnX');
      await tester.pump(const Duration(seconds: 10));
      expect(diagnostic<double>(tester, 'roomYarnX'), ball);
      expect(audio.playing, false);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('active Cat room stays usable on a narrow viewport', (
    tester,
  ) async {
    final audio = await openExperimentalCatRoom(
      tester,
      reduced: false,
      size: const Size(320, 640),
      textScale: 2,
    );
    await tester.ensureVisible(find.byKey(const Key('preview-audio-toggle')));
    await tester.tap(find.byKey(const Key('preview-audio-toggle')));
    await tester.pump();
    await finishStep(tester);
    await pumpRoomTime(tester, const Duration(seconds: 1));
    expect(diagnostic<bool>(tester, 'roomActive'), true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(audio.calls.last, 'dispose');
  });
}
