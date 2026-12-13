import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_walker.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_design.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';
import 'package:yorisoi/presentation/controllers/pet_room_behavior_controller.dart';

const _portraitKey = Key('approved-speaking-cat');
const _spriteKey = Key('cat-room-walking-sprite');

Widget host(
  Stream<PlayerState> states, {
  bool reduced = false,
  bool tickers = true,
  bool enabled = true,
  bool playing = true,
  Widget? portrait,
  SpeechEnvelope? envelope,
  Stream<Duration>? positions,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: TickerMode(
      enabled: tickers,
      child: Center(
        child: SizedBox(
          width: 390,
          height: 390 / catSceneAspect,
          child: CatRoomWalker(
            enabled: enabled,
            envelope: envelope,
            positions: positions,
            initialPlayerState: PlayerState(playing, ProcessingState.ready),
            playerStates: states,
            portrait: portrait ?? const SizedBox(key: _portraitKey),
          ),
        ),
      ),
    ),
  ),
);

Future<StreamController<PlayerState>> openWalker(
  WidgetTester tester, {
  bool reduced = false,
  bool enabled = true,
  bool playing = true,
}) async {
  final states = StreamController<PlayerState>.broadcast(sync: true);
  addTearDown(states.close);
  await tester.pumpWidget(
    host(states.stream, reduced: reduced, enabled: enabled, playing: playing),
  );
  final context = tester.element(find.byType(CatRoomWalker));
  await tester.runAsync(() async {
    for (final asset in catRoomActivityAssets) {
      await precacheImage(AssetImage(asset), context);
    }
  });
  if (!reduced && enabled) {
    for (
      var i = 0;
      i < 100 && !diagnostic<bool>(tester, 'roomAssetsReady');
      i++
    ) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    expect(diagnostic<bool>(tester, 'roomAssetsReady'), true);
  }
  await tester.pump();
  return states;
}

T diagnostic<T extends Object>(WidgetTester tester, String name) {
  final properties = DiagnosticPropertiesBuilder();
  tester.state(find.byType(CatRoomWalker)).debugFillProperties(properties);
  return (properties.properties.firstWhere(
    (p) => p.name == name,
  ) as DiagnosticsProperty<T>).value!;
}

Future<void> pumpRoomTime(WidgetTester tester, Duration duration) async {
  // Real frames, not a wall-clock jump; runtime caps missed frames to 100 ms.
  var remaining = duration;
  while (remaining > Duration.zero) {
    final step = remaining > const Duration(milliseconds: 100)
        ? const Duration(milliseconds: 100)
        : remaining;
    await tester.pump(step);
    remaining -= step;
  }
}

Future<void> finishStep(WidgetTester tester) => pumpRoomTime(
  tester,
  diagnostic<Duration>(tester, 'roomStepDuration') -
      diagnostic<Duration>(tester, 'roomElapsed'),
);

Future<void> startWalking(WidgetTester tester) async {
  await pumpRoomTime(tester, catWalkingInitialRest);
  for (
    var i = 0;
    i < 4 &&
        diagnostic<PetRoomBehavior>(tester, 'roomBehavior') !=
            PetRoomBehavior.walking;
    i++
  ) {
    await finishStep(tester);
  }
}

CatGroundedRigPainter rigPainter(WidgetTester tester, {Key key = _spriteKey}) =>
    tester.widget<CustomPaint>(find.byKey(key)).painter!
        as CatGroundedRigPainter;
String walkingAsset(WidgetTester tester) {
  rigPainter(tester);
  return catRigSourceAsset;
}

Future<void> closeWalker(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  expect(tester.takeException(), isNull);
}

void main() {
  test('compatible sprites and separate room props are registered', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(catRoomActivityAssets.length, greaterThan(5));
    for (final asset in catRoomActivityAssets) {
      expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(1000));
      expect(asset, isNot(contains('/ball_visible_')));
      expect(asset, isNot(contains('/tail/')));
      expect(asset, isNot(contains('/sleeping/')));
      expect(asset, isNot(contains('jump_')));
    }
  });

  testWidgets(
    'walking follows ground distance with fixed visual height and grounded paws',
    (tester) async {
      await openWalker(tester);
      expect(find.byKey(_portraitKey, skipOffstage: false), findsOneWidget);
      await startWalking(tester);
      expect(walkingAsset(tester), catWalkingAsset(true, 0));
      final initial = tester.getRect(find.byKey(_spriteKey));
      final originalSource = rigPainter(tester).art.source;
      await pumpRoomTime(tester, const Duration(milliseconds: 250));
      final after = tester.getRect(find.byKey(_spriteKey));
      expect(after.left, greaterThan(initial.left));
      expect(after.width, closeTo(initial.width, .00001));
      expect(after.height, closeTo(initial.height, .00001));
      expect(rigPainter(tester).art.source, same(originalSource));
      for (var i = 0; i < 8; i++) {
        final painter = rigPainter(tester);
        final rect = tester.getRect(find.byKey(_spriteKey));
        final unit = rect.height / 240;
        for (final leg in CatLeg.values) {
          final foot = painter.foot(leg);
          if (foot.dy == 220) {
            expect(
              rect.top + foot.dy * unit,
              closeTo(
                tester.getTopLeft(find.byType(CatRoomWalker)).dy +
                    390 / catSceneAspect * catFloorY,
                .001,
              ),
            );
          }
        }
        expect(catRigHeight * unit, closeTo(390 * .45 * .75, .001));
        await pumpRoomTime(tester, const Duration(milliseconds: 70));
      }
      expect(find.byKey(_portraitKey), findsNothing);
      expect(find.byKey(_portraitKey, skipOffstage: false), findsOneWidget);
      await closeWalker(tester);
    },
  );

  testWidgets('idle/paused audio never starts choreography', (tester) async {
    final states = await openWalker(tester, playing: false);
    await tester.pump(const Duration(seconds: 30));
    expect(diagnostic<bool>(tester, 'roomActive'), false);
    expect(find.byKey(_spriteKey), findsNothing);
    states.add(PlayerState(true, ProcessingState.ready));
    await tester.pump();
    await startWalking(tester);
    expect(find.byKey(_spriteKey), findsOneWidget);
    await closeWalker(tester);
  });

  for (final state in [
    PlayerState(false, ProcessingState.ready),
    PlayerState(true, ProcessingState.buffering),
    PlayerState(false, ProcessingState.loading),
    PlayerState(true, ProcessingState.completed),
    PlayerState(false, ProcessingState.idle),
  ]) {
    testWidgets(
      '$state stops movement at the exact position; resume has no catch-up',
      (tester) async {
        final states = await openWalker(tester);
        await startWalking(tester);
        await pumpRoomTime(tester, const Duration(milliseconds: 600));
        final x = diagnostic<double>(tester, 'roomX');
        final y = diagnostic<double>(tester, 'roomFloorY');
        final elapsed = diagnostic<Duration>(tester, 'roomElapsed');
        states.add(state);
        await tester.pump();
        expect(find.byKey(_spriteKey), findsOneWidget);
        await tester.pump(const Duration(minutes: 1));
        expect(diagnostic<double>(tester, 'roomX'), x);
        expect(diagnostic<double>(tester, 'roomFloorY'), y);
        expect(diagnostic<Duration>(tester, 'roomElapsed'), elapsed);
        expect(diagnostic<bool>(tester, 'roomClockActive'), false);
        states.add(PlayerState(true, ProcessingState.ready));
        await tester.pump();
        expect(diagnostic<double>(tester, 'roomX'), x);
        await pumpRoomTime(tester, const Duration(milliseconds: 100));
        expect(diagnostic<double>(tester, 'roomX'), greaterThan(x));
        await closeWalker(tester);
      },
    );
  }

  testWidgets(
    'reduced motion, disabled preview and TickerMode stop room clock',
    (tester) async {
      final states = await openWalker(tester, reduced: true);
      await tester.pump(const Duration(seconds: 30));
      expect(diagnostic<bool>(tester, 'roomActive'), false);
      await tester.pumpWidget(host(states.stream, enabled: false));
      expect(diagnostic<bool>(tester, 'roomActive'), false);
      await tester.pumpWidget(host(states.stream));
      await tester.pump();
      await startWalking(tester);
      await tester.pumpWidget(host(states.stream, tickers: false));
      final x = diagnostic<double>(tester, 'roomX');
      await tester.pump(const Duration(seconds: 30));
      expect(diagnostic<bool>(tester, 'roomClockActive'), false);
      expect(diagnostic<double>(tester, 'roomX'), x);
      await closeWalker(tester);
      expect(states.hasListener, false);
    },
  );

  for (final lifecycle in [
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    testWidgets(
      '$lifecycle freezes movement; foreground resumes without skipped steps',
      (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        await openWalker(tester);
        await startWalking(tester);
        await pumpRoomTime(tester, const Duration(milliseconds: 500));
        final x = diagnostic<double>(tester, 'roomX');
        tester.binding.handleAppLifecycleStateChanged(lifecycle);
        await tester.pump(const Duration(minutes: 1));
        expect(diagnostic<bool>(tester, 'roomClockActive'), false);
        expect(diagnostic<double>(tester, 'roomX'), x);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(diagnostic<double>(tester, 'roomX'), x);
        await pumpRoomTime(tester, const Duration(milliseconds: 100));
        expect(diagnostic<double>(tester, 'roomX'), greaterThan(x));
        await closeWalker(tester);
      },
    );
  }

  testWidgets('a delayed frame cannot teleport across the room', (
    tester,
  ) async {
    await openWalker(tester);
    await startWalking(tester);
    final elapsed = diagnostic<Duration>(tester, 'roomElapsed');
    await tester.pump(const Duration(seconds: 30));
    expect(
      diagnostic<Duration>(tester, 'roomElapsed') - elapsed,
      const Duration(milliseconds: 100),
    );
    expect(find.byKey(_spriteKey), findsOneWidget);
    await closeWalker(tester);
  });
  testWidgets(
    'approved mouth sync resumes after walking with the same mounted portrait',
    (tester) async {
      final states = await openWalker(tester);
      final positions = StreamController<Duration>.broadcast(sync: true);
      addTearDown(positions.close);
      await tester.pumpWidget(
        host(
          states.stream,
          envelope: SpeechEnvelope(40, 60000, List.filled(1500, .9)),
          portrait: CatSpeechPortrait(
            envelope: SpeechEnvelope(40, 60000, List.filled(1500, .9)),
            positions: positions.stream,
            states: states.stream,
          ),
        ),
      );
      await tester.pump();
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(seconds: 1));
      await tester.pump();
      final portraitState = tester.state(
        find.byType(CatSpeechPortrait, skipOffstage: false),
      );
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.open);
      await startWalking(tester);
      expect(find.byKey(_spriteKey), findsOneWidget);
      expect(
        find.byType(CatSpeechPortrait, skipOffstage: false),
        findsOneWidget,
      );
      await finishStep(tester);
      positions.add(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 1));
      expect(
        tester.state(find.byType(CatSpeechPortrait, skipOffstage: false)),
        same(portraitState),
      );
      final standing = rigPainter(
        tester,
        key: const Key('cat-room-standing-sprite'),
      );
      expect(standing.mouth, MouthState.open);
      states.add(PlayerState(false, ProcessingState.ready));
      await tester.pump();
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.closed);
      expect(diagnostic<bool>(tester, 'roomActive'), false);
      await closeWalker(tester);
    },
  );
  testWidgets(
    'walking and playing mouth states follow audio, not whole-body frame swaps',
    (tester) async {
      final states = await openWalker(tester);
      final positions = StreamController<Duration>.broadcast(sync: true);
      addTearDown(positions.close);
      await tester.pumpWidget(
        host(
          states.stream,
          envelope: const SpeechEnvelope(100000, 400000, [0, .3, .9, 0]),
          positions: positions.stream,
        ),
      );
      await tester.pump();
      await startWalking(tester);
      final asset = walkingAsset(tester);
      positions.add(const Duration(seconds: 100));
      await tester.pump(const Duration(milliseconds: 1));
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.halfOpen);
      positions.add(const Duration(seconds: 200));
      await tester.pump(const Duration(milliseconds: 1));
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.open);
      expect(walkingAsset(tester), asset);
      positions.add(Duration.zero);
      await tester.pump(const Duration(milliseconds: 1));
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.closed);
      for (
        var i = 0;
        i < 40 &&
            find.byKey(const Key('cat-room-yarn-sprite')).evaluate().isEmpty;
        i++
      ) {
        await finishStep(tester);
      }
      expect(find.byKey(const Key('cat-room-yarn-sprite')), findsOneWidget);
      positions.add(const Duration(seconds: 200));
      await tester.pump(const Duration(milliseconds: 1));
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.open);
      await pumpRoomTime(tester, const Duration(milliseconds: 2000));
      final ball = diagnostic<double>(tester, 'roomYarnX');
      states.add(PlayerState(false, ProcessingState.ready));
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      expect(diagnostic<double>(tester, 'roomYarnX'), ball);
      expect(diagnostic<MouthState>(tester, 'roomMouth'), MouthState.closed);
      states.add(PlayerState(true, ProcessingState.ready));
      await tester.pump();
      expect(diagnostic<double>(tester, 'roomYarnX'), ball);
      await closeWalker(tester);
    },
  );
}
