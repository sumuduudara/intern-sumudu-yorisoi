import 'dart:io';
import 'dart:async';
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
import 'package:yorisoi/presentation/widgets/stories/dolphin_original_body.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_radio_layers.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_room_view.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_speech_portrait.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

const _capture = Key('dolphin-room-capture');
DolphinOriginalBodyPainter body(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<DolphinOriginalBodyPainter>()
    .single;
DolphinOceanPainter ocean(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<DolphinOceanPainter>()
    .single;

Future<FakeAudio> openRoom(WidgetTester tester, {bool reduced = false}) async {
  tester.view.physicalSize = const Size(390, 844);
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
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: RepaintBoundary(
        key: _capture,
        child: PetRadioPreviewScreen(
          story: storyFixture(
            emotion: EmotionCategory.calm,
            active: false,
            approved: false,
            audioReady: false,
          ),
          playerFactory: () => audio,
          audioLoader: (_) async => LocalStoryAudio(
            uri: Uri.parse('http://127.0.0.1:8895/test.wav'),
            duration: const Duration(seconds: 150),
            credit: 'VOICEVOX:白上虎太郎',
            contentHash: 'a' * 64,
            audioHash: 'b' * 64,
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 1500; i++) {
    await tester.pump();
    final p = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter);
    if (p.any((p) => p is DolphinOceanPainter) &&
        (reduced || p.any((p) => p is DolphinOriginalBodyPainter)) &&
        p.any((p) => p is DolphinRadioPainter)) {
      return audio;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  final gif = tester
      .state(find.byType(DolphinOriginalBody))
      .toDiagnosticsNode()
      .toStringDeep();
  fail(
    'Original facial layers, ocean and original Dolphin artwork must load. $gif',
  );
}

Future<void> capture(WidgetTester tester, int i) async {
  const output = String.fromEnvironment('DOLPHIN_ROOM_CAPTURE_DIR');
  if (output.isEmpty) return;
  await tester.runAsync(() async {
    final b = tester.renderObject<RenderRepaintBoundary>(find.byKey(_capture));
    final image = await b.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(output).create(recursive: true);
    await File('$output/frame-${i.toString().padLeft(4, '0')}.png')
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

  testWidgets(
    'original Radio route uses the larger original Dolphin and retains transport/face',
    (tester) async {
      final previousShadows = debugDisableShadows;
      try {
        debugDisableShadows = false;
        final audio = await openRoom(tester);
        final portrait = tester.getRect(find.byType(DolphinSpeechPortrait));
        expect(portrait.height, 288);
        expect(portrait.width / portrait.height, closeTo(381 / 660, .0001));
        expect(portrait.left, greaterThan(8));
        expect(portrait.right, lessThan(382));
        final toggle = find.byKey(const Key('preview-audio-toggle'));
        expect(
          tester.widget<FloatingActionButton>(toggle).shape,
          isA<CircleBorder>(),
        );
        expect(tester.getSize(toggle), const Size(72, 72));
        expect(
          tester
              .widget<Container>(find.byKey(const Key('dolphin-audio-card')))
              .padding,
          const EdgeInsets.all(18),
        );
        await tester.tap(toggle);
        await tester.pump();
        expect(audio.calls.last, 'play');
        final seen = <double>{};
        const recording = bool.hasEnvironment('DOLPHIN_ROOM_CAPTURE_DIR');
        for (var i = 0; i < (recording ? 120 : 40); i++) {
          await tester.pump(const Duration(milliseconds: 100));
          seen.add(body(tester).time);
          expect(find.byType(DolphinSpeechPortrait), findsOneWidget);
          expect(
            tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('dolphin-mouth-closed')),
                )
                .painter,
            isA<DolphinRadioPainter>(),
          );
          await capture(tester, i);
          expect(tester.takeException(), isNull);
        }
        expect(seen.length, greaterThan(10));
        expect(
          tester
              .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
              .activeColor,
          dolphinRoomBlue,
        );
        await tester.tap(toggle);
        await tester.pump();
        expect(audio.calls.last, 'pause');
        tester
            .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
            .onChanged!(45000);
        await tester.pump();
        expect(audio.calls.last, 'seek:45');
        expect(find.byKey(const Key('pet-radio-back')), findsOneWidget);
        expect(find.byKey(const Key('pet-radio-home')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(audio.calls.last, 'dispose');
      } finally {
        debugDisableShadows = previousShadows;
      }
    },
  );

  testWidgets(
    'reduced motion keeps the complete original portrait and static ocean',
    (tester) async {
      await openRoom(tester, reduced: true);
      await tester.pump(const Duration(seconds: 2));
      expect(ocean(tester).progress, 0);
      expect(find.byKey(const Key('dolphin-original-body')), findsNothing);
      expect(
        find.byKey(const ValueKey('dolphin-mouth-closed')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'hidden room suspends original Dolphin/ocean and resumes without a time jump',
    (tester) async {
      await openRoom(tester);
      await tester.pump(const Duration(milliseconds: 200));
      final time = body(tester).time, progress = ocean(tester).progress;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 5));
      expect(body(tester).time, time);
      expect(ocean(tester).progress, progress);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(body(tester).time - time, closeTo(.18, .001));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'original body coexists with unchanged speaking, blinking and pause reset',
    (tester) async {
      late DolphinRadioLayers layers;
      await tester.runAsync(() async {
        layers = await DolphinRadioLayers.load();
      });
      final positions = StreamController<Duration>.broadcast(sync: true);
      final states = StreamController<PlayerState>.broadcast(sync: true);
      await tester.pumpWidget(
        MaterialApp(
          home: DolphinSpeechPortrait(
            envelope: SpeechEnvelope(40, 60000, List.filled(1500, .9)),
            positions: positions.stream,
            states: states.stream,
            layersLoader: () async => layers,
            composeBody: (portrait) => DolphinOriginalBody(portrait: portrait),
          ),
        ),
      );
      for (var i = 0; i < 1500; i++) {
        await tester.pump();
        if (find
                .byKey(const Key('dolphin-original-body'))
                .evaluate()
                .isNotEmpty &&
            find
                .byKey(const ValueKey('dolphin-mouth-closed'))
                .evaluate()
                .isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      states.add(PlayerState(true, ProcessingState.ready));
      positions.add(const Duration(seconds: 10));
      var blinkMax = 0.0;
      final times = <double>{};
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        final face = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.painter)
            .whereType<DolphinRadioPainter>()
            .single;
        if (face.blink > blinkMax) blinkMax = face.blink;
        times.add(body(tester).time);
      }
      expect(blinkMax, greaterThan(.9));
      expect(times.length, greaterThan(10));
      expect(find.byKey(const ValueKey('dolphin-mouth-open')), findsOneWidget);
      states.add(PlayerState(false, ProcessingState.ready));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('dolphin-mouth-closed')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await positions.close();
      await states.close();
    },
  );
}
