import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_speech_portrait.dart';

void main() {
  test('Rabbit loop tracks position through both turns and replay', () {
    final frames = List.generate(
      239,
      (i) => RabbitLoopPainter.frameAt(
        Duration(microseconds: (i * 1000000 / 24).ceil()),
      ),
    );
    expect(frames.toSet(), hasLength(120));
    expect(frames[119], 119);
    expect(frames.last, 0);
    for (var i = 1; i < frames.length; i++) {
      expect((frames[i] - frames[i - 1]).abs(), 1);
    }
  });

  testWidgets('video Rabbit renders one face and follows seeks and pauses', (
    tester,
  ) async {
    final positions = StreamController<Duration>.broadcast(sync: true);
    final states = StreamController<PlayerState>.broadcast(sync: true);
    addTearDown(positions.close);
    addTearDown(states.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RabbitSpeechPortrait(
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
      (w) => w is CustomPaint && w.painter is RabbitLoopPainter,
    );
    for (var i = 0; i < 400 && loop.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    RabbitLoopPainter painter() =>
        tester.widget<CustomPaint>(loop).painter! as RabbitLoopPainter;
    expect(loop, findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is RabbitFacePainter,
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

  testWidgets('actual supplied sprites affect only registered facial regions', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final images = <RabbitFace, ui.Image>{};
      try {
        for (final state in RabbitFace.values) {
          final bytes = await rootBundle.load(rabbitFaceAsset(state));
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
          RabbitFacePainter(
            images,
            state,
            1,
          ).paint(Canvas(recorder), const Size(184, 320));
          final picture = recorder.endRecording();
          final image = await picture.toImage(184, 320);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          results.add(bytes.toList());
          var painted = 0;
          for (var y = 0; y < 320; y++) {
            for (var x = 0; x < 184; x++) {
              if (bytes[(y * 184 + x) * 4 + 3] <= 1) continue;
              painted++;
              final point = Offset(x / 2, y / 2);
              final allowed = [
                RabbitFacePainter.mouthBounds,
                ...RabbitFacePainter.eyeBounds,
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

  testWidgets(
    'Rabbit keeps one original body while audio selects facial states',
    (tester) async {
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
          home: RabbitSpeechPortrait(
            envelope: envelope,
            positions: positions.stream,
            states: states.stream,
          ),
        ),
      );
      ImageProvider body() => tester
          .widget<Image>(
            find.descendant(
              of: find.byType(RabbitSpeechPortrait),
              matching: find.byType(Image),
            ),
          )
          .image;
      final original = body();
      expect(
        (original as AssetImage).assetName,
        'assets/images/story_list/pet_rabbit.png',
      );
      states.add(PlayerState(true, ProcessingState.ready));
      for (final entry in [
        (400, 'halfOpen'),
        (800, 'open'),
        (1200, 'closed'),
      ]) {
        positions.add(Duration(milliseconds: entry.$1));
        await tester.pump(const Duration(milliseconds: 1));
        expect(
          find.byKey(ValueKey('rabbit-mouth-${entry.$2}')),
          findsOneWidget,
        );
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
        expect(
          find.byKey(const ValueKey('rabbit-mouth-closed')),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
