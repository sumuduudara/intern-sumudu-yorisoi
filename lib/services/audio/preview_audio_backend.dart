import 'package:just_audio/just_audio.dart';

import '../settings/audio_preferences.dart';

/// Injectable transport for the local, unapproved Pet Radio preview only.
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

/// Optional native/asynchronous failures, separate from animation state events.
abstract interface class PreviewAudioFailureSource {
  Stream<Object> get failures;
}

class JustAudioPreviewBackend
    implements PreviewAudioBackend, PreviewAudioFailureSource {
  JustAudioPreviewBackend({AudioPreferences? preferences}) {
    _settings = AudioPreferenceBinding(
      preferences ?? AudioPreferences.instance,
      _player.setVolume,
      onFailure: _player.pause,
    );
  }
  final AudioPlayer _player = AudioPlayer();
  late final AudioPreferenceBinding _settings;
  @override
  Future<void> load(Uri uri) async {
    await _settings.synchronize();
    await _player.setUrl(uri.toString());
  }

  @override
  Future<void> play() async {
    await _settings.synchronize();
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> dispose() async {
    await _settings.dispose();
    await _player.dispose();
  }

  @override
  bool get playing => _player.playing;
  @override
  ProcessingState get processingState => _player.processingState;
  @override
  Duration? get duration => _player.duration;
  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  @override
  Stream<Object> get failures => _player.errorStream;
}
