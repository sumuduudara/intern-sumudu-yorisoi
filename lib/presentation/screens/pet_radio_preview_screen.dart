import '../widgets/stories/rabbit_room_effects.dart';
import '../widgets/stories/pet_environment_integration.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../app/account_boundary.dart';
import '../../domain/stories/story.dart';
import '../../development/local_story_audio.dart';
import '../../development/local_mp3_preview.dart';
import '../../development/speech_envelope.dart';
import '../../development/dolphin_visemes.dart';
import '../../domain/stories/story_draft.dart';
import '../widgets/stories/cat_speech_portrait.dart';
import '../widgets/stories/cat_radio_room_view.dart';
import '../widgets/stories/cat_room_design.dart';
import '../widgets/stories/pet_speech_portrait.dart';
import '../widgets/stories/rabbit_speech_portrait.dart';
import '../widgets/stories/dog_speech_portrait.dart';
import '../widgets/stories/dog_room_view.dart';
import '../widgets/stories/dolphin_speech_portrait.dart';
import '../widgets/stories/dolphin_original_body.dart';
import '../widgets/stories/dolphin_room_view.dart';
import '../../services/audio/preview_audio_backend.dart';
import '../../services/audio/story_media_loader.dart';
import '../../services/settings/audio_preferences.dart';
import '../widgets/stories/story_list_design.dart';

typedef RadioSync = ({
  Duration duration,
  Stream<Duration> position,
  Stream<Duration?> durationUpdates,
  Stream<PlayerState> states,
  StorySpeechTiming? timing,
});

class PetRadioPreviewScreen extends StatelessWidget {
  const PetRadioPreviewScreen({
    super.key,
    required this.story,
    this.audioLoader,
    this.playerFactory,
    this.envelopeLoader,
    this.dolphinVisemesLoader,
    this.preferences,
  }) : mp3Loader = null,
       published = false,
       onSynchronization = null;

  const PetRadioPreviewScreen.published({
    super.key,
    required this.story,
    required this.mp3Loader,
    this.playerFactory,
    this.preferences,
    this.onSynchronization,
  }) : published = true,
       audioLoader = null,
       envelopeLoader = null,
       dolphinVisemesLoader = null;

  const PetRadioPreviewScreen.localMp3({
    super.key,
    required this.story,
    required this.mp3Loader,
    this.playerFactory,
    this.preferences,
    this.onSynchronization,
  }) : published = false,
       audioLoader = null,
       envelopeLoader = null,
       dolphinVisemesLoader = null;

  final Story story;
  final Future<StoryMediaPayload> Function()? mp3Loader;
  final bool published;
  final ValueChanged<RadioSync>? onSynchronization;
  final AudioPreferences? preferences;
  final Future<LocalStoryAudio> Function(Story)? audioLoader;
  final PreviewAudioBackend Function()? playerFactory;
  final Future<SpeechEnvelope> Function(LocalStoryAudio)? envelopeLoader;
  final Future<DolphinVisemes?> Function(LocalStoryAudio)? dolphinVisemesLoader;

  // A replacement story must own a fresh player, subscriptions and load state.
  @override
  Widget build(BuildContext context) => _RadioSession(
    key: ValueKey((
      story.storyId,
      story.revision,
      story.audioDelivery?.buildId,
      published,
      mp3Loader != null,
    )),
    screen: this,
  );
}

class _RadioSession extends StatefulWidget {
  const _RadioSession({required super.key, required this.screen});
  final PetRadioPreviewScreen screen;

  @override
  State<_RadioSession> createState() => _RadioSessionState();
}

class _RadioSessionState extends State<_RadioSession> {
  PetRadioPreviewScreen get screen => widget.screen;
  late final PreviewAudioBackend _player;
  // Retain the stream identities when optional timing arrives mid-playback.
  late final Stream<Duration> _positions = _player.positionStream;
  late final Stream<PlayerState> _states = _player.playerStateStream;
  LocalStoryAudio? _audio;
  Duration? _mp3Duration;
  String? _mp3Credit;
  String? _timingNotice;
  Future<void>? _previousRelease;
  static _RadioSessionState? _activeMp3;
  SpeechEnvelope? _envelope;
  DolphinVisemes? _dolphinVisemes;
  bool _actionBusy = false;
  bool _ready = false;
  bool _leaving = false;
  Future<void>? _playerDisposal;
  StreamSubscription<Object>? _failures;
  bool _loadBusy = false;
  bool _exitError = false;
  String? _error;
  String? _autoPlayNotice;
  bool _initialPlaybackHandled = false;
  bool _userPlaybackInteracted = false;
  bool _manualToggle = false;
  int _loadGeneration = 0;

  AccountLifetime? _account;

  @override
  void initState() {
    super.initState();
    _account = AccountLifetime.of(context);
    _account?.addListener(_endSession);
    _player =
        screen.playerFactory?.call() ??
        JustAudioPreviewBackend(preferences: screen.preferences);
    if (screen.mp3Loader != null) {
      final previous = _activeMp3;
      _activeMp3 = this;
      if (previous != null) {
        previous._endSession();
        _previousRelease = previous._releaseWithPredecessor();
      }
    }
    final player = _player;
    if (player is PreviewAudioFailureSource) {
      _failures = (player as PreviewAudioFailureSource).failures.listen((_) {
        if (_ready) _playbackFailed();
      });
    }
    if (_account?.ended == true) {
      _endSession();
    } else {
      _loadAudio();
    }
  }

  void _endSession() {
    if (_leaving) return;
    _leaving = true;
    _ready = false;
    _loadGeneration++;
    _cancelMetadata?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    // Stop immediately even when the settings binding delays disposal.
    unawaited(Future<void>.sync(_player.pause).catchError((Object _) {}));
    unawaited(_disposePlayer().catchError((Object _) {}));
  }

  Future<void> _loadAudio({bool retry = false}) async {
    if (_loadBusy || _leaving) return;
    _loadBusy = true;
    final generation = ++_loadGeneration;
    try {
      if (retry) {
        _cancelMetadata?.call();
        setState(() {
          _error = null;
          _ready = false;
          _envelope = null;
          _mp3Duration = null;
          _mp3Credit = null;
          _timingNotice = null;
          _dolphinVisemes = null;
          _autoPlayNotice = null;
        });
        await _player.pause();
        if (!mounted || _leaving) return;
      }
      final loadMp3 = screen.mp3Loader;
      if (loadMp3 != null) {
        if (screen.published) {
          if (!screen.story.isPublishable ||
              screen.story.audioDelivery == null) {
            throw const StoryPlaybackException(StoryPlaybackError.withdrawn);
          }
        } else if (!localMp3PreviewEnabled || screen.story.isPublishable) {
          throw const StoryPlaybackException(StoryPlaybackError.permission);
        }
        await _previousRelease?.timeout(const Duration(seconds: 10));
        if (!_live(generation)) return;
        final payload = await loadMp3().timeout(const Duration(seconds: 20));
        if (!_live(generation)) return;
        final transport = _player;
        if (transport is! VerifiedMp3Backend) {
          throw StateError('MP3 backend required.');
        }
        final verified = transport as VerifiedMp3Backend;
        final actual = await verified
            .loadMp3(payload.bytes)
            .timeout(const Duration(seconds: 30));
        if (!_live(generation)) return;
        if (actual == null ||
            (actual - payload.duration).abs() >
                const Duration(milliseconds: 24)) {
          throw const StoryPlaybackException(StoryPlaybackError.invalid);
        }
        setState(() {
          _mp3Duration = payload.duration;
          _mp3Credit = payload.credit;
          _ready = true;
        });
        _scheduleAutoplay(generation, retry);
        _notifySynchronization(verified, payload.duration);
        unawaited(_loadVerifiedTiming(payload, verified, generation));
      } else {
        if (!kDebugMode) throw const FormatException('Debug only.');
        final audio = await (screen.audioLoader ?? LocalStoryAudio.load)(
          screen.story,
        ).timeout(const Duration(seconds: 20));
        if (!_live(generation)) return;
        await _player.load(audio.uri).timeout(const Duration(seconds: 30));
        if (!_live(generation)) return;
        setState(() {
          _audio = audio;
          _ready = true;
        });
        _scheduleAutoplay(generation, retry);
        unawaited(_loadAnimationMetadata(audio, generation));
      }
    } on StoryPlaybackException catch (error) {
      if (_live(generation)) setState(() => _error = error.error.message);
    } on TimeoutException {
      if (mounted && !_leaving) {
        setState(() => _error = '音声の読み込みに時間がかかっています。接続を確認してください。');
      }
    } catch (_) {
      if (mounted && !_leaving) {
        setState(
          () => _error = screen.mp3Loader == null
              ? 'このお話の未承認ローカル音声は準備中です。'
              : '音声を読み込めませんでした。もう一度お試しください。',
        );
      }
    } finally {
      if (mounted && !_leaving) {
        setState(() => _loadBusy = false);
      } else {
        _loadBusy = false;
      }
    }
  }

  bool _live(int generation) =>
      mounted && !_leaving && generation == _loadGeneration;

  void _scheduleAutoplay(int generation, bool retry) {
    if ((screen.published || !retry) && !_initialPlaybackHandled) {
      _initialPlaybackHandled = true;
      unawaited(_autoPlayOnEntry(generation));
    }
  }

  void _notifySynchronization(
    VerifiedMp3Backend player,
    Duration duration, [
    StorySpeechTiming? timing,
  ]) {
    screen.onSynchronization?.call((
      duration: duration,
      position: _positions,
      durationUpdates: player.durationStream,
      states: _states,
      timing: timing,
    ));
  }

  VoidCallback? _cancelMetadata;

  Future<T?> _waitMetadata<T>(Future<T> source) async {
    final cancelled = Completer<T?>();
    final timer = Timer(
      const Duration(seconds: 15),
      () => cancelled.complete(null),
    );
    void cancel() {
      timer.cancel();
      if (!cancelled.isCompleted) cancelled.complete(null);
    }

    _cancelMetadata = cancel;
    try {
      return await Future.any<T?>([source, cancelled.future]);
    } finally {
      timer.cancel();
      if (identical(_cancelMetadata, cancel)) _cancelMetadata = null;
    }
  }

  Future<void> _loadVerifiedTiming(
    StoryMediaPayload payload,
    VerifiedMp3Backend player,
    int generation,
  ) async {
    try {
      final timing = await _waitMetadata(payload.loadTiming());
      if (!_current(generation)) return;
      if (timing != null) {
        final visemes = screen.story.petType == StoryPet.dolphin
            ? DolphinVisemes.fromVerifiedTiming(timing)
            : null;
        setState(() {
          _envelope = timing.envelope;
          _dolphinVisemes = visemes;
        });
        _notifySynchronization(player, payload.duration, timing);
        return;
      }
    } catch (_) {
      if (!_current(generation)) return;
    }
    setState(() => _timingNotice = '口の動きのデータを確認できませんでした。音声は再生できます。');
  }

  bool _current(int generation) =>
      mounted &&
      !_leaving &&
      _ready &&
      _error == null &&
      generation == _loadGeneration;

  Future<DolphinVisemes?> _loadDolphinVisemes(LocalStoryAudio audio) =>
      DolphinVisemes.load(audio.audioHash, audio.duration);

  Future<void> _loadAnimationMetadata(
    LocalStoryAudio audio,
    int generation,
  ) async {
    try {
      if (screen.story.petType == StoryPet.dolphin) {
        final visemes = await _waitMetadata(
          (screen.dolphinVisemesLoader ?? _loadDolphinVisemes)(audio),
        );
        if (_current(generation) && identical(_audio, audio)) {
          setState(() => _dolphinVisemes = visemes);
        }
        return;
      }
      final envelope = await _waitMetadata(
        (screen.envelopeLoader ?? SpeechEnvelope.load)(audio),
      );
      if (_current(generation) && identical(_audio, audio)) {
        setState(() => _envelope = envelope);
      }
    } catch (_) {
      // Optional animation metadata. Keep the mouth closed and audio usable.
    }
  }

  Future<void> _autoPlayOnEntry(int generation) async {
    final settings = screen.preferences ?? AudioPreferences.instance;
    await settings.load();
    if (!mounted) return;
    if (!_current(generation) ||
        !settings.autoPlay ||
        _userPlaybackInteracted ||
        _player.playing ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    try {
      // Called unawaited by the loader. play() may last until pause or end.
      await _player.play();
    } catch (_) {
      if (!_current(generation) || _manualToggle) return;
      // just_audio can optimistically mark a rejected request as playing.
      // Serialize the reset with the toggle so a late pause cannot stop a new play.
      _actionBusy = true;
      try {
        if (_player.playing) await _player.pause();
        if (!_current(generation)) return;
        setState(() => _autoPlayNotice = '自動再生できませんでした。再生ボタンを押してください。');
      } catch (_) {
        if (_current(generation)) _playbackFailed();
      } finally {
        _actionBusy = false;
      }
    }
  }

  void _playbackFailed({String message = '音声を再生できませんでした。'}) {
    if (!mounted || _leaving) return;
    _cancelMetadata?.call();
    setState(() {
      _ready = false;
      _error = message;
    });
    // An asynchronous decoder/network failure must not leave speech moving.
    unawaited(_player.pause().catchError((Object _) {}));
  }

  // Retry this exact story/revision without repeating the initial autoplay attempt.
  Future<void> _retryAudio() => _loadAudio(retry: true);

  void _play() {
    if (!mounted || !_ready || _leaving) return;
    if (_autoPlayNotice != null) setState(() => _autoPlayNotice = null);
    // just_audio play() completes on pause/end; awaiting it would block pause.
    final generation = _loadGeneration;
    unawaited(
      _player.play().catchError((Object _) {
        if (_current(generation)) _playbackFailed();
      }),
    );
  }

  Future<void> _togglePlayback() async {
    if (!_ready || _actionBusy || _leaving) return;
    _userPlaybackInteracted = true;
    _manualToggle = true;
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
      _playbackFailed();
    } finally {
      _actionBusy = false;
    }
  }

  Future<void> _seek(Duration value) async {
    if (!_ready || _leaving) return;
    _userPlaybackInteracted = true;
    try {
      await _player.seek(value);
    } catch (_) {
      _playbackFailed(message: '再生位置を変更できませんでした。');
    }
  }

  // Home and route disposal share one teardown, including a pending load/play.
  Future<void> _disposePlayer() =>
      _playerDisposal ??= Future<void>.sync(_player.dispose);

  Future<void> _releaseWithPredecessor() async {
    await Future.wait<void>([?_previousRelease, _disposePlayer()]);
  }

  Future<void> _leave({required bool home}) async {
    if (_leaving) return;
    _cancelMetadata?.call();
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
      final navigator = Navigator.of(context);
      if (home) {
        navigator.popUntil((route) => route.isFirst);
      } else if (navigator.canPop()) {
        navigator.pop();
      }
    } catch (_) {
      _playerDisposal = null; // Allow the user to retry teardown.
      if (!mounted) return;
      setState(() {
        _leaving = false;
        _exitError = true;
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
    _cancelMetadata?.call();
    // Silence even when the navigation uses the platform back gesture.
    if (!_leaving && _player.playing) {
      unawaited(Future<void>.sync(_player.pause).catchError((Object _) {}));
    }
    _leaving = true;
    _loadGeneration++;
    final released = _releaseWithPredecessor().catchError((Object _) {});
    if (identical(_activeMp3, this)) {
      unawaited(
        released.then((_) {
          if (identical(_activeMp3, this)) _activeMp3 = null;
        }),
      );
    }
    _account?.removeListener(_endSession);
    unawaited(_failures?.cancel());
    unawaited(released);
    super.dispose();
  }

  Widget _playbackStatus() => StreamBuilder<PlayerState>(
    stream: _states,
    initialData: PlayerState(_player.playing, _player.processingState),
    builder: (context, snapshot) {
      final processing = snapshot.data?.processingState;
      final waiting =
          _error == null &&
          (!_ready ||
              processing == ProcessingState.loading ||
              processing == ProcessingState.buffering);
      final completed = _ready && processing == ProcessingState.completed;
      if (!waiting &&
          !completed &&
          _error == null &&
          _autoPlayNotice == null &&
          _timingNotice == null) {
        return const SizedBox.shrink();
      }
      return Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            children: [
              if (waiting)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              Text(
                _error ??
                    _autoPlayNotice ??
                    (completed
                        ? '再生が終わりました。もう一度聴けます。'
                        : (waiting
                              ? (_ready ? '音声を読み込んでいます…' : '音声を準備しています…')
                              : _timingNotice ?? '')),
                key: const Key('pet-radio-playback-status'),
                textAlign: TextAlign.center,
                style: storyText(13, color: storyMuted),
              ),
              if (_error != null && !_exitError)
                TextButton(
                  key: const Key('pet-radio-audio-retry'),
                  onPressed: _loadBusy || _leaving ? null : _retryAudio,
                  child: const Text('もう一度読み込む'),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _navigation(StoryPetDesign design, {bool catRoom = false}) => Row(
    children: [
      IconButton(
        key: const Key('pet-radio-back'),
        onPressed: _leaving ? null : () => _leave(home: false),
        icon: const Icon(Icons.arrow_back),
        color: catRoom ? catInk : null,
      ),
      Expanded(
        child: Text(
          catRoom ? 'ねこのラジオ・Cat' : design.chip,
          textAlign: TextAlign.center,
          style: storyText(
            16,
            color: catRoom ? catInk : storyInk,
            weight: FontWeight.w700,
          ),
        ),
      ),
      SizedBox(
        width: 48,
        child: IconButton(
          key: const Key('pet-radio-home'),
          tooltip: 'ホーム',
          onPressed: _leaving ? null : () => _leave(home: true),
          icon: const Icon(Icons.home_outlined, size: 22),
          color: catRoom ? catRose : storyPink,
        ),
      ),
    ],
  );

  Widget _progressControls({bool compact = false, Color? tint}) =>
      StreamBuilder<Duration>(
        stream: _positions,
        builder: (context, snapshot) {
          final position = snapshot.data ?? Duration.zero;
          final reportedDuration = _player.duration;
          // Web sources may initially report null or zero.
          // Use the duration measured from this story's WAV.
          final duration =
              reportedDuration != null && reportedDuration > Duration.zero
              ? reportedDuration
              : _mp3Duration ?? _audio?.duration ?? Duration.zero;
          final max = duration.inMilliseconds.toDouble();
          return Column(
            children: [
              Slider(
                key: const Key('preview-audio-seek'),
                activeColor:
                    tint ??
                    (screen.story.petType == StoryPet.dolphin
                        ? dolphinRoomBlue
                        : storyPink),
                inactiveColor: tint == null
                    ? (screen.story.petType == StoryPet.dolphin
                          ? const Color(0xFFD5E5F3)
                          : null)
                    : catTrack,
                max: max > 0 ? max : 1,
                value: position.inMilliseconds
                    .toDouble()
                    .clamp(0.0, max > 0 ? max : 1.0)
                    .toDouble(),
                onChanged: _ready && max > 0
                    ? (value) {
                        unawaited(_seek(Duration(milliseconds: value.round())));
                      }
                    : null,
              ),
              if (compact)
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        _format(position),
                        style: storyText(
                          tint == null ? 12 : 13,
                          color: tint == null ? storyInk : catInk,
                        ),
                      ),
                      Text(
                        _format(duration),
                        style: storyText(
                          tint == null ? 12 : 13,
                          color: tint == null ? storyInk : catInk,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Text(_format(position)), Text(_format(duration))],
                ),
            ],
          );
        },
      );

  Widget _playbackToggle({bool compact = false}) => StreamBuilder<PlayerState>(
    stream: _states,
    builder: (context, snapshot) {
      final state = snapshot.data;
      final playing =
          state?.playing == true &&
          state?.processingState != ProcessingState.completed;

      return SizedBox(
        width: compact
            ? 56
            : (screen.story.petType == StoryPet.dolphin ? 72 : 80),
        height: compact
            ? 56
            : (screen.story.petType == StoryPet.dolphin ? 72 : 80),
        child: FloatingActionButton(
          key: const Key('preview-audio-toggle'),
          tooltip: playing ? '一時停止' : '再生',
          backgroundColor: storyPink,
          foregroundColor: Colors.white,
          shape: screen.story.petType == StoryPet.dolphin
              ? const CircleBorder()
              : null,
          onPressed: _ready ? _togglePlayback : null,
          child: Icon(
            playing ? Icons.pause : Icons.play_arrow,
            size: compact ? 30 : 40,
          ),
        ),
      );
    },
  );

  Widget _audioControls({bool compact = false}) => Container(
    key: screen.story.petType == StoryPet.dolphin
        ? const Key('dolphin-audio-card')
        : null,
    padding: EdgeInsets.all(
      compact ? 14 : (screen.story.petType == StoryPet.dolphin ? 18 : 22),
    ),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(compact ? 24 : 28),
    ),
    child: Column(
      children: [
        Text(
          screen.story.title,
          textAlign: TextAlign.center,
          style: storyText(compact ? 18 : 20, weight: FontWeight.w700),
        ),
        SizedBox(height: compact ? 4 : 8),
        if (!screen.published)
          Text(
            'ローカル音声テスト（未承認・公開不可）',
            style: storyText(compact ? 11 : 12, color: storyMuted),
          ),
        Text(
          '事前収録のお話です（生配信ではありません）',
          key: const Key('pet-radio-prerecorded'),
          textAlign: TextAlign.center,
          style: storyText(11, color: storyMuted),
        ),
        if (_mp3Credit != null || _audio != null)
          Text(
            _mp3Credit ?? _audio!.credit,
            style: storyText(compact ? 11 : 12, color: storyMuted),
          ),
        SizedBox(
          height: compact
              ? 8
              : (screen.story.petType == StoryPet.dolphin ? 14 : 24),
        ),
        if (compact)
          Row(
            children: [
              _playbackToggle(compact: true),
              const SizedBox(width: 8),
              Expanded(child: _progressControls(compact: true)),
            ],
          )
        else ...[
          _progressControls(),
          SizedBox(height: screen.story.petType == StoryPet.dolphin ? 12 : 20),
          _playbackToggle(),
        ],
        _playbackStatus(),
      ],
    ),
  );

  Widget _catPlaybackToggle({bool compact = false}) =>
      StreamBuilder<PlayerState>(
        stream: _states,
        builder: (context, snapshot) {
          final state = snapshot.data;
          final playing =
              state?.playing == true &&
              state?.processingState != ProcessingState.completed;
          return Container(
            width: compact ? 60 : 72,
            height: compact ? 60 : 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [catPlayTop, catPlayBottom],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x30C48895),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: FloatingActionButton(
              key: const Key('preview-audio-toggle'),
              tooltip: playing ? '一時停止' : '再生',
              onPressed: _ready ? _togglePlayback : null,
              elevation: 0,
              focusElevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                playing ? Icons.pause : Icons.play_arrow,
                size: compact ? 32 : 38,
              ),
            ),
          );
        },
      );

  Widget _catProgress() => SliderTheme(
    data: SliderTheme.of(context).copyWith(
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
    ),
    child: _progressControls(compact: true, tint: catRose),
  );

  Widget _catAudioControls({bool compact = false}) => Container(
    key: const Key('cat-final-audio-card'),
    padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24, vertical: 14),
    decoration: BoxDecoration(
      color: catCard.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(42),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          screen.story.title,
          textAlign: TextAlign.center,
          style: storyText(
            compact ? 18 : 20,
            color: catInk,
            weight: FontWeight.w700,
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Column(
            children: [
              if (!screen.published)
                Text(
                  'ローカル音声テスト（未承認・公開不可）',
                  textAlign: TextAlign.center,
                  style: storyText(compact ? 11 : 12, color: catMuted),
                ),
              Text(
                '事前収録のお話です（生配信ではありません）',
                key: const Key('pet-radio-prerecorded'),
                textAlign: TextAlign.center,
                style: storyText(11, color: catMuted),
              ),
              if (_mp3Credit != null || _audio != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    _mp3Credit ?? _audio!.credit,
                    textAlign: TextAlign.center,
                    style: storyText(compact ? 11 : 12, color: catMuted),
                  ),
                ),
            ],
          ),
        ),
        if (compact)
          Row(
            children: [
              _catPlaybackToggle(compact: true),
              const SizedBox(width: 12),
              Expanded(child: _catProgress()),
            ],
          )
        else ...[
          _catProgress(),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _catPlaybackToggle(),
          ),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: _playbackStatus(),
        ),
      ],
    ),
  );

  bool _showAnimatedPortrait(BuildContext context) {
    if (screen.mp3Loader == null) return kDebugMode;
    return (screen.published || localMp3PreviewEnabled) &&
        _current(_loadGeneration) &&
        _envelope != null &&
        !MediaQuery.disableAnimationsOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final design = StoryPetDesign.forPet(screen.story.petType);
    final animatePortrait = _showAnimatedPortrait(context);

    if ((kDebugMode || screen.mp3Loader != null) &&
        screen.story.petType == StoryPet.cat) {
      return TickerMode(
        enabled: !_leaving && _error == null,
        child: Scaffold(
          backgroundColor: catCanvas,
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: SizedBox.expand(
                child: CatRadioRoomView(
                  navigation: _navigation(design, catRoom: true),
                  playerStates: _states,
                  initialPlayerState: PlayerState(
                    _player.playing,
                    _player.processingState,
                  ),
                  // Approved Cat Room: keep the original seated portrait.
                  // Audio readiness must never enable the legacy walking rig.
                  walkingEnabled: false,
                  envelope: _envelope,
                  positions: _positions,
                  portrait: animatePortrait
                      ? CatSpeechPortrait(
                          animateTail: true,
                          envelope: _envelope,
                          positions: _positions,
                          states: _states,
                        )
                      : Image.asset(design.artwork, fit: BoxFit.contain),
                  controls: _catAudioControls(
                    compact: MediaQuery.sizeOf(context).height < 800,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final scaffold = Scaffold(
      backgroundColor: storyPaper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: Stack(
            children: [
              Positioned.fill(
                child: screen.story.petType == StoryPet.rabbit
                    ? const RabbitGardenBackground()
                    : screen.story.petType == StoryPet.dog
                    ? const DogRoomBackdrop()
                    : screen.story.petType == StoryPet.dolphin
                    ? const DolphinRoomBackdrop()
                    : Image.asset(design.background, fit: BoxFit.cover),
              ),
              if (screen.story.petType == StoryPet.rabbit)
                const Positioned.fill(child: RabbitRoomEffects())
              else if (screen.story.petType != StoryPet.dog &&
                  screen.story.petType != StoryPet.dolphin)
                const Positioned.fill(
                  child: ColoredBox(color: Color(0x80FBF5EF)),
                ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      _navigation(design),
                      const SizedBox(height: 28),
                      Text(
                        'Pet Radio',
                        style: storyText(26, weight: FontWeight.w900),
                      ),
                      const SizedBox(height: 24),
                      if (animatePortrait &&
                          screen.story.petType == StoryPet.rabbit)
                        PetEnvironmentIntegration(
                          pet: StoryPet.rabbit,
                          child: RabbitSpeechPortrait(
                            envelope: _envelope,
                            positions: _positions,
                            states: _states,
                          ),
                        )
                      else if (animatePortrait &&
                          screen.story.petType == StoryPet.dog)
                        PetEnvironmentIntegration(
                          pet: StoryPet.dog,
                          child: DogSpeechPortrait(
                            envelope: _envelope,
                            positions: _positions,
                            states: _states,
                          ),
                        )
                      else if (animatePortrait &&
                          screen.story.petType == StoryPet.dolphin)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: PetEnvironmentIntegration(
                            pet: StoryPet.dolphin,
                            child: DolphinSpeechPortrait(
                              height: 288,
                              visemes: _dolphinVisemes,
                              composeBody: (portrait) =>
                                  DolphinOriginalBody(portrait: portrait),
                              envelope: _envelope,
                              positions: _positions,
                              states: _states,
                            ),
                          ),
                        )
                      else if (animatePortrait)
                        PetSpeechPortrait(
                          pet: screen.story.petType,
                          envelope: _envelope,
                          positions: _positions,
                          states: _states,
                        )
                      else
                        Image.asset(
                          design.artwork,
                          height: 240,
                          fit: BoxFit.contain,
                        ),
                      const SizedBox(height: 24),
                      _audioControls(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return TickerMode(enabled: !_leaving && _error == null, child: scaffold);
  }
}
