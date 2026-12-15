import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/app/theme/app_theme.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_seated_motion.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_speech_portrait.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

const _capture = Key('dog-room-capture');
DogSeatedPainter dog(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<DogSeatedPainter>()
    .single;
DogRoomPainter garden(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<DogRoomPainter>()
    .single;

Future<void> loadArtwork(WidgetTester tester) async {
  for (var i = 0; i < 400; i++) {
    await tester.pump();
    final p = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter);
    if (p.any((p) => p is DogSeatedPainter) &&
        p.any((p) => p is DogRoomPainter)) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
  fail('Original Dog textures must load.');
}

Future<void> saveFrame(WidgetTester tester, int index) async {
  const folder = String.fromEnvironment('DOG_ROOM_CAPTURE_DIR');
  if (folder.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_capture),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(folder).create(recursive: true);
    await File('$folder/frame-${index.toString().padLeft(4, '0')}.png')
        .writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

Future<FakeAudio> openDog(
  WidgetTester tester, {
  bool reduced = false,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final audio = FakeAudio();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light.copyWith(
        textTheme: AppTheme.light.textTheme.apply(
          fontFamily: 'Zen Maru Gothic',
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: RepaintBoundary(
        key: _capture,
        child: PetRadioPreviewScreen(
          story: storyFixture(
            emotion: EmotionCategory.happy,
            active: false,
            approved: false,
            audioReady: false,
          ),
          playerFactory: () => audio,
          audioLoader: (_) async => LocalStoryAudio(
            uri: Uri.parse('http://127.0.0.1:8895/test-only.wav'),
            duration: const Duration(seconds: 150),
            credit: 'VOICEVOX:†聖騎士 紅桜†',
            contentHash: 'a' * 64,
            audioHash: 'b' * 64,
          ),
        ),
      ),
    ),
  );
  await loadArtwork(tester);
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

  test(
    'Dog stays seated with an undistorted head tilt and no inverted mesh',
    () {
      for (var frame = 0; frame <= 120; frame++) {
        final t = frame / 10;
        const leftEye = Offset(44, 49), rightEye = Offset(83, 49);
        const nose = Offset(63, 58), mouth = Offset(63, 69);
        expect(
          (DogSeatedMotion.pointAt(leftEye, t) -
                  DogSeatedMotion.pointAt(rightEye, t))
              .distance,
          closeTo((leftEye - rightEye).distance, .000001),
          reason: 'Head tilt must not stretch the face.',
        );
        expect(
          (DogSeatedMotion.pointAt(nose, t) - DogSeatedMotion.pointAt(mouth, t))
              .distance,
          closeTo((nose - mouth).distance, .000001),
        );
        for (final p in [
          const Offset(50, 145),
          const Offset(80, 145),
          const Offset(65, 110),
        ]) {
          expect(DogSeatedMotion.pointAt(p, t), p);
        }
        for (var y = 0; y < 150; y += 2) {
          for (var x = 0; x < 130; x += 2) {
            final p = Offset(x.toDouble(), y.toDouble());
            final a = DogSeatedMotion.pointAt(p, t);
            final b = DogSeatedMotion.pointAt(p + const Offset(2, 0), t) - a;
            final c = DogSeatedMotion.pointAt(p + const Offset(0, 2), t) - a;
            expect(b.dx * c.dy - b.dy * c.dx, greaterThan(0));
          }
        }
      }
      for (final p in [
        const Offset(10, 55),
        const Offset(120, 55),
        const Offset(124, 95),
        const Offset(65, 40),
      ]) {
        expect((DogSeatedMotion.pointAt(p, .7) - p).distance, greaterThan(.1));
        expect((DogSeatedMotion.pointAt(p, 6) - p).distance, lessThan(.000001));
        expect(
          (DogSeatedMotion.pointAt(p, .71) - DogSeatedMotion.pointAt(p, .7))
              .distance,
          lessThan(.2),
        );
      }
      expect(
        DogRoomPainter.pointAt(const Offset(.3, .1), .125),
        const Offset(
          .3,
          .1,
        ), // Trees and sky stay fixed; clouds translate separately.
      );
      expect(
        DogRoomPainter.pointAt(const Offset(.3, .6), .125),
        const Offset(.3, .6),
      );
      expect(
        DogSeatedMotion.headAngle(1.5),
        closeTo(10 * math.pi / 180, .000001),
      );
      expect(
        DogSeatedMotion.headAngle(4.5),
        closeTo(-10 * math.pi / 180, .000001),
      );
      // The tail tip keeps precisely its previously approved independent wag.
      const tip = Offset(124, 95), root = Offset(105, 126);
      final delta = tip - root;
      final a = .11 * math.sin(1.5 * math.pi);
      final expected =
          root +
          Offset(
            delta.dx * math.cos(a) - delta.dy * math.sin(a),
            delta.dx * math.sin(a) + delta.dy * math.cos(a),
          );
      expect(
        (DogSeatedMotion.pointAt(tip, 1.5) - expected).distance,
        lessThan(.000001),
      );
    },
  );

  testWidgets(
    'actual Dog route retains controls, original scale and grounded seated position',
    (tester) async {
      final audio = await openDog(tester);
      final bounds = tester.getRect(find.byType(DogSpeechPortrait));
      expect(bounds.height, 240);
      expect(find.byType(DogRoomBackdrop), findsOneWidget);
      final initial = dog(tester).time;
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.calls.last, 'play');
      var moved = false;
      const recording = bool.hasEnvironment('DOG_ROOM_CAPTURE_DIR');
      for (var i = 0; i < (recording ? 120 : 6); i++) {
        await tester.pump(Duration(milliseconds: recording ? 200 : 100));
        moved |= dog(tester).time != initial;
        final face = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.painter)
            .whereType<DogFacePainter>()
            .single;
        expect(
          face.time,
          dog(tester).time,
          reason: 'Mouth/eyes and original head must share the same transform.',
        );
        expect(tester.getRect(find.byType(DogSpeechPortrait)), bounds);
        expect(tester.takeException(), isNull);
        await saveFrame(tester, i);
      }
      expect(moved, isTrue);
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.calls.last, 'pause');
      tester
          .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
          .onChanged!(45000);
      await tester.pump();
      expect(audio.calls.last, 'seek:45');
      expect(find.byKey(const Key('pet-radio-home')), findsOneWidget);
      expect(find.byKey(const Key('pet-radio-back')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(audio.calls.last, 'dispose');
    },
  );

  testWidgets(
    'sunbeams shimmer locally with soft intensity and no screen tint',
    (tester) async {
      await tester.runAsync(() async {
        final renders = <List<int>>[];
        for (final progress in [0.0, .05, .125]) {
          final recorder = ui.PictureRecorder();
          DogSunlightPainter(progress)
              .paint(Canvas(recorder), const Size(390, 844));
          final picture = recorder.endRecording();
          final image = await picture.toImage(390, 844);
          final raw = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          var painted = 0;
          for (var y = 0; y < 844; y++) {
            for (var x = 0; x < 390; x++) {
              final alpha = raw[(y * 390 + x) * 4 + 3];
              if (alpha > 0) painted++;
              if (y > 750) {
                expect(alpha, 0, reason: 'No full-screen color overlay.');
              }
              expect(
                alpha,
                lessThan(200),
                reason: 'Beams/dust remain translucent.',
              );
            }
          }
          expect(painted, greaterThan(10000));
          expect(painted, lessThan(390 * 844 * .8));
          renders.add(raw.toList());
          image.dispose();
          picture.dispose();
        }
        expect(renders[0], isNot(equals(renders[1])));
        expect(renders[1], isNot(equals(renders[2])));
      });
      for (var frame = 0; frame <= 600; frame++) {
        for (var beam = 0; beam < 3; beam++) {
          final value = DogSunlightPainter.intensityAt(frame / 600, beam);
          expect(value, inInclusiveRange(.04999, .10001));
          expect(
            (value - DogSunlightPainter.intensityAt((frame + 1) / 600, beam))
                .abs(),
            lessThan(.002),
          );
        }
      }
    },
  );

  testWidgets('Dog reduced motion freezes head, ears, tail, wind and blink', (
    tester,
  ) async {
    await openDog(tester, reduced: true);
    await tester.pump(const Duration(seconds: 2));
    expect(dog(tester).time, 0);
    expect(garden(tester).progress, 0);
    final face = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<DogFacePainter>()
        .single;
    expect(face.time, 0);
    expect(face.blink, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Dog backdrop stops offscreen and resumes without jumping', (
    tester,
  ) async {
    await openDog(tester);
    await tester.pump(const Duration(seconds: 1));
    final before = garden(tester).progress;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 2));
    expect(garden(tester).progress, before);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(garden(tester).progress, greaterThan(before));
    expect(garden(tester).progress - before, lessThan(.01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('narrow Dog room scrolls and wraps Japanese without overflow', (
    tester,
  ) async {
    await openDog(
      tester,
      size: const Size(320, 700),
      textScale: 1.8,
      reduced: true,
    );
    await tester.ensureVisible(find.byKey(const Key('preview-audio-toggle')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(dog(tester).time, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
