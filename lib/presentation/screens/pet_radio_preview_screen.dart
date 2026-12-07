import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../domain/stories/story.dart';
import '../../development/local_story_audio.dart';
import '../../development/speech_envelope.dart';
import '../../domain/stories/story_draft.dart';
import '../widgets/stories/cat_speech_portrait.dart';
import '../widgets/stories/pet_speech_portrait.dart';
import '../widgets/stories/rabbit_speech_portrait.dart';
import '../widgets/stories/dog_speech_portrait.dart';
import '../widgets/stories/dolphin_speech_portrait.dart';
import '../../services/audio/preview_audio_backend.dart';
import '../widgets/stories/story_list_design.dart';

class PetRadioPreviewScreen extends StatefulWidget {
  const PetRadioPreviewScreen({
    super.key,
    required this.story,
    this.audioLoader,
    this.playerFactory,
  });

  final Story story;
  final Future<LocalStoryAudio> Function(Story)? audioLoader;
  final PreviewAudioBackend Function()? playerFactory;

  @override
  State<PetRadioPreviewScreen> createState() => _PetRadioPreviewScreenState();
}

class _PetRadioPreviewScreenState extends State<PetRadioPreviewScreen> {
  late final PreviewAudioBackend _player;
  LocalStoryAudio? _audio;
  SpeechEnvelope? _envelope;
  bool _actionBusy = false;
  bool _ready = false;
  bool _leaving = false;
  Future<void>? _playerDisposal;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = widget.playerFactory?.call() ?? JustAudioPreviewBackend();
    _loadAudio();
  }

  Future<void> _loadAudio() async {
    try {
      if (!kDebugMode) throw const FormatException('Debug only.');
      final audio = await (widget.audioLoader ?? LocalStoryAudio.load)(
        widget.story,
      );
      if (!mounted || _leaving) return;
      await _player.load(audio.uri);
      if (!mounted || _leaving) return;
      setState(() {
        _audio = audio;
        _ready = true;
      });
      if (kDebugMode) {
        try {
          final envelope = await SpeechEnvelope.load(audio);
          if (mounted && !_leaving) setState(() => _envelope = envelope);
        } catch (_) {
          // Missing/mismatched sidecar keeps the mouth closed, audio unchanged.
        }
      }
    } catch (_) {
      if (mounted && !_leaving) {
        setState(() => _error = 'このお話の未承認ローカル音声は準備中です。');
      }
    }
  }

  void _play() {
    if (!mounted || !_ready || _leaving) return;
    // just_audio play() completes on pause/end; awaiting it would block pause.
    unawaited(
      _player.play().catchError((Object _) {
        if (mounted) setState(() => _error = '音声を再生できませんでした。');
      }),
    );
  }

  Future<void> _togglePlayback() async {
    if (!_ready || _actionBusy || _leaving) return;
    _actionBusy = true;
    try {
      if (_player.processingState == ProcessingState.completed) {
        await _player.pause();
        await _player.seek(Duration.zero);
        if (mounted) _play();
      } else if (_player.playing) {
        await _player.pause();
      } else {
        _play();
      }
    } catch (_) {
      if (mounted) setState(() => _error = '音声を再生できませんでした。');
    } finally {
      _actionBusy = false;
    }
  }

  Future<void> _seek(Duration value) async {
    if (!_ready || _leaving) return;
    try {
      await _player.seek(value);
    } catch (_) {
      if (mounted) setState(() => _error = '再生位置を変更できませんでした。');
    }
  }

  // Home and route disposal share one teardown, including a pending load/play.
  Future<void> _disposePlayer() =>
      _playerDisposal ??= Future<void>.sync(_player.dispose);

  Future<void> _goHome() async {
    if (_leaving) return;
    setState(() {
      _leaving = true;
      _ready = false;
    });
    try {
      try {
        await _player.pause();
      } catch (_) {
        // Disposal must still stop/release the player if pause fails.
      }
      await _disposePlayer();
      if (!mounted) return;
      // Login/registration and session restoration retain Home at the root.
      // Reuse it so its input and Firebase session remain untouched.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      _playerDisposal = null; // Allow the user to retry teardown.
      if (!mounted) return;
      setState(() {
        _leaving = false;
        _error = '音声を停止できませんでした。もう一度ホームボタンを押してください。';
      });
    }
  }

  String _format(Duration value) {
    final minutes = value.inMinutes;
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    unawaited(_disposePlayer().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final design = StoryPetDesign.forPet(widget.story.petType);

    final screen = Scaffold(
      backgroundColor: storyPaper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(design.background, fit: BoxFit.cover),
              ),
              const Positioned.fill(
                child: ColoredBox(color: Color(0x80FBF5EF)),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const Key('pet-radio-back'),
                            onPressed: _leaving
                                ? null
                                : () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Text(
                              design.chip,
                              textAlign: TextAlign.center,
                              style: storyText(16, weight: FontWeight.w700),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: IconButton(
                              key: const Key('pet-radio-home'),
                              tooltip: 'ホーム',
                              onPressed: _leaving ? null : _goHome,
                              icon: const Icon(Icons.home_outlined, size: 22),
                              color: storyPink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'Pet Radio',
                        style: storyText(26, weight: FontWeight.w900),
                      ),
                      const SizedBox(height: 24),
                      if (kDebugMode && widget.story.petType == StoryPet.cat)
                        CatSpeechPortrait(
                          envelope: _envelope,
                          positions: _player.positionStream,
                          states: _player.playerStateStream,
                        )
                      else if (kDebugMode &&
                          widget.story.petType == StoryPet.rabbit)
                        RabbitSpeechPortrait(
                          envelope: _envelope,
                          positions: _player.positionStream,
                          states: _player.playerStateStream,
                        )
                      else if (kDebugMode &&
                          widget.story.petType == StoryPet.dog)
                        DogSpeechPortrait(
                          envelope: _envelope,
                          positions: _player.positionStream,
                          states: _player.playerStateStream,
                        )
                      else if (kDebugMode &&
                          widget.story.petType == StoryPet.dolphin)
                        DolphinSpeechPortrait(
                          envelope: _envelope,
                          positions: _player.positionStream,
                          states: _player.playerStateStream,
                        )
                      else if (kDebugMode)
                        PetSpeechPortrait(
                          pet: widget.story.petType,
                          envelope: _envelope,
                          positions: _player.positionStream,
                          states: _player.playerStateStream,
                        )
                      else
                        Image.asset(
                          design.artwork,
                          height: 240,
                          fit: BoxFit.contain,
                        ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .92),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Column(
                          children: [
                            Text(
                              widget.story.title,
                              textAlign: TextAlign.center,
                              style: storyText(20, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'ローカル音声テスト（未承認・公開不可）',
                              style: storyText(12, color: storyMuted),
                            ),
                            if (_audio != null)
                              Text(
                                _audio!.credit,
                                style: storyText(12, color: storyMuted),
                              ),
                            const SizedBox(height: 24),
                            StreamBuilder<Duration>(
                              stream: _player.positionStream,
                              builder: (context, snapshot) {
                                final position = snapshot.data ?? Duration.zero;
                                final reportedDuration = _player.duration;
                                // Web sources may initially report null or zero.
                                // Use the duration measured from this story's WAV.
                                final duration =
                                    reportedDuration != null &&
                                        reportedDuration > Duration.zero
                                    ? reportedDuration
                                    : _audio?.duration ?? Duration.zero;
                                final max = duration.inMilliseconds.toDouble();
                                return Column(
                                  children: [
                                    Slider(
                                      key: const Key('preview-audio-seek'),
                                      activeColor: storyPink,
                                      max: max > 0 ? max : 1,
                                      value: position.inMilliseconds
                                          .toDouble()
                                          .clamp(0.0, max > 0 ? max : 1.0)
                                          .toDouble(),
                                      onChanged: _ready && max > 0
                                          ? (value) {
                                              unawaited(
                                                _seek(
                                                  Duration(
                                                    milliseconds: value.round(),
                                                  ),
                                                ),
                                              );
                                            }
                                          : null,
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(_format(position)),
                                        Text(_format(duration)),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 20),
                            StreamBuilder<PlayerState>(
                              stream: _player.playerStateStream,
                              builder: (context, snapshot) {
                                final state = snapshot.data;
                                final playing =
                                    state?.playing == true &&
                                    state?.processingState !=
                                        ProcessingState.completed;

                                return SizedBox(
                                  width: 80,
                                  height: 80,
                                  child: FloatingActionButton(
                                    key: const Key('preview-audio-toggle'),
                                    tooltip: playing ? '一時停止' : '再生',
                                    backgroundColor: storyPink,
                                    foregroundColor: Colors.white,
                                    onPressed: _ready ? _togglePlayback : null,
                                    child: Icon(
                                      playing ? Icons.pause : Icons.play_arrow,
                                      size: 40,
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(_error!),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return TickerMode(enabled: !_leaving, child: screen);
  }
}
