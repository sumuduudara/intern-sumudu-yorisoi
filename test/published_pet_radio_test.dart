import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/account_boundary.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dog_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/dolphin_speech_portrait.dart';
import 'package:yorisoi/presentation/widgets/stories/rabbit_speech_portrait.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';
import 'package:yorisoi/services/audio/story_media_loader.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;
import 'local_story_audio_test.dart' show FakeAudio;
import 'support/registered_audio_fixture.dart';

class Mp3TestPlayer extends FakeAudio implements VerifiedMp3Backend {
  Uint8List? loaded;
  Future<void>? releaseGate;

  @override
  Future<void> dispose() async {
    await releaseGate;
    await super.dispose();
  }

  @override
  Future<Duration?> loadMp3(Uint8List bytes) async {
    calls.add('verified-mp3');
    loaded = bytes;
    return duration;
  }

  @override
  Stream<Duration?> get durationStream => Stream.value(duration);
}

final radioFixture = RegisteredAudioFixture();
const runtimeDuration = Duration(milliseconds: 1024);
final toggle = find.byKey(const Key('preview-audio-toggle'));

StoryMediaPayload media({Future<StorySpeechTiming> Function()? timing}) =>
    StoryMediaPayload(
      bytes: radioFixture.bytes,
      duration: runtimeDuration,
      credit: 'VOICEVOX:雀松朱司',
      loadTiming: timing ?? () async => radioFixture.timing(),
    );

void size(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> press(WidgetTester tester) async {
  await tester.ensureVisible(toggle);
  await tester.tap(toggle);
  await tester.pump();
}

void main() {
  for (final autoplay in [false, true]) {
    testWidgets(
      'MP3 controls, animation clocks and pending metadata, autoplay $autoplay',
      (t) async {
        size(t);
        final player = Mp3TestPlayer()..duration = runtimeDuration;
        final sync = <RadioSync>[];
        final timing = Completer<StorySpeechTiming>();
        final preferences = AudioPreferences(store: MemoryAudioStore());
        await preferences.setAutoPlay(autoplay);
        await t.pumpWidget(
          MaterialApp(
            home: PetRadioPreviewScreen.published(
              story: radioFixture.story,
              preferences: preferences,
              playerFactory: () => player,
              mp3Loader: () async => media(timing: () => timing.future),
              onSynchronization: sync.add,
            ),
          ),
        );
        await t.pump();
        expect(player.loaded, radioFixture.bytes);
        expect(player.playing, autoplay);
        expect(sync.single.duration, runtimeDuration);
        final received = <Duration>[];
        final subscription = sync.single.position.listen(received.add);
        player.positions.add(const Duration(milliseconds: 500));
        await t.pump();
        expect(received, [const Duration(milliseconds: 500)]);
        unawaited(subscription.cancel());
        expect(sync.single.timing, isNull);
        final portrait = find.byType(DogSpeechPortrait);
        expect(portrait, findsNothing);
        if (!autoplay) await press(t);
        expect(player.playing, true);
        await press(t);
        expect(player.playing, false);
        await press(t);
        expect(player.playing, true);
        t
            .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
            .onChanged!(950);
        await t.pump();
        expect(player.calls, contains('seek:0'));
        timing.complete(radioFixture.timing());
        await t.pump();
        expect(sync.last.timing!.decodedSamples, 24576);
        final animatedDog = t.widget<DogSpeechPortrait>(portrait);
        expect(animatedDog.envelope, same(sync.last.timing!.envelope));
        expect(animatedDog.positions, same(sync.first.position));
        expect(animatedDog.states, same(sync.first.states));
        player.processingState = ProcessingState.completed;
        player.states.add(PlayerState(false, ProcessingState.completed));
        await t.pump();
        expect(find.text('再生が終わりました。もう一度聴けます。'), findsOneWidget);
        await press(t);
        expect(player.calls.sublist(player.calls.length - 3), [
          'pause',
          'seek:0',
          'play',
        ]);
        expect(find.text('ローカル音声テスト（未承認・公開不可）'), findsNothing);
        await t.pumpWidget(const SizedBox());
        await t.pump();
        expect(player.calls.where((call) => call == 'dispose').length, 1);
      },
    );
  }

  for (final (emotion, portraitType) in [
    (EmotionCategory.sad, CatSpeechPortrait),
    (EmotionCategory.anxious, RabbitSpeechPortrait),
    (EmotionCategory.happy, DogSpeechPortrait),
    (EmotionCategory.calm, DolphinSpeechPortrait),
  ]) {
    testWidgets(
      'published ${emotion.name} uses timing and honors reduced motion',
      (t) async {
        size(t);
        final fixture = RegisteredAudioFixture(emotion: emotion);
        final player = Mp3TestPlayer()..duration = runtimeDuration;
        final sidecar = Completer<StorySpeechTiming>();
        final reduceMotion = ValueNotifier(false);
        addTearDown(reduceMotion.dispose);
        await t.pumpWidget(
          MaterialApp(
            builder: (context, child) => ValueListenableBuilder<bool>(
              valueListenable: reduceMotion,
              builder: (_, reduced, _) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduced),
                child: child!,
              ),
            ),
            home: PetRadioPreviewScreen.published(
              story: fixture.story,
              playerFactory: () => player,
              preferences: AudioPreferences(store: MemoryAudioStore()),
              mp3Loader: () async => StoryMediaPayload(
                bytes: fixture.bytes,
                duration: runtimeDuration,
                credit: fixture.story.audioDelivery!.credit,
                loadTiming: () => sidecar.future,
              ),
            ),
          ),
        );
        await t.pump();
        final portrait = find.byType(portraitType);
        expect(portrait, findsNothing);
        await press(t);
        expect(player.playing, isTrue);
        sidecar.complete(fixture.timing());
        await t.pump();
        expect(portrait, findsOneWidget);
        if (portraitType == DolphinSpeechPortrait) {
          expect(t.widget<DolphinSpeechPortrait>(portrait).visemes, isNotNull);
        }
        reduceMotion.value = true;
        await t.pump();
        expect(portrait, findsNothing);
        expect(player.playing, isTrue);
        reduceMotion.value = false;
        await t.pump();
        expect(portrait, findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pump();
      },
    );
  }

  testWidgets(
    'invalid MP3 timing retains the static portrait and usable audio',
    (t) async {
      size(t);
      final player = Mp3TestPlayer()..duration = runtimeDuration;
      await t.pumpWidget(
        MaterialApp(
          home: PetRadioPreviewScreen.published(
            story: radioFixture.story,
            preferences: AudioPreferences(store: MemoryAudioStore()),
            playerFactory: () => player,
            mp3Loader: () async => media(
              timing: () async =>
                  throw const FormatException('test invalid timing'),
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.byType(DogSpeechPortrait), findsNothing);
      expect(find.text('口の動きのデータを確認できませんでした。音声は再生できます。'), findsOneWidget);
      await press(t);
      expect(player.playing, isTrue);
      await t.pumpWidget(const SizedBox());
      await t.pump();
    },
  );

  for (final error in StoryPlaybackError.values) {
    testWidgets(
      'Japanese ${error.name} notice and retry do not use substitute audio',
      (t) async {
        size(t);
        final player = Mp3TestPlayer()..duration = runtimeDuration;
        var attempts = 0;
        await t.pumpWidget(
          MaterialApp(
            home: PetRadioPreviewScreen.published(
              story: radioFixture.story,
              preferences: AudioPreferences(store: MemoryAudioStore()),
              playerFactory: () => player,
              mp3Loader: () async {
                if (++attempts == 1) throw StoryPlaybackException(error);
                return media();
              },
            ),
          ),
        );
        await t.pump();
        expect(find.text(error.message), findsOneWidget);
        expect(player.loaded, isNull);
        final retry = find.byKey(const Key('pet-radio-audio-retry'));
        await t.ensureVisible(retry);
        await t.tap(retry);
        await t.pump();
        expect(player.loaded, radioFixture.bytes);
        expect(player.playing, false);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'stale download is ignored when a different story supersedes it',
    (t) async {
      size(t);
      final first = Mp3TestPlayer()..duration = runtimeDuration;
      final second = Mp3TestPlayer()..duration = runtimeDuration;
      final pending = Completer<StoryMediaPayload>();
      final next = RegisteredAudioFixture(number: 2);
      final settings = AudioPreferences(store: MemoryAudioStore());
      await settings.setAutoPlay(true);
      Widget host(bool isFirst) => MaterialApp(
        home: PetRadioPreviewScreen.published(
          story: isFirst ? radioFixture.story : next.story,
          playerFactory: () => isFirst ? first : second,
          preferences: settings,
          mp3Loader: () => isFirst ? pending.future : Future.value(media()),
        ),
      );
      await t.pumpWidget(host(true));
      await t.pumpWidget(host(false));
      await t.pump();
      pending.complete(media());
      await t.pump();
      expect(first.loaded, isNull);
      expect(first.calls, contains('dispose'));
      expect(first.playing, false);
      expect(second.playing, true);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'rapid replacement waits for all preceding MP3 players to release',
    (t) async {
      size(t);
      final gate = Completer<void>();
      final settings = AudioPreferences(store: MemoryAudioStore());
      await settings.setAutoPlay(true);
      final players = [
        for (final _ in [1, 2, 3]) Mp3TestPlayer()..duration = runtimeDuration,
      ];
      players.first.releaseGate = gate.future;
      final stories = [
        for (final index in [1, 2, 3])
          RegisteredAudioFixture(number: index).story,
      ];
      Widget host(int index) => MaterialApp(
        home: PetRadioPreviewScreen.published(
          story: stories[index],
          playerFactory: () => players[index],
          preferences: settings,
          mp3Loader: () async => media(),
        ),
      );
      await t.pumpWidget(host(0));
      await t.pump();
      expect(players[0].playing, true);
      await t.pumpWidget(host(1));
      await t.pumpWidget(host(2));
      await t.pump();
      expect(players[0].playing, false);
      expect(players[1].loaded, isNull);
      expect(players[2].loaded, isNull);
      gate.complete();
      await t.pump();
      expect(players[0].calls, contains('dispose'));
      expect(players[2].playing, true);
      expect(players[1].calls, isNot(contains('play')));
      await t.pumpWidget(const SizedBox());
      await t.pump();
    },
  );

  for (final action in ['back', 'home', 'account']) {
    testWidgets(
      '$action releases player while the selected MP3 is still loading',
      (t) async {
        size(t);
        final player = Mp3TestPlayer()..duration = runtimeDuration;
        final pending = Completer<StoryMediaPayload>();
        final changes = StreamController<String?>.broadcast(sync: true);
        addTearDown(changes.close);
        await t.pumpWidget(
          AccountBoundary(
            initialUid: 'someone',
            changes: changes.stream,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    child: const Text('Open test radio'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => PetRadioPreviewScreen.published(
                          story: radioFixture.story,
                          playerFactory: () => player,
                          mp3Loader: () => pending.future,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open test radio'));
        // The loading indicator itself never settles.
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        if (action == 'account') {
          changes.add('another');
        } else {
          final button = find.byKey(Key('pet-radio-$action'));
          await t.ensureVisible(button);
          await t.tap(button);
        }
        await t.pumpAndSettle();
        pending.complete(media());
        await t.pump();
        expect(player.calls.where((call) => call == 'dispose').length, 1);
        expect(player.loaded, isNull);
        expect(find.text('Open test radio'), findsOneWidget);
      },
    );
  }
}
