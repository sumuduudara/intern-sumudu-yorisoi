import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import '../settings/audio_preferences.dart';
import 'mp3_media_source.dart';

/// Injectable transport shared by both Pet Radio routes.
abstract interface class PreviewAudioBackend {
  Future<void> load(Uri uri);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> dispose();
  bool get playing;
  ProcessingState get processingState;
  Duration? get duration;
  Stream<Duration> get positionStream;
  Stream<PlayerState> get playerStateStream;
}

abstract interface class VerifiedMp3Backend {
  Future<Duration?> loadMp3(Uint8List bytes);
  Stream<Duration?> get durationStream;
}

/// Optional native/asynchronous failures, separate from animation state events.
abstract interface class PreviewAudioFailureSource {
  Stream<Object> get failures;
}

class JustAudioPreviewBackend
    implements
        PreviewAudioBackend,
        PreviewAudioFailureSource,
        VerifiedMp3Backend {
  JustAudioPreviewBackend({AudioPreferences? preferences}) {
    _settings = AudioPreferenceBinding(
      preferences ?? AudioPreferences.instance,
      _player.setVolume,
      onFailure: _player.pause,
    );
  }
  final AudioPlayer _player = AudioPlayer();
  late final AudioPreferenceBinding _settings;
  Mp3MediaSource? _mp3;
  int _generation = 0;
  bool _closed = false;

  void _check(int generation) {
    if (_closed || generation != _generation) {
      throw StateError('Audio session was replaced.');
    }
  }

  @override
  Future<void> load(Uri uri) async {
    final generation = ++_generation;
    await _settings.synchronize();
    _check(generation);
    await _player.setUrl(uri.toString());
  }

  @override
  Future<Duration?> loadMp3(Uint8List bytes) async {
    final generation = ++_generation;
    await _settings.synchronize();
    _check(generation);
    final next = await Mp3MediaSource.create(bytes);
    var installed = false;
    try {
      _check(generation);
      final duration = await _player.setUrl(next.uri.toString());
      _check(generation);
      final previous = _mp3;
      _mp3 = next;
      installed = true;
      await previous?.release();
      return duration;
    } finally {
      if (!installed) await next.release();
    }
  }

  @override
  Future<void> play() async {
    final generation = _generation;
    await _settings.synchronize();
    _check(generation);
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> dispose() async {
    if (!_closed) {
      _closed = true;
      _generation++;
    }
    try {
      await _settings.dispose();
      await _player.dispose();
    } finally {
      final media = _mp3;
      _mp3 = null;
      await media?.release();
    }
  }

  @override
  bool get playing => _player.playing;
  @override
  ProcessingState get processingState => _player.processingState;
  @override
  Duration? get duration => _player.duration;
  @override
  Stream<Duration?> get durationStream => _player.durationStream;
  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  @override
  Stream<Object> get failures => _player.errorStream;
}
