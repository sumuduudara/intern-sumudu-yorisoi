// Test-only host for retained, inactive choreography. Never used by main.dart.
// Keep the legacy rig/controller assertions without enabling it in Pet Radio.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:yorisoi/app/theme/app_theme.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_design.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_room_walker.dart';
import 'package:yorisoi/presentation/widgets/stories/cat_speech_portrait.dart';

import '../local_story_audio_test.dart' show FakeAudio;
import '../cat_room_walker_test.dart' show diagnostic;

Future<FakeAudio> openExperimentalCatRoom(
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
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: _ExperimentalRoom(audio: audio),
    ),
  );
  await tester.runAsync(() async {
    final context = tester.element(find.byType(CatRoomWalker));
    for (final asset in [
      '${catFinalAssetPath}background.png',
      catPortraitAsset,
      ...catRoomActivityAssets,
    ]) {
      await precacheImage(AssetImage(asset), context);
    }
  });
  for (
    var i = 0;
    i < 500 && !diagnostic<bool>(tester, 'roomAssetsReady');
    i++
  ) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  expect(diagnostic<bool>(tester, 'roomAssetsReady'), true);
  await tester.pump();
  return audio;
}

class _ExperimentalRoom extends StatefulWidget {
  const _ExperimentalRoom({required this.audio});
  final FakeAudio audio;
  @override
  State<_ExperimentalRoom> createState() => _ExperimentalRoomState();
}

class _ExperimentalRoomState extends State<_ExperimentalRoom> {
  @override
  void dispose() {
    unawaited(widget.audio.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RepaintBoundary(
      key: const Key('cat-room-test-capture'),
      child: StreamBuilder<PlayerState>(
        stream: widget.audio.states.stream,
        initialData: PlayerState(false, ProcessingState.ready),
        builder: (context, snapshot) => Column(
          children: [
            const SizedBox(height: 48),
            SizedBox(
              height: 390 / catSceneAspect,
              width: 390,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      '${catFinalAssetPath}background.png',
                      key: const Key('cat-radio-room-background'),
                      fit: BoxFit.fill,
                    ),
                  ),
                  Positioned.fill(
                    child: CatRoomWalker(
                      enabled: true,
                      playerStates: widget.audio.states.stream,
                      initialPlayerState: snapshot.data,
                      positions: widget.audio.positions.stream,
                      portrait: CatSpeechPortrait(
                        envelope: null,
                        positions: widget.audio.positions.stream,
                        states: widget.audio.states.stream,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Column(
              children: [
                Slider(
                  key: const Key('preview-audio-seek'),
                  value: 0,
                  onChanged: (v) =>
                      widget.audio.seek(Duration(milliseconds: v.round())),
                  max: 150000,
                ),
                FloatingActionButton(
                  key: const Key('preview-audio-toggle'),
                  onPressed: () => widget.audio.playing
                      ? widget.audio.pause()
                      : widget.audio.play(),
                  child: Icon(
                    widget.audio.playing ? Icons.pause : Icons.play_arrow,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
