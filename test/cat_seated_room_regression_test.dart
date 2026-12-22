import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/theme/app_theme.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/domain/stories/story_preview_loader.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_radio_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_walker.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'issue16_narration_test.dart' show catalog, index;

const _capture = Key('cat-seated-capture');
CatFacePainter face(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(CatSpeechPortrait),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!
        as CatFacePainter;

Future<void> capture(WidgetTester tester, int frame) async {
  const directory = String.fromEnvironment('CAT_SEATED_CAPTURE_DIR');
  if (directory.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_capture),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/frame-${frame.toString().padLeft(3, '0')}.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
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
    'original main Pet Radio Cat stays seated for the entire story and keeps facial/tail effects',
    (tester) async {
      final shadows = debugDisableShadows;
      try {
        if (const bool.hasEnvironment('CAT_SEATED_CAPTURE_DIR')) {
          debugDisableShadows = false;
        }
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final story = parsePreviewStories(
          index,
          jsonEncode(catalog()),
          'sad',
        ).first.toPreviewCard();
        const realRoot = String.fromEnvironment('YORISOI_REAL_AUDIO_ROOT');
        LocalStoryAudio source;
        SpeechEnvelope envelope;
        if (realRoot.isNotEmpty) {
          final raw = File('$realRoot/manifest.json').readAsStringSync();
          source = LocalStoryAudio.fromManifest(raw, story);
          final row = (jsonDecode(raw)['stories'] as List).singleWhere(
            (r) => r['storyId'] == story.storyId,
          );
          final path = '$realRoot/${row['audioFile']}';
          envelope = SpeechEnvelope.parse(
            File(path.replaceFirst(RegExp(r'\.wav$'), '.envelope.json'))
                .readAsStringSync(),
            source.audioHash,
          );
        } else {
          source = LocalStoryAudio(
            uri: Uri.parse('http://127.0.0.1:8895/seated-test.wav'),
            duration: const Duration(seconds: 165),
            credit: 'VOICEVOX:TEST_ONLY',
            contentHash: 'a' * 64,
            audioHash: 'b' * 64,
          );
          envelope = SpeechEnvelope(
            40,
            180000,
            List.generate(4500, (i) => [0.0, .3, .9][i % 3]),
          );
        }
        final audio = FakeAudio()..duration = source.duration;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light.copyWith(
              textTheme: AppTheme.light.textTheme.apply(
                fontFamily: 'Zen Maru Gothic',
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: false),
              child: child!,
            ),
            home: RepaintBoundary(
              key: _capture,
              child: PetRadioPreviewScreen(
                story: story,
                playerFactory: () => audio,
                audioLoader: (_) async => source,
                envelopeLoader: (_) async => envelope,
              ),
            ),
          ),
        );
        await tester.runAsync(() async {
          final context = tester.element(find.byType(CatSpeechPortrait));
          for (final asset in [
            catPortraitAsset,
            catRoomBackgroundAsset,
            '${catRoomCompleteAssets}seated_tail.png',
            '${catRoomCompleteAssets}seated_body.png',
          ]) {
            await precacheImage(AssetImage(asset), context);
          }
        });
        for (var i = 0; i < 500 && face(tester).source == null; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2)),
          );
        }
        expect(face(tester).source, isNotNull);
        expect(find.byType(CatRoomWalker), findsNothing);
        expect(
          tester
              .widget<CatRadioRoomView>(find.byType(CatRadioRoomView))
              .walkingEnabled,
          false,
        );
        final portrait = find.byType(CatSpeechPortrait);
        final originalState = tester.state(portrait);
        final rect = tester.getRect(
          find.byKey(const Key('cat-room-portrait-layer')),
        );
        await tester.tap(find.byKey(const Key('preview-audio-toggle')));
        await tester.pump();
        var sawBlink = false, sawGaze = false, sawTail = false;
        var minBreath = 2.0, maxBreath = 0.0;
        final mouths = <MouthState>{};
        final duration = source.duration.inMilliseconds;
        for (var ms = 0; ms <= duration; ms += 100) {
          audio.positions.add(Duration(milliseconds: ms));
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.byType(CatRoomWalker), findsNothing);
          expect(
            tester.getRect(find.byKey(const Key('cat-room-portrait-layer'))),
            rect,
          );
          expect(tester.state(portrait), same(originalState));
          expect(find.byKey(const Key('cat-room-action-layer')), findsNothing);
          for (final pose in ['walking', 'standing', 'yarn', 'jump', 'curl']) {
            expect(find.byKey(Key('cat-room-$pose-sprite')), findsNothing);
          }
          final painter = face(tester);
          mouths.add(painter.mouth);
          sawBlink |= painter.blink > .1;
          sawGaze |= painter.gaze.distance > 1;
          final breathing = tester
              .widget<Transform>(
                find.descendant(
                  of: portrait,
                  matching: find.byWidgetPredicate(
                    (w) =>
                        w is Transform &&
                        w.child is Stack &&
                        w.alignment == Alignment.bottomCenter,
                  ),
                ),
              )
              .transform
              .entry(1, 1);
          if (breathing < minBreath) minBreath = breathing;
          if (breathing > maxBreath) maxBreath = breathing;
          sawTail |= find
              .image(AssetImage('${catRoomCompleteAssets}seated_tail.png'))
              .evaluate()
              .isNotEmpty;
          if (ms <= 18000 && ms % 500 == 0) await capture(tester, ms ~/ 500);
        }
        expect(mouths, containsAll(MouthState.values));
        expect(sawBlink, true);
        expect(sawGaze, true);
        expect(sawTail, true);
        expect(minBreath, lessThan(.997));
        expect(maxBreath, greaterThan(1.003));
        await tester.tap(find.byKey(const Key('preview-audio-toggle')));
        await tester.pump();
        expect(face(tester).mouth, MouthState.closed);
        audio.processingState = ProcessingState.completed;
        audio.states.add(PlayerState(false, ProcessingState.completed));
        await tester.pump();
        expect(face(tester).mouth, MouthState.closed);
        expect(
          tester.getRect(find.byKey(const Key('cat-room-portrait-layer'))),
          rect,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(audio.calls.last, 'dispose');
        expect(tester.takeException(), isNull);
      } finally {
        debugDisableShadows = shadows;
      }
    },
  );
}
