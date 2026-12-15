import 'dart:async';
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
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_room_effects.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_speech_portrait.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

const _captureKey = Key('rabbit-room-capture');

RabbitSeatedPainter bodyPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<RabbitSeatedPainter>()
    .single;

RabbitGardenBackgroundPainter backgroundPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<RabbitGardenBackgroundPainter>()
    .single;

Future<void> loadArtwork(WidgetTester tester) async {
  for (var i = 0; i < 300; i++) {
    await tester.pump();
    final painters = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
    if (painters.any((p) => p.painter is RabbitSeatedPainter) &&
        painters.any((p) => p.painter is RabbitGardenBackgroundPainter)) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
  fail('Original Rabbit and garden assets must be decoded.');
}

Future<void> capture(WidgetTester tester, int frame) async {
  const output = String.fromEnvironment('RABBIT_ROOM_CAPTURE_DIR');
  if (output.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_captureKey),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(output).create(recursive: true);
    await File('$output/frame-${frame.toString().padLeft(4, '0')}.png')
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

  test('independent ears and tail stay connected to a fixed seated body', () {
    const fixed = [
      Offset(45, 40),
      Offset(46, 79),
      Offset(35, 100),
      Offset(45, 130),
      Offset(27, 156),
      Offset(69, 153),
    ];
    for (var i = 0; i <= 120; i++) {
      final t = i * .05;
      for (final p in fixed) {
        expect(RabbitSeatedPainter.pointAt(p, t), p);
      }
      // Smooth non-inverted local mesh: no gaps or folded triangles.
      for (var y = 0; y < 160; y += 2) {
        for (var x = 0; x < 92; x += 2) {
          final a = RabbitSeatedPainter.pointAt(
            Offset(x.toDouble(), y.toDouble()),
            t,
          );
          final b = RabbitSeatedPainter.pointAt(
            Offset(x + 2.0, y.toDouble()),
            t,
          );
          final c = RabbitSeatedPainter.pointAt(
            Offset(x.toDouble(), y + 2.0),
            t,
          );
          final ab = b - a;
          final ac = c - a;
          expect(ab.dx * ac.dy - ab.dy * ac.dx, greaterThan(0));
        }
      }
    }
    const left = Offset(12, 8), right = Offset(85, 30), tail = Offset(5, 135);
    expect(RabbitSeatedPainter.pointAt(left, 1), isNot(left));
    expect(RabbitSeatedPainter.pointAt(right, 1), isNot(right));
    expect(RabbitSeatedPainter.pointAt(tail, 1), isNot(tail));
    for (final p in [left, right, tail]) {
      expect(
        (RabbitSeatedPainter.pointAt(p, 6) - p).distance,
        lessThan(.00001),
      );
      expect(
        (RabbitSeatedPainter.pointAt(p, 1.01) -
                RabbitSeatedPainter.pointAt(p, 1))
            .distance,
        lessThan(.1),
      );
    }
  });

  test(
    'original cloud pixels drift, flower heads sway, roots stay grounded',
    () {
      const cloud = Offset(.3, .08), bloom = Offset(.12, .88);
      expect(
        RabbitGardenBackgroundPainter.pointAt(cloud, .125),
        cloud, // Clouds now move as original rigid layers, not a sky warp.
      );
      expect(
        (RabbitGardenBackgroundPainter.pointAt(bloom, .03) - bloom).distance,
        greaterThan(.001),
      );
      for (final p in [
        const Offset(.5, .65),
        const Offset(.5, 1),
        const Offset(.12, .99),
      ]) {
        expect(
          (RabbitGardenBackgroundPainter.pointAt(p, .04) - p).distance,
          lessThan(.0001),
        );
      }
      expect(RabbitGardenBackgroundPainter.pointAt(cloud, 0), cloud);
      expect(
        (RabbitGardenBackgroundPainter.pointAt(cloud, 1) - cloud).distance,
        lessThan(.00001),
      );
    },
  );

  testWidgets(
    'real Rabbit route keeps controls and seated scale while garden moves',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = FakeAudio();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: _captureKey,
            child: PetRadioPreviewScreen(
              story: storyFixture(
                emotion: EmotionCategory.anxious,
                active: false,
                approved: false,
                audioReady: false,
              ),
              playerFactory: () => audio,
              audioLoader: (_) async => LocalStoryAudio(
                uri: Uri.parse('http://127.0.0.1:8895/test-only.wav'),
                duration: const Duration(seconds: 150),
                credit: 'VOICEVOX:雨晴はう',
                contentHash: 'a' * 64,
                audioHash: 'b' * 64,
              ),
            ),
          ),
        ),
      );
      await loadArtwork(tester);
      final body = tester.getRect(find.byType(RabbitSpeechPortrait));
      expect(body.height, 240);
      final before = bodyPainter(tester).time;
      final gardenBefore = backgroundPainter(tester).progress;
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.calls.last, 'play');
      const record = bool.hasEnvironment('RABBIT_ROOM_CAPTURE_DIR');
      final count = record ? 240 : 4;
      var bodyMoved = false;
      var gardenMoved = false;
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        bodyMoved |= bodyPainter(tester).time != before;
        gardenMoved |= backgroundPainter(tester).progress != gardenBefore;
        await capture(tester, i);
        expect(tester.getRect(find.byType(RabbitSpeechPortrait)), body);
        expect(tester.takeException(), isNull);
      }
      expect(bodyMoved, isTrue);
      expect(gardenMoved, isTrue);
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.calls.last, 'pause');
      expect(find.byKey(const Key('pet-radio-home')), findsOneWidget);
      expect(find.byKey(const Key('pet-radio-back')), findsOneWidget);
      expect(find.byKey(const Key('preview-audio-seek')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(audio.calls.last, 'dispose');
    },
  );

  testWidgets(
    'reduced motion, hidden lifecycle and ticker mode freeze Rabbit wind',
    (tester) async {
      Future<void> build({bool reduced = false, bool ticking = true}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: TickerMode(
                enabled: ticking,
                child: const SizedBox(
                  width: 390,
                  height: 844,
                  child: Stack(
                    children: [
                      Positioned.fill(child: RabbitGardenBackground()),
                      Positioned.fill(child: RabbitRoomEffects()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 200; i++) {
          await tester.pump();
          if (tester
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .any((p) => p.painter is RabbitGardenBackgroundPainter)) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 3)),
          );
        }
      }

      await build();
      await tester.pump(const Duration(seconds: 1));
      final active = backgroundPainter(tester).progress;
      expect(active, greaterThan(0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 2));
      expect(backgroundPainter(tester).progress, active);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(backgroundPainter(tester).progress, greaterThan(active));
      await build(ticking: false);
      final muted = backgroundPainter(tester).progress;
      await tester.pump(const Duration(seconds: 2));
      expect(backgroundPainter(tester).progress, muted);
      await build(reduced: true);
      await tester.pump(const Duration(seconds: 2));
      expect(backgroundPainter(tester).progress, 0);
      final effects = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<RabbitGardenPainter>()
          .single;
      expect(effects.progress, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Rabbit reduced motion keeps the original seated pixels and mouth closed',
    (tester) async {
      final positions = StreamController<Duration>.broadcast(sync: true);
      final states = StreamController<PlayerState>.broadcast(sync: true);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: RabbitSpeechPortrait(
              envelope: const SpeechEnvelope(40, 40, [1]),
              positions: positions.stream,
              states: states.stream,
            ),
          ),
        ),
      );
      states.add(PlayerState(true, ProcessingState.ready));
      for (var i = 0; i < 200; i++) {
        await tester.pump();
        if (tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .any((p) => p.painter is RabbitSeatedPainter)) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
      }
      await tester.pump(const Duration(seconds: 1));
      expect(bodyPainter(tester).time, 0);
      expect(find.byKey(const ValueKey('rabbit-mouth-closed')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await positions.close();
      await states.close();
    },
  );
}
