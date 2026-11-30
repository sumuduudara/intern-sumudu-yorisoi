import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_speech_portrait.dart';

void main() {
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
