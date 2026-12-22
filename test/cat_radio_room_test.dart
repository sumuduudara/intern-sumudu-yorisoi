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
import 'package:yorisoi/presentation/widgets/stories/rabbit_room_effects.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_room_view.dart';

import 'package:yorisoi/presentation/widgets/stories/cat_room_effects.dart';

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
  if (find.byType(CatRadioRoomView).evaluate().isNotEmpty && !failLoad) {
    await tester.runAsync(() async {
      final context = tester.element(find.byType(CatRadioRoomView));
      for (final asset in [
        catRoomBackgroundAsset,
        catPortraitAsset,
        '${catRoomCompleteAssets}seated_body.png',
        '${catRoomCompleteAssets}seated_tail.png',
      ]) {
        await precacheImage(AssetImage(asset), context);
      }
    });
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
  return audio;
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'seated portrait preserves idle phase through background, reduced=$reduced',
      (tester) async {
        await openRoom(tester, reduced: reduced);
        final portrait = find.byType(CatSpeechPortrait);
        final idle =
            tester
                    .widget<AnimatedBuilder>(
                      find
                          .descendant(
                            of: portrait,
                            matching: find.byType(AnimatedBuilder),
                          )
                          .first,
                    )
                    .animation
                as AnimationController;
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        final phase = idle.value;
        if (!reduced) expect(phase, greaterThan(0));
        final binding = tester.binding;
        addTearDown(
          () =>
              binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        expect(idle.isAnimating, false);
        await tester.pump(const Duration(seconds: 4));
        expect(idle.value, phase);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump(const Duration(seconds: 15));
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(idle.value, closeTo(phase, .0001));
        expect(idle.isAnimating, !reduced);
        await tester.pump(const Duration(milliseconds: 180));
        expect(idle.value, closeTo(phase + (reduced ? 0 : .01), .0001));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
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
    'original Cat room background covers the player and all controls fit without overlap',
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
      expect(scene.height, 844);
      expect(scene.top, 0);
      expect(character.height, closeTo(390 * .36 * 240 / 183, .01));
      final shadow = tester.getRect(
        find.byKey(const Key('cat-seated-contact-shadow')),
      );
      expect(
        shadow,
        character,
      ); // Same reference space; no detached shadow layer.
      for (var paw = 0; paw < 2; paw++) {
        final contact =
            character.topLeft +
            CatSeatedContactShadow.contactAt(paw, character.size);
        expect(contact.dy / scene.height * 1536, greaterThan(915));
      }
      expect(character.width, lessThan(220));
      expect(character.bottom, lessThan(scene.bottom));
      final card = tester.getRect(
        find.byKey(const Key('cat-final-audio-card')),
      );
      expect(card.bottom, lessThanOrEqualTo(scene.bottom - 12));
      expect(card.top - character.bottom, closeTo(6, .001));
      expect(toggle.top, greaterThan(card.top));
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('cat-room-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0);
      expect(toggle.bottom, lessThanOrEqualTo(844));
      expect(toggle.size, const Size(72, 72));
      expect(
        find.byType(CatSpeechPortrait, skipOffstage: false),
        findsOneWidget,
      );
      // Furniture/toys already exist in the original PNG: never double them.
      expect(find.byKey(const Key('cat-room-bed')), findsNothing);
      expect(find.byKey(const Key('cat-room-chair')), findsNothing);
      expect(find.byKey(const Key('cat-room-ball')), findsNothing);
      expect(find.byKey(const Key('cat-room-foreground-layer')), findsNothing);
      final background = tester.widget<Image>(
        find.byKey(const Key('cat-radio-room-background')),
      );
      expect(background.fit, BoxFit.cover);
      expect(
        tester.getRect(find.byKey(const Key('cat-radio-room-background'))),
        scene,
      );
      expect(
        find.byType(CatRoomWalker),
        findsNothing,
        reason: 'No legacy traversal rig may be mounted by the seated room.',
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

  test('original fairy lights fade visibly and loop without color jumps', () {
    for (var bulb = 0; bulb < CatRoomEffects.bulbs.length; bulb++) {
      expect(
        CatRoomEffects.lightColorAt(bulb, 0),
        CatRoomEffects.lightColorAt(bulb, 60),
      );
      expect(
        CatRoomEffects.lightOpacityAt(bulb, 0),
        closeTo(CatRoomEffects.lightOpacityAt(bulb, 60), .000001),
      );
      final values = [
        for (var t = 0; t < 60; t++)
          CatRoomEffects.lightOpacityAt(bulb, t.toDouble()),
      ];
      expect(
        values.reduce((a, b) => a > b ? a : b) -
            values.reduce((a, b) => a < b ? a : b),
        greaterThan(.4),
      );
      expect(
        CatRoomEffects.lightColorAt(bulb, 0),
        isNot(CatRoomEffects.lightColorAt(bulb, 12)),
      );
      final offFrames = [
        for (var f = 0; f < 1200; f++)
          CatRoomEffects.lightOpacityAt(bulb, f * .05) == 0,
      ];
      var longestOff = 0, run = 0;
      for (final off in offFrames) {
        run = off ? run + 1 : 0;
        if (run > longestOff) longestOff = run;
      }
      expect(longestOff * .05, greaterThan(1.8));
      expect(values, contains(0));
      expect(
        [
          for (var frame = 0; frame < 240; frame++)
            (CatRoomEffects.lightOpacityAt(bulb, frame * .05) -
                    CatRoomEffects.lightOpacityAt(bulb + 1, frame * .05))
                .abs(),
        ].any((difference) => difference > .3),
        true,
        reason: 'Neighbours must not switch in lockstep.',
      );
      for (var frame = 0; frame < 120; frame++) {
        final t = frame * .05;
        expect(
          (CatRoomEffects.lightOpacityAt(bulb, t + .05) -
                  CatRoomEffects.lightOpacityAt(bulb, t))
              .abs(),
          lessThan(.036),
        );
      }
    }
  });

  testWidgets(
    'fairy lights target original bulb pixels with the same cover transform',
    (tester) async {
      await tester.runAsync(() async {
        final data = await rootBundle.load(catRoomBackgroundAsset);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        try {
          expect(
            Size(image.width.toDouble(), image.height.toDouble()),
            CatRoomEffects.artworkSize,
          );
          final pixels = (await image.toByteData())!.buffer.asUint8List();
          for (var i = 0; i < CatRoomEffects.bulbs.length; i++) {
            final bulb = CatRoomEffects.bulbs[i];
            final at = (bulb.dy.round() * image.width + bulb.dx.round()) * 4;
            expect(pixels[at], greaterThan(245));
            expect(pixels[at + 1], greaterThan(240));
            for (final size in [const Size(390, 844), const Size(320, 640)]) {
              final scale = size.height / image.height;
              final expected = Offset(
                (bulb.dx - image.width / 2) * scale + size.width / 2,
                bulb.dy * scale,
              );
              expect(
                (CatRoomEffects.bulbCenter(i, size) - expected).distance,
                lessThan(.001),
              );
            }
          }
        } finally {
          image.dispose();
        }
      });
    },
  );

  for (final size in [
    const Size(320, 640),
    const Size(390, 740),
    const Size(1440, 812),
  ]) {
    testWidgets('all Cat controls fit in $size without scrolling', (
      tester,
    ) async {
      await openRoom(tester, size: size);
      final scene = tester.getRect(
        find.byKey(const Key('cat-radio-room-scene')),
      );
      final cat = tester.getRect(
        find.byKey(const Key('cat-room-portrait-layer')),
      );
      final card = tester.getRect(
        find.byKey(const Key('cat-final-audio-card')),
      );
      expect(scene.width, size.width.clamp(0, 390));
      expect(scene.height, size.height);
      expect(card.top - cat.bottom, closeTo(6, .001));
      // The original cushion ends near source y=900; front soles must land
      // on the carpet beyond it, even in the shorter desktop viewport.
      if (size.height >= 740) {
        for (var paw = 0; paw < 2; paw++) {
          final contact =
              cat.topLeft + CatSeatedContactShadow.contactAt(paw, cat.size);
          final sourceY = contact.dy / scene.height * 1536;
          expect(sourceY, greaterThan(915));
          expect(contact.dy, lessThan(card.top));
        }
      }
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('cat-room-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0);
      for (final key in [
        'pet-radio-back',
        'pet-radio-home',
        'preview-audio-toggle',
        'preview-audio-seek',
      ]) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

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
      expect(tester.getSize(toggle).shortestSide, greaterThanOrEqualTo(48));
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
