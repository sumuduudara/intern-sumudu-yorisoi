import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/yorisoi_app.dart';
import 'package:yorisoi/app/account_boundary.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/development/speech_envelope.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/home_screen.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';
import 'package:yorisoi/services/audio/preview_audio_backend.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;
import 'support/fake_story_repository.dart';

class _Audio implements PreviewAudioBackend {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final states = StreamController<PlayerState>.broadcast(sync: true);
  Completer<void>? disposalGate;
  Completer<void>? seekGate;
  bool failPause = false;
  bool failDisposalOnce = false;
  int loads = 0, plays = 0, pauses = 0, disposals = 0;
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.ready;
  @override
  Duration? get duration => const Duration(seconds: 155);
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Future<void> load(Uri uri) async => loads++;
  @override
  Future<void> play() async {
    plays++;
    playing = true;
    states.add(PlayerState(true, processingState));
  }

  @override
  Future<void> pause() async {
    pauses++;
    if (failPause) throw StateError('Test pause failure');
    playing = false;
    states.add(PlayerState(false, processingState));
  }

  @override
  Future<void> seek(Duration value) async {
    await seekGate?.future;
    if (!positions.isClosed) positions.add(value);
  }

  @override
  Future<void> dispose() async {
    disposals++;
    if (failDisposalOnce) {
      failDisposalOnce = false;
      throw StateError('Test disposal failure');
    }
    await disposalGate?.future;
    playing = false;
    await positions.close();
    await states.close();
  }
}

Future<NavigatorState> _openRadio(
  WidgetTester tester,
  _Audio audio, {
  EmotionCategory emotion = EmotionCategory.happy,
  Future<LocalStoryAudio>? pendingManifest,
  AudioPreferences? preferences,
  Future<SpeechEnvelope>? pendingEnvelope,
  Widget? root,
}) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    root ?? const MaterialApp(home: HomeScreen(displayName: 'Test')),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), '戻っても残る気持ち');
  FocusManager.instance.primaryFocus?.unfocus();
  final navigator = Navigator.of(tester.element(find.byType(HomeScreen)));
  navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => const Scaffold(body: Text('Story List test route')),
    ),
  );
  await tester.pumpAndSettle();
  navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => PetRadioPreviewScreen(
        story: storyFixture(
          emotion: emotion,
          active: false,
          approved: false,
          audioReady: false,
        ),
        playerFactory: () => audio,
        preferences: preferences,
        envelopeLoader: pendingEnvelope == null ? null : (_) => pendingEnvelope,
        audioLoader: (_) => pendingManifest ?? Future.value(testAudio),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return navigator;
}

final testAudio = LocalStoryAudio(
  uri: Uri.parse('http://127.0.0.1:8895/test.wav'),
  duration: const Duration(seconds: 155),
  credit: 'VOICEVOX:TEST_ONLY',
  contentHash: 'a' * 64,
  audioHash: 'b' * 64,
);

Future<void> tapHome(WidgetTester tester) async {
  final button = find.byKey(const Key('pet-radio-home'));
  await tester.ensureVisible(button);
  await tester.tap(button);
}

void main() {
  for (final loading in [true, false]) {
    testWidgets(
      'account exit invalidates autoplay while loading ${loading ? "audio" : "envelope"}',
      (tester) async {
        final audio = _Audio();
        final accounts = StreamController<String?>(sync: true);
        addTearDown(accounts.close);
        final settings = AudioPreferences(store: MemoryAudioStore());
        await settings.setAutoPlay(true);
        final manifest = Completer<LocalStoryAudio>();
        final envelope = Completer<SpeechEnvelope>();
        final nav = await _openRadio(
          tester,
          audio,
          preferences: settings,
          pendingManifest: loading ? manifest.future : null,
          pendingEnvelope: envelope.future,
          root: AccountBoundary(
            initialUid: 'A',
            changes: accounts.stream,
            child: const MaterialApp(home: HomeScreen(displayName: 'Test')),
          ),
        );
        expect(audio.playing, !loading);
        accounts.add(loading ? null : 'B');
        // Cleanup must start before the replacement navigator's first frame.
        expect(audio.pauses, 1);
        expect(audio.playing, isFalse);
        expect(audio.disposals, 1);
        if (loading) {
          manifest.complete(testAudio);
        } else {
          envelope.completeError(const FormatException('Late sidecar'));
        }
        await tester.pumpAndSettle();
        expect(nav.mounted, isFalse);
        expect(audio.loads, loading ? 0 : 1);
        expect(audio.plays, loading ? 0 : 1);
        expect(audio.disposals, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'UID change stops playback and removes the entire old navigator',
    (tester) async {
      final audio = _Audio();
      final accounts = StreamController<String?>(sync: true);
      addTearDown(accounts.close);
      final nav = await _openRadio(
        tester,
        audio,
        root: AccountBoundary(
          initialUid: 'A',
          changes: accounts.stream,
          child: const MaterialApp(home: HomeScreen(displayName: 'Test')),
        ),
      );
      tester
          .widget<FloatingActionButton>(
            find.byKey(const Key('preview-audio-toggle')),
          )
          .onPressed!();
      await tester.pump();
      expect(audio.playing, isTrue);
      accounts.add('B');
      expect(audio.disposals, 1);
      await tester.pumpAndSettle();
      expect(audio.playing, isFalse);
      expect(audio.disposals, 1);
      expect(nav.mounted, isFalse);
      expect(
        find.byType(PetRadioPreviewScreen, skipOffstage: false),
        findsNothing,
      );
      expect(find.text('戻っても残る気持ち'), findsNothing);
    },
  );

  for (final emotion in [
    EmotionCategory.sad,
    EmotionCategory.anxious,
    EmotionCategory.happy,
    EmotionCategory.calm,
  ]) {
    testWidgets(
      '$emotion: Home releases audio once and retains the original Home',
      (tester) async {
        final audio = _Audio();
        final navigator = await _openRadio(tester, audio, emotion: emotion);
        final home = find.byKey(const Key('pet-radio-home'));
        expect(home.hitTestable(), findsOneWidget);
        expect(tester.widget<IconButton>(home).tooltip, 'ホーム');
        expect(
          find.descendant(of: home, matching: find.byIcon(Icons.home_outlined)),
          findsOneWidget,
        );
        final original = tester.state(
          find.byType(HomeScreen, skipOffstage: false),
        );
        tester
            .widget<FloatingActionButton>(
              find.byKey(const Key('preview-audio-toggle')),
            )
            .onPressed!();
        await tester.pump();
        expect(audio.playing, isTrue);
        await tapHome(tester);
        await tester.pumpAndSettle();
        expect(audio.playing, isFalse);
        expect(audio.pauses, 1);
        expect(audio.disposals, 1);
        expect(audio.positions.hasListener, isFalse);
        expect(audio.states.hasListener, isFalse);
        expect(find.byType(PetRadioPreviewScreen), findsNothing);
        expect(find.text('Story List test route'), findsNothing);
        expect(tester.state(find.byType(HomeScreen)), same(original));
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '戻っても残る気持ち',
        );
        expect(navigator.canPop(), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'restored session stays at Home without restoring or signing in again',
    (tester) async {
      var restorations = 0;
      final audio = _Audio();
      await _openRadio(
        tester,
        audio,
        root: YorisoiApp(
          restoreSession: () async {
            restorations++;
            return true;
          },
        ),
      );
      await tapHome(tester);
      await tester.pumpAndSettle();
      expect(restorations, 1);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(audio.disposals, 1);
    },
  );

  testWidgets(
    'waits for disposal, freezes animations and blocks duplicate Home/play taps',
    (tester) async {
      final gate = Completer<void>();
      final audio = _Audio()..disposalGate = gate;
      await _openRadio(tester, audio);
      await tapHome(tester);
      await tester.pump();
      final home = tester.widget<IconButton>(
        find.byKey(const Key('pet-radio-home')),
      );
      expect(home.onPressed, isNull);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('pet-radio-back')))
            .onPressed,
        isNull,
      );
      expect(
        TickerMode.valuesOf(
          tester.element(find.byKey(const Key('preview-audio-toggle'))),
        ).enabled,
        isFalse,
      );
      expect(
        tester
            .widget<FloatingActionButton>(
              find.byKey(const Key('preview-audio-toggle')),
            )
            .onPressed,
        isNull,
      );
      expect(find.byType(PetRadioPreviewScreen), findsOneWidget);
      await tapHome(tester);
      expect(audio.disposals, 1);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(audio.disposals, 1);
    },
  );

  testWidgets('pause failure still disposes before Home navigation', (
    tester,
  ) async {
    final audio = _Audio()..failPause = true;
    await _openRadio(tester, audio);
    await tapHome(tester);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(audio.disposals, 1);
    expect(audio.playing, isFalse);
  });

  testWidgets('failed disposal stays on Radio with a safe retry', (
    tester,
  ) async {
    final audio = _Audio()..failDisposalOnce = true;
    await _openRadio(tester, audio);
    await tapHome(tester);
    await tester.pump();
    expect(find.byType(PetRadioPreviewScreen), findsOneWidget);
    expect(find.text('音声を停止できませんでした。もう一度ホームボタンを押してください。'), findsOneWidget);
    await tapHome(tester);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(audio.disposals, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late manifest cannot load audio after Home', (tester) async {
    final manifest = Completer<LocalStoryAudio>();
    final audio = _Audio();
    await _openRadio(tester, audio, pendingManifest: manifest.future);
    await tapHome(tester);
    await tester.pumpAndSettle();
    manifest.complete(testAudio);
    await tester.pump();
    expect(audio.loads, 0);
    expect(audio.disposals, 1);
    expect(audio.plays, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending replay seek cannot start audio after Home', (
    tester,
  ) async {
    final seek = Completer<void>();
    final audio = _Audio()
      ..processingState = ProcessingState.completed
      ..seekGate = seek;
    await _openRadio(tester, audio);
    tester
        .widget<FloatingActionButton>(
          find.byKey(const Key('preview-audio-toggle')),
        )
        .onPressed!();
    await tester.pump();
    await tapHome(tester);
    await tester.pumpAndSettle();
    seek.complete();
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(audio.plays, 0);
    expect(audio.disposals, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back still returns to Story List and disposes the player', (
    tester,
  ) async {
    final audio = _Audio();
    await _openRadio(tester, audio);
    await tester.tap(find.byKey(const Key('pet-radio-back')));
    await tester.pumpAndSettle();
    expect(find.text('Story List test route'), findsOneWidget);
    expect(audio.disposals, 1);
    expect(audio.playing, isFalse);
  });
}
