import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/development/dolphin_visemes.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';
import 'package:yorisoi/development/local_story_audio.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;
import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

class AutoplayAudio extends FakeAudio {
  bool reject = false;
  int attempts = 0;
  Completer<void>? firstAttempt;
  @override
  Future<void> play() async {
    attempts++;
    if (reject) throw StateError('NotAllowedError');
    await super.play();
    if (attempts == 1) await firstAttempt?.future;
  }
}

class DelayedStore extends MemoryAudioStore {
  final gate = Completer<String?>();
  @override
  Future<String?> read() => gate.future;
}

void main() {
  for (final emotion in [
    EmotionCategory.sad,
    EmotionCategory.anxious,
    EmotionCategory.happy,
    EmotionCategory.calm,
  ]) {
    testWidgets('autoplay starts before stalled sidecar for $emotion', (
      t,
    ) async {
      final settings = AudioPreferences(store: MemoryAudioStore());
      await settings.setAutoPlay(true);
      final p = AutoplayAudio();
      final sidecar = Completer<void>();
      var requested = false;
      Future<Never> stalledMetadata() async {
        requested = true;
        await sidecar.future;
        throw const FormatException('Invalid late animation metadata');
      }

      await open(
        t,
        p,
        settings,
        emotion: emotion,
        envelopeLoader: (_) => stalledMetadata(),
        dolphinVisemesLoader: (_) => stalledMetadata(),
      );
      expect(requested, isTrue);
      expect(sidecar.isCompleted, isFalse);
      expect(p.playing, isTrue);
      await t.pump(const Duration(seconds: 16));
      sidecar.complete();
      await t.pump();
      expect(p.playing, isTrue);
      expect(p.attempts, 1);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'Dolphin disposal cancels the deadline for pending phoneme timing',
    (t) async {
      final settings = AudioPreferences(store: MemoryAudioStore());
      await settings.setAutoPlay(true);
      final player = AutoplayAudio();
      final sidecar = Completer<DolphinVisemes?>();
      var requested = false;
      await open(
        t,
        player,
        settings,
        emotion: EmotionCategory.calm,
        dolphinVisemesLoader: (_) {
          requested = true;
          return sidecar.future;
        },
      );
      expect(requested, isTrue);
      expect(player.playing, isTrue);
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(player.calls.last, 'dispose');
      expect(sidecar.isCompleted, isFalse);
    },
  );

  for (final scenario in ['reset', 'manual', 'replace', 'dispose']) {
    testWidgets('optimistic playing flag and late refusal: $scenario', (
      t,
    ) async {
      final settings = AudioPreferences(store: MemoryAudioStore());
      await settings.setAutoPlay(true);
      final p = AutoplayAudio()..firstAttempt = Completer<void>();
      final sidecar = Completer<SpeechEnvelope>();
      await open(t, p, settings, sidecar: sidecar);
      expect(p.playing, isTrue);
      final toggle = find.byKey(const Key('preview-audio-toggle'));
      final next = AutoplayAudio();
      if (scenario == 'manual') {
        await t.tap(toggle);
        await t.pump();
        expect(p.playing, isFalse);
        await t.tap(toggle);
        await t.pump();
      } else if (scenario == 'replace') {
        await open(t, next, settings, number: 2);
      } else if (scenario == 'dispose') {
        await t.pumpWidget(const SizedBox());
      }
      p.firstAttempt!.completeError(StateError('NotAllowedError'));
      sidecar.completeError(const FormatException());
      await t.pump();
      await t.pump();
      final notice = find.textContaining('再生ボタンを押してください');
      if (scenario == 'reset') {
        expect(p.playing, isFalse);
        expect(notice, findsOneWidget);
        await t.tap(toggle);
        await t.pump();
      }
      expect(notice, findsNothing);
      if (scenario == 'replace' || scenario == 'dispose') {
        expect(p.calls.last, 'dispose');
        if (scenario == 'replace') expect(next.playing, isTrue);
      } else {
        expect(p.playing, isTrue);
        expect(p.attempts, 2);
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('delayed preferences never override a manual Play then Pause', (
    t,
  ) async {
    final store = DelayedStore();
    final player = AutoplayAudio();
    await open(t, player, AudioPreferences(store: store));
    await t.tap(find.byKey(const Key('preview-audio-toggle')));
    await t.pump();
    await t.tap(find.byKey(const Key('preview-audio-toggle')));
    await t.pump();
    expect(player.playing, false);
    store.gate.complete(
      '{"version":1,"volume":1,"muted":false,"autoPlay":true}',
    );
    await t.pump();
    await t.pump();
    expect(player.attempts, 1);
    expect(player.playing, false);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });

  for (final enabled in [false, true]) {
    testWidgets(
      'selected story autoplay=$enabled follows restored preference and cleans up',
      (t) async {
        final store = MemoryAudioStore();
        await AudioPreferences(store: store).setAutoPlay(enabled);
        final player = AutoplayAudio();
        await open(t, player, AudioPreferences(store: store));
        expect(player.playing, enabled);
        expect(player.attempts, enabled ? 1 : 0);
        if (enabled) {
          await t.tap(find.byKey(const Key('preview-audio-toggle')));
          await t.pump();
          expect(player.playing, false);
          await t.pump(const Duration(seconds: 2));
          expect(player.attempts, 1);
        }
        await t.pumpWidget(const SizedBox());
        await t.pump();
        expect(player.calls.last, 'dispose');
      },
    );
  }
  testWidgets('browser refusal preserves manual Play, never loops or reloads', (
    t,
  ) async {
    final p = AutoplayAudio()..reject = true;
    final settings = AudioPreferences(store: MemoryAudioStore());
    await settings.setAutoPlay(true);
    await open(t, p, settings);
    expect(p.attempts, 1);
    expect(find.textContaining('再生ボタンを押してください'), findsOneWidget);
    p.reject = false;
    await t.tap(find.byKey(const Key('preview-audio-toggle')));
    await t.pump();
    expect(p.playing, true);
    expect(p.attempts, 2);
    expect(find.textContaining('再生ボタンを押してください'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });
  testWidgets('leaving while the selected audio loads never starts autoplay', (
    t,
  ) async {
    final gate = Completer<LocalStoryAudio>();
    final p = AutoplayAudio();
    final settings = AudioPreferences(store: MemoryAudioStore());
    await settings.setAutoPlay(true);
    await open(t, p, settings, gate: gate);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    gate.complete(audio);
    await t.pump();
    expect(p.attempts, 0);
  });
}

final audio = LocalStoryAudio(
  uri: Uri.parse('http://localhost:8895/exact-r3.wav'),
  duration: const Duration(seconds: 150),
  credit: 'TEST',
  contentHash: 'a' * 64,
  audioHash: 'b' * 64,
);
Future<void> open(
  WidgetTester t,
  AutoplayAudio player,
  AudioPreferences settings, {
  Completer<LocalStoryAudio>? gate,
  Completer<SpeechEnvelope>? sidecar,
  Future<SpeechEnvelope> Function(LocalStoryAudio)? envelopeLoader,
  Future<DolphinVisemes?> Function(LocalStoryAudio)? dolphinVisemesLoader,
  int number = 1,
  EmotionCategory emotion = EmotionCategory.happy,
}) async {
  t.view.physicalSize = const Size(390, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      builder: (c, ch) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: true),
        child: ch!,
      ),
      home: PetRadioPreviewScreen(
        story: storyFixture(
          number: number,
          emotion: emotion,
          active: false,
          approved: false,
          audioReady: false,
        ),
        preferences: settings,
        playerFactory: () => player,
        audioLoader: (_) => gate?.future ?? Future.value(audio),
        dolphinVisemesLoader: dolphinVisemesLoader,
        envelopeLoader:
            envelopeLoader ??
            (_) async {
              if (sidecar != null) return sidecar.future;
              throw const FormatException('No fixture sidecar');
            },
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 30));
  }
}
