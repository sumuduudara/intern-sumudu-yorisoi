import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/domain/stories/story_draft.dart';
import 'package:yorisoi/presentation/widgets/stories/pet_speech_portrait.dart';

void main() {
  for (final pet in [StoryPet.rabbit, StoryPet.dog, StoryPet.dolphin]) {
    testWidgets(
      '${pet.name}: real position drives mouth; pause/buffer/end close it',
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
            home: PetSpeechPortrait(
              pet: pet,
              envelope: envelope,
              positions: positions.stream,
              states: states.stream,
            ),
          ),
        );
        Finder mouth(String value) =>
            find.byKey(ValueKey('${pet.name}-mouth-$value'));
        expect(mouth('closed'), findsOneWidget);
        states.add(PlayerState(true, ProcessingState.ready));
        positions.add(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 1));
        expect(mouth('halfOpen'), findsOneWidget);
        positions.add(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 1));
        expect(mouth('open'), findsOneWidget);
        positions.add(const Duration(milliseconds: 1200));
        await tester.pump(const Duration(milliseconds: 1));
        expect(mouth('closed'), findsOneWidget);
        for (final state in [
          PlayerState(false, ProcessingState.ready),
          PlayerState(true, ProcessingState.buffering),
          PlayerState(false, ProcessingState.completed),
        ]) {
          positions.add(const Duration(milliseconds: 800));
          states.add(state);
          await tester.pump();
          expect(mouth('closed'), findsOneWidget);
        }
        states.add(PlayerState(true, ProcessingState.ready));
        positions.add(
          Duration.zero,
        ); // seek/replay uses the actual new position
        await tester.pump();
        expect(mouth('closed'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '${pet.name}: blink, breathing, missing metadata and reduced motion',
      (tester) async {
        final positions = StreamController<Duration>.broadcast(sync: true);
        final states = StreamController<PlayerState>.broadcast(sync: true);
        addTearDown(positions.close);
        addTearDown(states.close);
        Widget portrait({SpeechEnvelope? envelope, bool reduced = false}) =>
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: PetSpeechPortrait(
                  pet: pet,
                  envelope: envelope,
                  positions: positions.stream,
                  states: states.stream,
                ),
              ),
            );
        await tester.pumpWidget(portrait());
        await tester.pumpAndSettle(); // no envelope -> safe static fallback, audio unaffected
        expect(
          find.byKey(ValueKey('${pet.name}-mouth-closed')),
          findsOneWidget,
        );
        const envelope = SpeechEnvelope(40, 40, [0]);
        await tester.pumpWidget(portrait(envelope: envelope));
        await tester.pump(const Duration(milliseconds: 1500));
        Transform transform() => tester.widget<Transform>(
          find.descendant(
            of: find.byType(PetSpeechPortrait),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Transform &&
                  widget.origin == null &&
                  widget.alignment == Alignment.bottomCenter,
            ),
          ),
        );
        expect(transform().transform.entry(1, 1), closeTo(1.006, .00001));
        await tester.pump(const Duration(milliseconds: 3600));
        PetFacePainter painter() =>
            tester
                    .widget<CustomPaint>(
                      find.byKey(ValueKey('${pet.name}-mouth-closed')),
                    )
                    .painter!
                as PetFacePainter;
        expect(painter().blink, closeTo(1, .0001));
        await tester.pumpWidget(portrait(envelope: envelope, reduced: true));
        await tester.pump(const Duration(seconds: 1));
        expect(painter().blink, 0);
        expect(transform().transform.entry(1, 1), 1);
        final image = tester.widget<Image>(
          find.descendant(
            of: find.byType(PetSpeechPortrait),
            matching: find.byType(Image),
          ),
        );
        expect((image.image as AssetImage).assetName, petPortraitAsset(pet));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
