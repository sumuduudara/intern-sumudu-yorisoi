import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';

import 'support/fake_story_repository.dart';

import 'package:yorisoi/domain/stories/narration_identity.dart';

// These tests exercise transport, not the indefinitely repeating room wind.
// Dog motion has its own enabled-motion rendering/lifecycle tests.
Widget _withoutRoomMotion(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(context).copyWith(disableAnimations: true),
  child: child!,
);

class FakeAudio implements PreviewAudioBackend {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final states = StreamController<PlayerState>.broadcast(sync: true);
  final calls = <String>[];
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.ready;
  @override
  Duration? duration = const Duration(seconds: 150);
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Future<void> load(Uri uri) async => calls.add('load:${uri.path}');
  @override
  Future<void> play() async {
    calls.add('play');
    playing = true;
    states.add(PlayerState(playing, processingState));
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
    states.add(PlayerState(playing, processingState));
  }

  @override
  Future<void> seek(Duration value) async {
    calls.add('seek:${value.inSeconds}');
    positions.add(value);
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    await positions.close();
    await states.close();
  }
}

void main() {
  final story = storyFixture(active: false, approved: false, audioReady: false);
  final fingerprint = 'a' * 64;
  Map<String, Object?> entry() => {
    'storyId': story.storyId,
    'revision': story.revision,
    'title': story.title,
    'emotion': story.emotion.englishKey,
    'petType': story.petType.name,
    'status': 'draft',
    'humanApproved': false,
    'audioApproved': false,
    'configurationSha256': fingerprint,
    'contentSha256': narrationSha256(story.storyText),
    'audioSha256': 'c' * 64,
    'durationSeconds': 150,
    'credit': 'VOICEVOX:TEST_ONLY',
    'audioFile': '${story.storyId}/r001/$fingerprint/${story.storyId}_r001.wav',
  };
  String manifest(List<Object?> entries) => jsonEncode({
    'schemaVersion': 'yorisoi-local-story-audio-v1',
    'status': 'draft',
    'humanApproved': false,
    'audioApproved': false,
    'stories': entries,
  });

  test('exact story ID/revision resolves only its own local audio', () {
    final audio = LocalStoryAudio.fromManifest(manifest([entry()]), story);
    expect(audio.uri.host, '127.0.0.1');
    expect(audio.uri.path, contains(story.storyId));
    expect(audio.duration.inSeconds, 150);
    expect(story.isPublishable, false);
  });

  test('missing, duplicated or mismatched story never uses pet sample', () {
    for (final rows in [
      [],
      [entry(), entry()],
      [
        {...entry(), 'revision': 2},
      ],
      [
        {...entry(), 'petType': 'cat'},
      ],
      [
        {...entry(), 'humanApproved': true},
      ],
      [
        {...entry(), 'audioFile': '../dog_test.wav'},
      ],
      [
        {...entry(), 'durationSeconds': 0},
      ],
      [
        {...entry(), 'audioSha256': 'bad'},
      ],
    ]) {
      expect(
        () => LocalStoryAudio.fromManifest(manifest(rows), story),
        throwsFormatException,
      );
    }
  });

  testWidgets('individual audio loads, plays, pauses, seeks and replays', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = FakeAudio();
    final audio = LocalStoryAudio.fromManifest(manifest([entry()]), story);
    await tester.pumpWidget(
      MaterialApp(
        builder: _withoutRoomMotion,
        home: PetRadioPreviewScreen(
          story: story,
          playerFactory: () => fake,
          audioLoader: (_) async => audio,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(fake.calls.single, contains(story.storyId));
    expect(find.text(audio.credit), findsOneWidget);
    final toggle = find.byKey(const Key('preview-audio-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(fake.calls.last, 'play');
    await tester.tap(toggle);
    await tester.pump();
    expect(fake.calls.last, 'pause');
    tester
        .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
        .onChanged!(45000);
    await tester.pump();
    expect(fake.calls.last, 'seek:45');
    fake.processingState = ProcessingState.completed;
    fake.states.add(PlayerState(false, ProcessingState.completed));
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    expect(fake.calls.sublist(fake.calls.length - 3), [
      'pause',
      'seek:0',
      'play',
    ]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(fake.calls.last, 'dispose');
  });

  testWidgets(
    'measured manifest duration enables seek when web duration is late',
    (tester) async {
      final fake = FakeAudio()..duration = Duration.zero;
      final audio = LocalStoryAudio.fromManifest(manifest([entry()]), story);
      await tester.pumpWidget(
        MaterialApp(
          builder: _withoutRoomMotion,
          home: PetRadioPreviewScreen(
            story: story,
            playerFactory: () => fake,
            audioLoader: (_) async => audio,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(
        find.byKey(const Key('preview-audio-seek')),
      );
      expect(slider.onChanged, isNotNull);
      expect(slider.max, 150000);
      expect(find.text('2:30'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'unavailable story audio shows safe error without sample fallback',
    (tester) async {
      final fake = FakeAudio();
      await tester.pumpWidget(
        MaterialApp(
          builder: _withoutRoomMotion,
          home: PetRadioPreviewScreen(
            story: story,
            playerFactory: () => fake,
            audioLoader: (_) async => throw const FormatException(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('このお話の未承認ローカル音声は準備中です。'), findsOneWidget);
      expect(fake.calls, isEmpty);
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
    },
  );

  testWidgets(
    'late manifest completion after leaving screen cannot load audio',
    (tester) async {
      final pending = Completer<LocalStoryAudio>();
      final fake = FakeAudio();
      await tester.pumpWidget(
        MaterialApp(
          home: PetRadioPreviewScreen(
            story: story,
            playerFactory: () => fake,
            audioLoader: (_) => pending.future,
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox());
      pending.complete(
        LocalStoryAudio.fromManifest(manifest([entry()]), story),
      );
      await tester.pump();
      expect(fake.calls, ['dispose']);
      expect(tester.takeException(), isNull);
    },
  );
}
