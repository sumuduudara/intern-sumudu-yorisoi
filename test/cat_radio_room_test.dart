import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/theme/app_theme.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_radio_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_walker.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_design.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_room_effects.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_room_view.dart';

import 'cat_room_walker_test.dart' show diagnostic;

import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

const _captureKey = Key('cat-room-test-capture');

Future<FakeAudio> openRoom(
  WidgetTester tester, {
  EmotionCategory emotion = EmotionCategory.sad,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool failLoad = false,
  bool reduced = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final audio = FakeAudio();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: RepaintBoundary(key: _captureKey, child: child!),
      ),
      home: PetRadioPreviewScreen(
        story: storyFixture(
          emotion: emotion,
          active: false,
          approved: false,
          audioReady: false,
        ),
        playerFactory: () => audio,
        audioLoader: (_) async {
          if (failLoad) throw const FormatException();
          return LocalStoryAudio(
            uri: Uri.parse('http://127.0.0.1:8895/test-only.wav'),
            duration: const Duration(seconds: 150),
            credit: 'VOICEVOX:ずんだもん',
            contentHash: 'a' * 64,
            audioHash: 'b' * 64,
          );
        },
      ),
    ),
  );
  final isCat = find.byType(CatRoomWalker).evaluate().isNotEmpty;
  if (isCat && !failLoad) {
    await tester.runAsync(() async {
      final context = tester.element(find.byType(PetRadioPreviewScreen));
      for (final asset in [
        catRoomBackgroundAsset,
        catPortraitAsset,
        ...catRoomActivityAssets,
      ]) {
        await precacheImage(AssetImage(asset), context);
      }
    });
    for (
      var i = 0;
      i < 200 && !diagnostic<bool>(tester, 'roomAssetsReady');
      i++
    ) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    expect(diagnostic<bool>(tester, 'roomAssetsReady'), true);
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
  return audio;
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
    'final Cat reference keeps separate artwork and a rounded vertical player',
    (tester) async {
      // Render normal elevation for the optional visual review artifact.
      final previousShadows = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = previousShadows);
      await openRoom(tester);
      final scene = tester.getRect(
        find.byKey(const Key('cat-radio-room-scene')),
      );
      final character = tester.getRect(
        find.byKey(const Key('cat-radio-room-character')),
      );
      final toggle = tester.getRect(
        find.byKey(const Key('preview-audio-toggle')),
      );
      expect(scene.width, 390);
      expect(scene.height, closeTo(390 / catSceneAspect, .001));
      expect(scene.top, 0);
      expect(character.height, lessThan(180));
      expect(character.width, lessThan(220));
      expect(character.bottom, lessThan(scene.bottom));
      expect(toggle.top, greaterThanOrEqualTo(scene.bottom));
      expect(toggle.bottom, lessThanOrEqualTo(844));
      expect(toggle.size, const Size(72, 72));
      expect(
        find.byType(CatSpeechPortrait, skipOffstage: false),
        findsOneWidget,
      );
      // Room furniture must remain visible independently of animation loading.
      expect(find.byKey(const Key('cat-room-bed')), findsOneWidget);
      expect(find.byKey(const Key('cat-room-chair')), findsOneWidget);
      expect(find.byKey(const Key('cat-room-ball')), findsOneWidget);
      expect(
        find.byKey(const Key('cat-room-foreground-layer')),
        findsOneWidget,
      );
      final background = tester.widget<Image>(
        find.byKey(const Key('cat-radio-room-background')),
      );
      expect(
        (background.image as AssetImage).assetName,
        catRoomBackgroundAsset,
      );
      expect(
        find.image(const AssetImage(catPortraitAsset), skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('VOICEVOX:ずんだもん'), findsOneWidget);
      expect(find.text('ローカル音声テスト（未承認・公開不可）'), findsOneWidget);
      expect(find.byKey(const Key('pet-radio-back')), findsOneWidget);
      expect(find.byKey(const Key('pet-radio-home')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Optional local visual artifact, never an app feature or published story.
      const screenshot = String.fromEnvironment('CAT_ROOM_PREVIEW_CAPTURE');
      if (screenshot.isNotEmpty) {
        await tester.runAsync(() async {
          final context = tester.element(find.byType(PetRadioPreviewScreen));
          await precacheImage(
            const AssetImage(catRoomBackgroundAsset),
            context,
          );
          if (context.mounted) {
            await precacheImage(const AssetImage(catPortraitAsset), context);
          }
        });
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(_captureKey),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(screenshot).parent.create(recursive: true);
          await File(screenshot).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      // Flutter checks debug invariants before test tearDown callbacks run.
      debugDisableShadows = previousShadows;
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('narrow Cat room wraps and scrolls at text scale $scale', (
      tester,
    ) async {
      await openRoom(tester, size: const Size(320, 640), textScale: scale);
      expect(tester.takeException(), isNull);
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      await tester.ensureVisible(toggle);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(toggle).bottom, lessThanOrEqualTo(640));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets(
    'compact Cat controls retain play, pause, seek and completed replay',
    (tester) async {
      final audio = await openRoom(tester);
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.playing, isTrue);
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.playing, isFalse);
      tester
          .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
          .onChanged!(45000);
      await tester.pump();
      expect(audio.calls.last, 'seek:45');
      audio.processingState = ProcessingState.completed;
      audio.states.add(PlayerState(false, ProcessingState.completed));
      await tester.pump();
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.calls.sublist(audio.calls.length - 3), [
        'pause',
        'seek:0',
        'play',
      ]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(audio.calls.last, 'dispose');
    },
  );

  testWidgets('Cat audio failure preserves room and disables playback', (
    tester,
  ) async {
    final audio = await openRoom(tester, failLoad: true);
    expect(find.byType(CatRadioRoomView), findsOneWidget);
    expect(find.text('このお話の未承認ローカル音声は準備中です。'), findsOneWidget);
    expect(audio.calls, isEmpty);
    expect(
      tester
          .widget<FloatingActionButton>(
            find.byKey(const Key('preview-audio-toggle')),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final emotion in [
    EmotionCategory.anxious,
    EmotionCategory.happy,
    EmotionCategory.calm,
  ]) {
    testWidgets('$emotion keeps its original room and control size', (
      tester,
    ) async {
      await openRoom(tester, emotion: emotion, size: const Size(390, 1000));
      expect(find.byType(CatRadioRoomView), findsNothing);
      final roomType = switch (emotion) {
        EmotionCategory.anxious => RabbitGardenBackground,
        EmotionCategory.happy => DogRoomBackdrop,
        EmotionCategory.calm => DolphinRoomBackdrop,
        _ => throw StateError('Unexpected test emotion'),
      };
      expect(find.byType(roomType), findsOneWidget);
      final asset = switch (emotion) {
        EmotionCategory.anxious => rabbitGardenAsset,
        EmotionCategory.happy => dogRoomBackgroundAsset,
        EmotionCategory.calm => dolphinRoomBackgroundAsset,
        _ => throw StateError('Unexpected test emotion'),
      };
      // Keep the exact artwork assertion even after the room replaces its
      // fallback Image with an animated painter using the decoded same PNG.
      final fallback = find.image(AssetImage(asset));
      if (fallback.evaluate().isNotEmpty) {
        expect(fallback, findsOneWidget);
      } else {
        final paints = tester.widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(roomType),
            matching: find.byType(CustomPaint),
          ),
        );
        final source = paints
            .map(
              (paint) => switch (paint.painter) {
                RabbitGardenBackgroundPainter p => p.image,
                DogRoomPainter p => p.image,
                DolphinOceanPainter p => p.image,
                _ => null,
              },
            )
            .whereType<ui.Image>()
            .single;
        await tester.runAsync(() async {
          final data = await rootBundle.load(asset);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(),
          );
          final expected = (await codec.getNextFrame()).image;
          codec.dispose();
          try {
            final actualBytes = await source.toByteData();
            final expectedBytes = await expected.toByteData();
            expect(
              listEquals(
                actualBytes!.buffer.asUint8List(),
                expectedBytes!.buffer.asUint8List(),
              ),
              isTrue,
              reason: 'The rendered room must use the original PNG pixels',
            );
          } finally {
            expected.dispose();
          }
        });
      }
      expect(
        tester.getSize(find.byKey(const Key('preview-audio-toggle'))),
        emotion == EmotionCategory.calm
            ? const Size(72, 72)
            : const Size(80, 80),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
}
