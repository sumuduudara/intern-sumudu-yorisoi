import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/domain/stories/story_draft.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_radio_layers.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/story_list_design.dart';

Future<Uint8List> pixels(
  DolphinRadioLayers layers,
  double opening,
  double blink,
) async {
  final recorder = ui.PictureRecorder();
  DolphinRadioPainter(
    layers,
    opening,
    blink,
  ).paint(Canvas(recorder), const Size(381, 660));
  final picture = recorder.endRecording(),
      image = await picture.toImage(381, 660);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
      .buffer
      .asUint8List();
  image.dispose();
  picture.dispose();
  return bytes;
}

void main() {
  testWidgets(
    'approved two-eye raster layers keep head/body identical outside expression regions',
    (tester) async {
      await tester.runAsync(() async {
        final layers = await DolphinRadioLayers.load();
        try {
          final closed = await pixels(layers, 0, 0),
              half = await pixels(layers, .42, 0),
              open = await pixels(layers, 1, 0),
              blink = await pixels(layers, 0, 1),
              speakingBlink = await pixels(layers, 1, 1);
          var mouthChanges = 0, eyeChanges = 0;
          for (var y = 0; y < 660; y++) {
            for (var x = 0; x < 381; x++) {
              final rx = x / 381 * 953,
                  ry = y / 660 * 1651,
                  i = (y * 381 + x) * 4;
              final mouth = rx >= 614 && rx <= 824 && ry >= 429 && ry <= 602;
              final eye =
                  (rx >= 419 && rx <= 553 && ry >= 314 && ry <= 449) ||
                  (rx >= 792 && rx <= 867 && ry >= 283 && ry <= 387);
              for (var k = 0; k < 4; k++) {
                if (!mouth) {
                  expect(half[i + k], closed[i + k]);
                  expect(open[i + k], closed[i + k]);
                }
                if (!eye) {
                  expect(blink[i + k], closed[i + k]);
                  expect(speakingBlink[i + k], open[i + k]);
                }
                if (open[i + k] != closed[i + k]) mouthChanges++;
                if (blink[i + k] != closed[i + k]) eyeChanges++;
              }
            }
          }
          expect(mouthChanges, greaterThan(100));
          expect(eyeChanges, greaterThan(100));
          expect(
            StoryPetDesign.forPet(StoryPet.dolphin).artwork,
            'assets/images/story_list/pet_dolphin.png',
          );
          expect(
            dolphinRadioBaseAsset,
            isNot(StoryPetDesign.forPet(StoryPet.dolphin).artwork),
          );
        } finally {
          layers.dispose();
        }
      });
    },
  );
  testWidgets(
    'real-position streams drive smoothing; both eyelids stay independent while speaking',
    (tester) async {
      late DolphinRadioLayers layers;
      await tester.runAsync(() async {
        layers = await DolphinRadioLayers.load();
      });
      final positions = StreamController<Duration>.broadcast(sync: true),
          states = StreamController<PlayerState>.broadcast(sync: true);
      addTearDown(positions.close);
      addTearDown(states.close);
      final envelope = SpeechEnvelope(
        40,
        60000,
        List.generate(1500, (i) => i < 500 ? .35 : .9),
      );
      Widget portrait({bool reduced = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: DolphinSpeechPortrait(
            envelope: envelope,
            positions: positions.stream,
            states: states.stream,
            layersLoader: () async => layers,
          ),
        ),
      );
      await tester.pumpWidget(portrait());
      await tester.pump();
      DolphinRadioPainter painter() =>
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(DolphinSpeechPortrait),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as DolphinRadioPainter;
      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(seconds: 10));
      await frames(25);
      expect(
        find.byKey(const ValueKey('dolphin-mouth-halfOpen')),
        findsOneWidget,
      );
      expect(painter().openness, closeTo(.42, .01));
      positions.add(const Duration(seconds: 25));
      await frames(30);
      expect(find.byKey(const ValueKey('dolphin-mouth-open')), findsOneWidget);
      expect(painter().layers, same(layers));
      // Advance to the independent 50ms blink hold, keeping the audio in speech.
      await tester.pump(const Duration(milliseconds: 4150));
      expect(painter().blink, closeTo(1, .0001));
      expect(painter().openness, greaterThan(.9));
      for (final state in [
        PlayerState(false, ProcessingState.ready),
        PlayerState(true, ProcessingState.buffering),
        PlayerState(false, ProcessingState.completed),
      ]) {
        states.add(state);
        await tester.pump();
        expect(painter().openness, 0);
      }
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(seconds: 25));
      await frames(25);
      expect(painter().openness, greaterThan(.9));
      positions.add(Duration.zero);
      await tester.pump();
      expect(
        painter().openness,
        0,
        reason: 'Seeking resets the previous syllable',
      );
      await tester.pumpWidget(portrait(reduced: true));
      await tester.pump();
      expect(painter().openness, 0);
      expect(painter().blink, 0);
      expect(
        tester
            .widget<Transform>(find.byKey(const ValueKey('dolphin-floating')))
            .transform
            .entry(1, 3),
        0,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'missing envelope is a static approved base and a late load is safe after leaving',
    (tester) async {
      final positions = StreamController<Duration>.broadcast(),
          states = StreamController<PlayerState>.broadcast();
      addTearDown(positions.close);
      addTearDown(states.close);
      final pending = Completer<DolphinRadioLayers>();
      await tester.pumpWidget(
        MaterialApp(
          home: DolphinSpeechPortrait(
            envelope: null,
            positions: positions.stream,
            states: states.stream,
            layersLoader: () => pending.future,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        (tester.widget<Image>(find.byType(Image)).image as AssetImage)
            .assetName,
        dolphinRadioBaseAsset,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        pending.complete(await DolphinRadioLayers.load());
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed optional layer loading leaves the static base usable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DolphinSpeechPortrait(
          envelope: null,
          positions: const Stream.empty(),
          states: const Stream.empty(),
          layersLoader: () async => throw const FormatException(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
