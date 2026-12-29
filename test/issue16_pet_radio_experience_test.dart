// Default: deterministic transport simulation. An explicit local audio root
// additionally audits actual WAV bytes and envelopes, never Firebase or TTS.
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/theme/app_theme.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/development/dolphin_visemes.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/domain/stories/story_preview_loader.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_grounded_rig.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_room_effects.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_radio_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_original_body.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'issue16_narration_test.dart' show catalog, index;

class _Audio extends FakeAudio implements PreviewAudioFailureSource {
  final errors = StreamController<Object>.broadcast(sync: true);
  @override
  Stream<Object> get failures => errors.stream;
  @override
  Future<void> play() async {
    processingState = ProcessingState.ready;
    await super.play();
  }

  @override
  Future<void> dispose() async {
    await errors.close();
    await super.dispose();
  }
}

bool speaking(WidgetTester tester) {
  for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint))) {
    final p = w.painter;
    if (p is CatGroundedRigPainter) {
      return p.audible && p.mouth != MouthState.closed;
    }
    if (p is CatFacePainter) return p.mouth != MouthState.closed;
    if (p is RabbitFacePainter) return p.mouth != MouthState.closed;
    if (p is RabbitLoopPainter) return p.mouth != MouthState.closed;
    if (p is DogFacePainter) return p.mouth != MouthState.closed;
    if (p is DogLoopPainter) return p.mouth != MouthState.closed;
    if (p is DolphinRadioPainter) return p.openness > .05;
  }
  throw StateError('Approved facial artwork must load before verification.');
}

Future<void> capture(WidgetTester tester, String name, int frame) async {
  const directory = String.fromEnvironment('ISSUE16_CAPTURE_DIR');
  if (directory.isEmpty) return;
  await tester.runAsync(() async {
    final b = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('issue16-capture')),
    );
    final image = await b.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$name-${frame.toString().padLeft(3, '0')}.png')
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
  final rows = (catalog()['stories'] as List);
  for (final row in rows) {
    testWidgets(
      'r3 ${row['storyId']}: exact narration, transport, face, reduced motion, failure and cleanup',
      (tester) async {
        final previousShadows = debugDisableShadows;
        try {
          if (const bool.hasEnvironment('ISSUE16_CAPTURE_DIR')) {
            debugDisableShadows = false;
          }
          final emotion = row['emotion'] as String;
          final story = parsePreviewStories(
            index,
            jsonEncode(catalog()),
            emotion,
          ).singleWhere((r) => r.storyId == row['storyId']).toPreviewCard();
          const realRoot = String.fromEnvironment('YORISOI_REAL_AUDIO_ROOT');
          LocalStoryAudio audio;
          SpeechEnvelope envelope;
          if (realRoot.isNotEmpty) {
            final raw = File('$realRoot/manifest.json').readAsStringSync();
            audio = LocalStoryAudio.fromManifest(raw, story);
            final manifest = jsonDecode(raw);
            final item = (manifest['stories'] as List).singleWhere(
              (e) => e['storyId'] == story.storyId,
            );
            final wav = File('$realRoot/${item['audioFile']}');
            expect(
              sha256.convert(wav.readAsBytesSync()).toString(),
              audio.audioHash,
            );
            envelope = SpeechEnvelope.parse(
              File(wav.path.replaceFirst(RegExp(r'\.wav$'), '.envelope.json'))
                  .readAsStringSync(),
              audio.audioHash,
            );
          } else {
            audio = LocalStoryAudio(
              uri: Uri.parse('http://127.0.0.1:8895/transport-test.wav'),
              duration: const Duration(seconds: 150),
              credit: 'VOICEVOX:TEST_ONLY',
              contentHash: row['contentSha256'] as String,
              audioHash: 'a' * 64,
            );
            envelope = const SpeechEnvelope(40, 400, [
              0,
              0,
              .9,
              .9,
              .9,
              .9,
              .9,
              .9,
              0,
              0,
            ]);
          }
          DolphinVisemes? visemes;
          if (row['petType'] == 'dolphin') {
            if (realRoot.isNotEmpty) {
              visemes = await tester.runAsync<DolphinVisemes?>(
                () async => DolphinVisemes.parse(
                  await File('tool/dolphin_wav_visemes.json').readAsString(),
                  audio.audioHash,
                  audio.duration,
                ),
              );
            } else {
              // The fake WAV has a different hash from all bundled narration.
              // Supply deterministic mora timing through the real parser.
              final hops = (audio.duration.inMicroseconds * 24000 / 256000000)
                  .round();
              visemes = DolphinVisemes.parse(
                jsonEncode({
                  'version': 1,
                  'stories': {
                    audio.audioHash: [
                      [8, 'pau'],
                      [12, 'a'],
                      [hops - 20, 'pau'],
                    ],
                  },
                }),
                audio.audioHash,
                audio.duration,
              );
            }
            expect(
              visemes,
              isNotNull,
              reason: 'Dolphin needs matching mora timing',
            );
          }
          final fake = _Audio()..duration = audio.duration;
          var reduced = false;
          Widget host() => MaterialApp(
            theme: AppTheme.light.copyWith(
              textTheme: AppTheme.light.textTheme.apply(
                fontFamily: 'Zen Maru Gothic',
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!,
            ),
            home: RepaintBoundary(
              key: const Key('issue16-capture'),
              child: PetRadioPreviewScreen(
                story: story,
                playerFactory: () => fake,
                audioLoader: (_) async => audio,
                envelopeLoader: (_) async => envelope,
                dolphinVisemesLoader: (_) async => visemes,
              ),
            ),
          );
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(host());
          await tester.runAsync(() async {
            final context = tester.element(find.byType(PetRadioPreviewScreen));
            final background = switch (row['petType']) {
              'cat' => catRoomBackgroundAsset,
              'rabbit' => rabbitGardenAsset,
              'dog' => dogRoomBackgroundAsset,
              _ => dolphinRoomBackgroundAsset,
            };
            await precacheImage(AssetImage(background), context);
            if (row['petType'] == 'cat') {
              // Face decoding alone does not imply the separate approved body
              // and tail Image widgets have completed their native raster decode.
              for (final part in ['body', 'tail']) {
                await precacheImage(
                  AssetImage(
                    'assets/images/story_list/cat_animation/complete/seated_$part.png',
                  ),
                  context,
                );
              }
            }
          });
          var loaded = false;
          for (var i = 0; i < 1500; i++) {
            await tester.pump();
            try {
              speaking(tester);
              final painters = tester
                  .widgetList<CustomPaint>(find.byType(CustomPaint))
                  .map((w) => w.painter);
              loaded = painters.any(
                (p) => switch (row['petType']) {
                  'cat' => p is CatFacePainter && p.source != null,
                  'rabbit' =>
                    p is RabbitGardenBackgroundPainter && p.clouds != null,
                  'dog' => p is DogRoomPainter && p.clouds != null,
                  _ => p is DolphinOceanPainter && p.clouds != null,
                },
              );
              if (row['petType'] == 'rabbit') {
                loaded =
                    loaded &&
                    painters.whereType<RabbitLoopPainter>().length == 1;
              }
              if (loaded) break;
            } on StateError {
              /* Native raster decode is asynchronous. */
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 3)),
            );
          }
          expect(
            loaded,
            true,
            reason:
                'The active character painter and room assets must be ready',
          );
          if (row['petType'] == 'dolphin') {
            expect(find.byType(DolphinOriginalBody), findsOneWidget);
          }
          expect(find.text(story.title), findsOneWidget);
          expect(
            find.byKey(const Key('pet-radio-prerecorded')),
            findsOneWidget,
          );
          expect(fake.playing, false);
          final toggle = find.byKey(const Key('preview-audio-toggle'));
          await tester.ensureVisible(toggle);
          await tester.pump();
          await tester.tap(toggle);
          await tester.pump();
          final timing = visemes;
          final voiceIndex = envelope.levels.indexWhere((v) => v >= .55);
          final Duration voiced;
          if (timing != null) {
            final firstVowel = Iterable<int>.generate(3000, (i) => i * 10)
                .firstWhere((ms) {
                  final start = Duration(milliseconds: ms);
                  return timing.opennessAt(start) > .25 &&
                      timing.opennessAt(
                            start + const Duration(milliseconds: 20),
                          ) >
                          .25;
                });
            voiced = Duration(milliseconds: firstVowel);
            fake.positions.add(Duration.zero);
            await tester.pump();
            expect(
              speaking(tester),
              false,
              reason: 'Opening silence must stay closed',
            );
          } else {
            expect(voiceIndex, greaterThanOrEqualTo(0));
            voiced = Duration(milliseconds: voiceIndex * 40);
          }
          for (var i = 0; i < 8; i++) {
            fake.positions.add(voiced);
            await tester.pump(const Duration(milliseconds: 40));
          }
          expect(speaking(tester), true);
          final representative = [
            'sad_cat_001',
            'anxious_rabbit_001',
            'happy_dog_001',
            'calm_dolphin_001',
          ].contains(story.storyId);
          if (representative) {
            const fullEnvironmentCycle = bool.fromEnvironment(
              'ROOM_ENVIRONMENT_CYCLE',
            );
            for (var i = 0; i <= (fullEnvironmentCycle ? 120 : 16); i++) {
              fake.positions.add(voiced);
              await tester.pump(const Duration(milliseconds: 40));
              await capture(tester, story.petType.name, i);
              for (var f = 0; f < 5; f++) {
                fake.positions.add(voiced);
                await tester.pump(const Duration(milliseconds: 100));
              }
            }
          }
          await tester.tap(toggle);
          await tester.pump(const Duration(milliseconds: 80));
          expect(fake.playing, false);
          expect(speaking(tester), false);
          tester
              .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
              .onChanged!(voiced.inMilliseconds.toDouble());
          await tester.pump();
          expect(fake.calls.last, 'seek:${voiced.inSeconds}');
          await tester.tap(toggle);
          await tester.pump();
          fake.processingState = ProcessingState.buffering;
          fake.states.add(PlayerState(true, ProcessingState.buffering));
          await tester.pump(const Duration(milliseconds: 80));
          expect(speaking(tester), false);
          fake.processingState = ProcessingState.completed;
          fake.states.add(PlayerState(false, ProcessingState.completed));
          await tester.pump(const Duration(milliseconds: 80));
          expect(speaking(tester), false);
          await tester.tap(toggle);
          await tester.pump();
          expect(fake.calls.sublist(fake.calls.length - 3), [
            'pause',
            'seek:0',
            'play',
          ]);
          for (var i = 0; i < 8; i++) {
            fake.positions.add(voiced);
            await tester.pump(const Duration(milliseconds: 40));
          }
          expect(speaking(tester), true);
          reduced = true;
          await tester.pumpWidget(host());
          await tester.pump(const Duration(milliseconds: 80));
          expect(
            speaking(tester),
            false,
            reason: 'Reduced motion closes the mouth without replacing artwork',
          );
          if (row['petType'] == 'rabbit') {
            RabbitFacePainter fallback() => tester
                .widgetList<CustomPaint>(find.byType(CustomPaint))
                .map((widget) => widget.painter)
                .whereType<RabbitFacePainter>()
                .single;
            // The fallback raster decodes separately from the active atlas.
            for (var i = 0; i < 1500 && fallback().images.isEmpty; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 3)),
              );
              await tester.pump();
            }
            expect(fallback().images.keys, unorderedEquals(RabbitFace.values));
            expect(fallback().mouth, MouthState.closed);
          }
          fake.errors.add(StateError('PRIVATE_TEST_ONLY'));
          await tester.pump(const Duration(milliseconds: 80));
          expect(fake.playing, false);
          expect(speaking(tester), false);
          expect(find.textContaining('PRIVATE_TEST_ONLY'), findsNothing);
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
          expect(fake.calls.last, 'dispose');
          expect(tester.takeException(), isNull);
        } finally {
          debugDisableShadows = previousShadows;
        }
      },
    );
  }
}
