import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';

void main() {
  test('mouth states paint distinct pixels only inside the muzzle', () async {
    final sheet = ui.PictureRecorder();
    final canvas = ui.Canvas(sheet);
    for (final state in MouthState.values) {
      canvas.drawRect(
        Rect.fromLTWH(state.index * 80.0, 0, 80, 32),
        Paint()..color = Colors.primaries[state.index],
      );
    }
    final picture = sheet.endRecording();
    final image = await picture.toImage(256, 288);
    addTearDown(picture.dispose);
    addTearDown(image.dispose);
    final colors = <int>{};
    for (final state in MouthState.values) {
      final recorder = ui.PictureRecorder();
      CatLoopPainter(
        image,
        Duration.zero,
        mouths: image,
        mouth: state,
      ).paint(ui.Canvas(recorder), const Size(256, 258));
      final frame = recorder.endRecording();
      final rendered = await frame.toImage(256, 258);
      final pixels = await rendered.toByteData();
      colors.add(pixels!.getUint32((115 * 256 + 110) * 4));
      expect(pixels.getUint32((95 * 256 + 110) * 4), 0);
      rendered.dispose();
      frame.dispose();
    }
    expect(colors, hasLength(3));
  });

  testWidgets(
    'seated loop follows narration position and wraps at 8.8 seconds',
    (tester) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(1, 1);
      addTearDown(picture.dispose);
      addTearDown(image.dispose);
      CatLoopPainter at(int ms) =>
          CatLoopPainter(image, Duration(milliseconds: ms));
      expect(at(2000).frame, 30);
      expect(at(2000).shouldRepaint(at(2000)), isFalse);
      expect(at(2100).shouldRepaint(at(2000)), isTrue);
      expect(at(8799).frame, 131);
      expect(at(8800).frame, 0);
      expect(at(10800).frame, at(2000).frame);
    },
  );

  testWidgets('gentle blink and breathing respect reduced motion', (
    tester,
  ) async {
    final positions = StreamController<Duration>.broadcast(sync: true);
    final states = StreamController<PlayerState>.broadcast(sync: true);
    addTearDown(positions.close);
    addTearDown(states.close);
    Widget portrait(bool reduced) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: CatSpeechPortrait(
          envelope: null,
          positions: positions.stream,
          states: states.stream,
        ),
      ),
    );
    await tester.pumpWidget(portrait(false));
    await tester.pump(const Duration(milliseconds: 1500));
    final breathing = tester.widget<Transform>(
      find.descendant(
        of: find.byType(CatSpeechPortrait),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Transform &&
              widget.child is Stack &&
              widget.alignment == Alignment.bottomCenter,
        ),
      ),
    );
    expect(breathing.transform.entry(1, 1), closeTo(1.006, .00001));
    await tester.pump(const Duration(milliseconds: 3600));
    var painter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('cat-mouth-closed')),
                )
                .painter!
            as CatFacePainter;
    expect(painter.blink, closeTo(1, .0001));
    await tester.pumpWidget(portrait(true));
    await tester.pump(const Duration(seconds: 1));
    painter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('cat-mouth-closed')),
                )
                .painter!
            as CatFacePainter;
    expect(painter.blink, 0);
    expect(
      tester
          .widget<Transform>(
            find.descendant(
              of: find.byType(CatSpeechPortrait),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Transform &&
                    widget.child is Stack &&
                    widget.alignment == Alignment.bottomCenter,
              ),
            ),
          )
          .transform
          .entry(1, 1),
      1,
    );
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'real envelope contract rejects wrong audio, invalid levels and length',
    () {
      final data = {
        'schemaVersion': 'yorisoi-speech-envelope-v1',
        'audioSha256': 'abc',
        'frameMs': 40,
        'durationMs': 120,
        'levels': [0, .3, .9],
      };
      final envelope = SpeechEnvelope.parse(jsonEncode(data), 'abc');
      expect(envelope.at(Duration.zero, audible: true), MouthState.closed);
      expect(
        envelope.at(const Duration(milliseconds: 40), audible: true),
        MouthState.halfOpen,
      );
      expect(
        envelope.at(const Duration(milliseconds: 80), audible: true),
        MouthState.open,
      );
      expect(
        envelope.at(const Duration(milliseconds: 80), audible: false),
        MouthState.closed,
      );
      expect(
        envelope.at(const Duration(milliseconds: 120), audible: true),
        MouthState.closed,
      );
      expect(
        () => SpeechEnvelope.parse(jsonEncode(data), 'wrong'),
        throwsFormatException,
      );
      expect(
        () => SpeechEnvelope.parse(
          jsonEncode({
            ...data,
            'levels': [1],
          }),
          'abc',
        ),
        throwsFormatException,
      );
      expect(
        () => SpeechEnvelope.parse(
          jsonEncode({
            ...data,
            'levels': [0, -1, 1],
          }),
          'abc',
        ),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'mouth follows position and closes on pause/buffering/completion',
    (tester) async {
      final positions = StreamController<Duration>.broadcast(sync: true);
      final states = StreamController<PlayerState>.broadcast(sync: true);
      addTearDown(positions.close);
      addTearDown(states.close);
      await tester.pumpWidget(
        MaterialApp(
          home: CatSpeechPortrait(
            envelope: const SpeechEnvelope(40, 400, [
              0,
              0,
              .3,
              .3,
              .9,
              .9,
              0,
              0,
              0,
              0,
            ]),
            positions: positions.stream,
            states: states.stream,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('cat-mouth-closed')), findsOneWidget);
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(const ValueKey('cat-mouth-halfOpen')), findsOneWidget);
      positions.add(const Duration(milliseconds: 160));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(const ValueKey('cat-mouth-open')), findsOneWidget);
      positions.add(const Duration(milliseconds: 280));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(const ValueKey('cat-mouth-closed')), findsOneWidget);
      for (final state in [
        PlayerState(false, ProcessingState.ready),
        PlayerState(true, ProcessingState.buffering),
        PlayerState(true, ProcessingState.completed),
      ]) {
        positions.add(const Duration(milliseconds: 160));
        states.add(state);
        await tester.pump();
        expect(find.byKey(const ValueKey('cat-mouth-closed')), findsOneWidget);
      }
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(Duration.zero);
      await tester.pump();
      expect(find.byKey(const ValueKey('cat-mouth-closed')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
