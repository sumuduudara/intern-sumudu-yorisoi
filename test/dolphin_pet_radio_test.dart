import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_radio_layers.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_speech_portrait.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';

import 'support/fake_story_repository.dart';

class _Audio implements PreviewAudioBackend {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final states = StreamController<PlayerState>.broadcast(sync: true);
  Uri? loaded;
  bool disposed = false;
  @override
  bool playing = false;
  @override
  ProcessingState get processingState => ProcessingState.ready;
  @override
  Duration? get duration => const Duration(seconds: 120);
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Future<void> load(Uri uri) async {
    loaded = uri;
  }

  @override
  Future<void> play() async {
    playing = true;
    states.add(PlayerState(true, processingState));
  }

  @override
  Future<void> pause() async {
    playing = false;
    states.add(PlayerState(false, processingState));
  }

  @override
  Future<void> seek(Duration position) async {
    positions.add(position);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await positions.close();
    await states.close();
  }
}

void main() {
  testWidgets(
    'existing Pet Radio routes a real story ID/revision to the approved debug Dolphin and retains transport',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final story = storyFixture(
            emotion: EmotionCategory.calm,
            active: false,
            approved: false,
            audioReady: false,
          ),
          audio = _Audio();
      final uri = Uri.parse(
        'http://127.0.0.1:8895/${story.storyId}/r001/test.wav',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PetRadioPreviewScreen(
            story: story,
            playerFactory: () => audio,
            audioLoader: (_) async => LocalStoryAudio(
              uri: uri,
              duration: const Duration(seconds: 120),
              credit: 'VOICEVOX:TEST_ONLY',
              contentHash: 'a' * 64,
              audioHash: 'b' * 64,
            ),
          ),
        ),
      );
      await tester.pump();
      for (
        var i = 0;
        i < 50 &&
            find
                .byKey(const ValueKey('dolphin-mouth-closed'))
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.byType(DolphinSpeechPortrait), findsOneWidget);
      expect(
        find.byKey(const ValueKey('dolphin-mouth-closed')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<CustomPaint>(
              find.byKey(const ValueKey('dolphin-mouth-closed')),
            )
            .painter,
        isA<DolphinRadioPainter>(),
      );
      expect(
        dolphinRadioBaseAsset,
        'assets/images/pets/dolphin_radio_base.png',
      );
      expect(find.text(story.title), findsOneWidget);
      expect(audio.loaded, uri);
      expect(story.humanApproved, isFalse);
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.playing, isTrue);
      await tester.tap(toggle);
      await tester.pump();
      expect(audio.playing, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(audio.disposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
