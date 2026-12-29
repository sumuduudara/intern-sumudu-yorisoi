import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_seated_motion.dart';

void main() {
  test('Dog loop tracks position through both turns and replay', () {
    final frames = List.generate(
      299,
      (i) => DogLoopPainter.frameAt(
        Duration(microseconds: (i * 1000000 / 15).ceil()),
      ),
    );
    expect(frames.toSet(), hasLength(150));
    expect(frames[149], 149);
    expect(frames.last, 0);
    for (var i = 1; i < frames.length; i++) {
      expect((frames[i] - frames[i - 1]).abs(), 1);
    }
  });

  testWidgets('video Dog renders one face and follows seeks and pauses', (
    tester,
  ) async {
    final positions = StreamController<Duration>.broadcast(sync: true);
    final states = StreamController<PlayerState>.broadcast(sync: true);
    addTearDown(positions.close);
    addTearDown(states.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DogSpeechPortrait(
          envelope: SpeechEnvelope(40, 1600, [
            ...List.filled(10, 0.0),
            ...List.filled(10, .3),
            ...List.filled(20, .9),
          ]),
          positions: positions.stream,
          states: states.stream,
        ),
      ),
    );
    final loop = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is DogLoopPainter,
    );
    for (var i = 0; i < 400 && loop.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    DogLoopPainter painter() =>
        tester.widget<CustomPaint>(loop).painter! as DogLoopPainter;
    expect(loop, findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DogFacePainter,
      ),
      findsNothing,
    );
    states.add(PlayerState(true, ProcessingState.ready));
    for (final ms in [850, 450, 0]) {
      positions.add(Duration(milliseconds: ms));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        painter().mouth,
        ms == 850
            ? MouthState.open
            : ms == 450
            ? MouthState.halfOpen
            : MouthState.closed,
      );
    }
    for (final state in [
      ProcessingState.buffering,
      ProcessingState.ready,
      ProcessingState.completed,
    ]) {
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(milliseconds: 900));
      states.add(PlayerState(state == ProcessingState.buffering, state));
      await tester.pump();
      expect(painter().mouth, MouthState.closed);
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'speaking and blinking patches stay on the head in both rigid tilts',
    (tester) async {
      await tester.runAsync(() async {
        final images = <DogFace, ui.Image>{};
        ui.Image? original;
        try {
          for (final face in DogFace.values) {
            final data = await rootBundle.load(dogFaceAsset(face));
            final codec = await ui.instantiateImageCodec(
              data.buffer.asUint8List(),
              targetWidth: 543,
            );
            images[face] = (await codec.getNextFrame()).image;
            codec.dispose();
          }
          final data = await rootBundle.load(
            'assets/images/story_list/pet_dog.png',
          );
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(),
          );
          original = (await codec.getNextFrame()).image;
          codec.dispose();
          for (final time in [1.5, 4.5]) {
            final bodyRecorder = ui.PictureRecorder();
            DogSeatedPainter(
              original,
              time,
            ).paint(Canvas(bodyRecorder), const Size(260, 300));
            final bodyPicture = bodyRecorder.endRecording();
            final body = await bodyPicture.toImage(260, 300);
            final bodyPixels = (await body.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            for (final mouth in MouthState.values) {
              for (final blink in [0.0, 1.0]) {
                final recorder = ui.PictureRecorder();
                DogFacePainter(
                  images,
                  mouth,
                  blink,
                  time: time,
                ).paint(Canvas(recorder), const Size(260, 300));
                final picture = recorder.endRecording();
                final face = await picture.toImage(260, 300);
                final pixels = (await face.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                ))!.buffer.asUint8List();
                var painted = 0;
                for (var i = 3; i < pixels.length; i += 4) {
                  if (pixels[i] <= 20) continue;
                  painted++;
                  expect(
                    bodyPixels[i],
                    greaterThan(200),
                    reason:
                        'Facial pixels must stay on original fur at time=$time, $mouth, blink=$blink.',
                  );
                }
                expect(painted, greaterThan(150));
                face.dispose();
                picture.dispose();
              }
            }
            body.dispose();
            bodyPicture.dispose();
          }
        } finally {
          original?.dispose();
          for (final image in images.values) {
            image.dispose();
          }
        }
      });
    },
  );
  testWidgets('actual supplied sprites affect only registered facial regions', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final images = <DogFace, ui.Image>{};
      try {
        for (final state in DogFace.values) {
          final bytes = await rootBundle.load(dogFaceAsset(state));
          final codec = await ui.instantiateImageCodec(
            bytes.buffer.asUint8List(),
            targetWidth: 543,
          );
          images[state] = (await codec.getNextFrame()).image;
          codec.dispose();
        }
        final results = <List<int>>[];
        for (final state in MouthState.values) {
          final recorder = ui.PictureRecorder();
          DogFacePainter(
            images,
            state,
            1,
          ).paint(Canvas(recorder), const Size(260, 300));
          final picture = recorder.endRecording();
          final image = await picture.toImage(260, 300);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          results.add(bytes.toList());
          var painted = 0;
          for (var y = 0; y < 300; y++) {
            for (var x = 0; x < 260; x++) {
              if (bytes[(y * 260 + x) * 4 + 3] <= 1) continue;
              painted++;
              final point = Offset(x / 2, y / 2);
              final allowed = [
                DogFacePainter.mouthBounds,
                ...DogFacePainter.eyeBounds,
              ];
              expect(
                allowed.any((r) => r.inflate(3).contains(point)),
                isTrue,
                reason:
                    'No ear/body/scarf/background pixels may change at $point',
              );
            }
          }
          expect(painted, greaterThan(200));
          image.dispose();
          picture.dispose();
        }
        expect(results[0], isNot(equals(results[1])));
        expect(results[1], isNot(equals(results[2])));
      } finally {
        for (final image in images.values) {
          image.dispose();
        }
      }
    });
  });

  testWidgets('Dog keeps one original body while audio selects facial states', (
    tester,
  ) async {
    final positions = StreamController<Duration>.broadcast(sync: true);
    final states = StreamController<PlayerState>.broadcast(sync: true);
    addTearDown(positions.close);
    addTearDown(states.close);
    final envelope = SpeechEnvelope(40, 1600, [
      ...List.filled(10, 0.0),
      ...List.filled(10, .3),
      ...List.filled(10, .9),
      ...List.filled(10, 0.0),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: DogSpeechPortrait(
          envelope: envelope,
          positions: positions.stream,
          states: states.stream,
        ),
      ),
    );
    ImageProvider body() => tester
        .widget<Image>(
          find.descendant(
            of: find.byType(DogSpeechPortrait),
            matching: find.byType(Image),
          ),
        )
        .image;
    final original = body();
    expect(
      (original as AssetImage).assetName,
      'assets/images/story_list/pet_dog.png',
    );
    states.add(PlayerState(true, ProcessingState.ready));
    for (final entry in [(400, 'halfOpen'), (800, 'open'), (1200, 'closed')]) {
      positions.add(Duration(milliseconds: entry.$1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(ValueKey('dog-mouth-${entry.$2}')), findsOneWidget);
      expect(body(), equals(original));
    }
    for (final state in [
      PlayerState(false, ProcessingState.ready),
      PlayerState(true, ProcessingState.buffering),
      PlayerState(false, ProcessingState.completed),
    ]) {
      positions.add(const Duration(milliseconds: 800));
      states.add(state);
      await tester.pump();
      expect(find.byKey(const ValueKey('dog-mouth-closed')), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
