import 'dart:async';

import 'package:flutter/material.dart';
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
  @override
  Future<void> play() async {
    attempts++;
    if (reject) throw StateError('NotAllowedError');
    await super.play();
  }
}

class DelayedStore extends MemoryAudioStore {
  final gate = Completer<String?>();
  @override
  Future<String?> read() => gate.future;
}

void main() {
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
        story: storyFixture(active: false, approved: false, audioReady: false),
        preferences: settings,
        playerFactory: () => player,
        audioLoader: (_) => gate?.future ?? Future.value(audio),
        envelopeLoader: (_) async =>
            throw const FormatException('No fixture sidecar'),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 30));
  }
}
