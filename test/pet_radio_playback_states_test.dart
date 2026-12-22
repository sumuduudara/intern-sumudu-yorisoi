import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';

import 'local_story_audio_test.dart' show FakeAudio;
import 'support/fake_story_repository.dart';

class _Transport extends FakeAudio implements PreviewAudioFailureSource {
  final errors = StreamController<Object>.broadcast(sync: true);
  Completer<void>? loadGate;
  bool failLoad = false, failPlay = false, failSeek = false;
  final sources = <Uri>[];
  @override
  Stream<Object> get failures => errors.stream;
  @override
  Future<void> load(Uri uri) async {
    sources.add(uri);
    await loadGate?.future;
    if (failLoad) throw StateError('private transport detail');
    await super.load(uri);
  }

  @override
  Future<void> play() async {
    if (failPlay) throw StateError('private playback detail');
    await super.play();
  }

  @override
  Future<void> seek(Duration position) async {
    if (failSeek) throw StateError('private seek detail');
    await super.seek(position);
  }

  @override
  Future<void> dispose() async {
    await errors.close();
    await super.dispose();
  }
}

final _audio = LocalStoryAudio(
  uri: Uri.parse('http://127.0.0.1:8895/exact-story-r001.wav'),
  duration: const Duration(seconds: 150),
  credit: 'VOICEVOX:TEST_ONLY',
  contentHash: 'a' * 64,
  audioHash: 'b' * 64,
);
const _toggle = Key('preview-audio-toggle');
const _retry = Key('pet-radio-audio-retry');

Future<void> _open(
  WidgetTester tester,
  _Transport audio, {
  Future<LocalStoryAudio>? manifest,
}) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: PetRadioPreviewScreen(
        story: storyFixture(active: false, approved: false, audioReady: false),
        playerFactory: () => audio,
        audioLoader: (_) => manifest ?? Future.value(_audio),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final transport in [false, true]) {
    testWidgets(
      'stalled audio layer times out safely (transport: $transport)',
      (t) async {
        final audio = _Transport();
        final manifest = Completer<LocalStoryAudio>();
        if (transport) audio.loadGate = Completer<void>();
        await _open(
          t,
          audio,
          manifest: transport ? Future.value(_audio) : manifest.future,
        );
        await t.pump(const Duration(seconds: 31));
        await t.pump();
        expect(find.byKey(_retry), findsOneWidget);
        if (transport) {
          audio.loadGate!.complete();
        } else {
          manifest.complete(_audio);
        }
        await t.pump();
        expect(audio.playing, isFalse);
        expect(find.byKey(_retry), findsOneWidget);
        await t.tap(find.byKey(_retry));
        await t.pump();
        await t.pump();
        expect(find.byKey(_retry), findsNothing);
        expect(audio.playing, isFalse);
        await _close(t);
      },
    );
  }
  testWidgets(
    'pending manifest shows loading and blocks repeated Play and seek',
    (tester) async {
      final gate = Completer<LocalStoryAudio>();
      final audio = _Transport();
      await _open(tester, audio, manifest: gate.future);
      expect(find.text('音声を準備しています…'), findsOneWidget);
      expect(
        tester.widget<FloatingActionButton>(find.byKey(_toggle)).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
            .onChanged,
        isNull,
      );
      await tester.tap(find.byKey(_toggle));
      await tester.tap(find.byKey(_toggle));
      expect(audio.calls, isEmpty);
      gate.complete(_audio);
      await tester.pump();
      await tester.pump();
      expect(audio.sources, [_audio.uri]);
      expect(audio.playing, false);
      expect(find.text('音声を準備しています…'), findsNothing);
      await _close(tester);
    },
  );

  testWidgets(
    'failed load retries the same story once without automatic playback',
    (tester) async {
      final audio = _Transport()..failLoad = true;
      await _open(tester, audio);
      await tester.pump();
      expect(find.text('このお話の未承認ローカル音声は準備中です。'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      audio.failLoad = false;
      final gate = Completer<void>();
      audio.loadGate = gate;
      await tester.tap(find.byKey(_retry));
      await tester.pump();
      await tester.pump();
      expect(find.text('音声を準備しています…'), findsOneWidget);
      expect(audio.sources, [_audio.uri, _audio.uri]);
      // The retry button is gone and Play is disabled during this request.
      expect(find.byKey(_retry), findsNothing);
      await tester.tap(find.byKey(_toggle));
      expect(audio.sources.length, 2);
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(audio.calls, ['pause', 'load:${_audio.uri.path}']);
      expect(find.byKey(const Key('pet-radio-playback-status')), findsNothing);
      await tester.tap(find.byKey(_toggle));
      await tester.pump();
      expect(audio.playing, true);
      await _close(tester);
    },
  );

  testWidgets('buffering is visible and Pause remains available', (
    tester,
  ) async {
    final audio = _Transport();
    await _open(tester, audio);
    await tester.tap(find.byKey(_toggle));
    await tester.pump();
    audio.processingState = ProcessingState.buffering;
    audio.states.add(PlayerState(true, ProcessingState.buffering));
    await tester.pump();
    expect(find.text('音声を読み込んでいます…'), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(find.byKey(_toggle));
    await tester.pump();
    expect(audio.playing, false);
    audio.processingState = ProcessingState.ready;
    audio.states.add(PlayerState(false, ProcessingState.ready));
    await tester.pump();
    expect(find.text('音声を読み込んでいます…'), findsNothing);
    await _close(tester);
  });

  testWidgets(
    'completion offers replay from zero without selecting another story',
    (tester) async {
      final audio = _Transport();
      await _open(tester, audio);
      audio.processingState = ProcessingState.completed;
      audio.states.add(PlayerState(false, ProcessingState.completed));
      await tester.pump();
      expect(find.text('再生が終わりました。もう一度聴けます。'), findsOneWidget);
      await tester.tap(find.byKey(_toggle));
      await tester.pump();
      expect(audio.calls.sublist(audio.calls.length - 3), [
        'pause',
        'seek:0',
        'play',
      ]);
      expect(audio.sources, [_audio.uri]);
      await _close(tester);
    },
  );

  testWidgets(
    'asynchronous native failure stops speech and allows safe reload',
    (tester) async {
      final audio = _Transport();
      await _open(tester, audio);
      await tester.tap(find.byKey(_toggle));
      await tester.pump();
      audio.errors.add(StateError('private decoder URL or token'));
      await tester.pump();
      expect(audio.playing, false);
      expect(find.text('音声を再生できませんでした。'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      expect(
        tester.widget<FloatingActionButton>(find.byKey(_toggle)).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(_retry));
      await tester.pump();
      await tester.pump();
      expect(audio.sources, [_audio.uri, _audio.uri]);
      expect(audio.playing, false);
      await _close(tester);
    },
  );

  testWidgets('play rejection preserves story and exposes a safe retry', (
    tester,
  ) async {
    final audio = _Transport()..failPlay = true;
    await _open(tester, audio);
    await tester.tap(find.byKey(_toggle));
    await tester.pump();
    expect(find.text('音声を再生できませんでした。'), findsOneWidget);
    expect(find.text(storyFixture().title), findsOneWidget);
    expect(find.byKey(_retry), findsOneWidget);
    expect(audio.playing, false);
    await _close(tester);
  });

  testWidgets('seek rejection retains the screen and never switches sources', (
    tester,
  ) async {
    final audio = _Transport()..failSeek = true;
    await _open(tester, audio);
    tester
        .widget<Slider>(find.byKey(const Key('preview-audio-seek')))
        .onChanged!(45000);
    await tester.pump();
    expect(find.text('再生位置を変更できませんでした。'), findsOneWidget);
    expect(audio.sources, [_audio.uri]);
    expect(find.byType(PetRadioPreviewScreen), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
    await _close(tester);
  });
}
