import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'local_story_audio.dart';
import 'local_story_audio_fetch_stub.dart'
    if (dart.library.js_interop) 'local_story_audio_fetch_web.dart';

enum MouthState { closed, halfOpen, open }

class SpeechEnvelope {
  const SpeechEnvelope(this.frameMs, this.durationMs, this.levels);
  final int frameMs;
  final int durationMs;
  final List<double> levels;

  factory SpeechEnvelope.parse(String raw, String expectedHash) {
    final data = jsonDecode(raw);
    if (data is! Map ||
        data['schemaVersion'] != 'yorisoi-speech-envelope-v1' ||
        data['audioSha256'] != expectedHash ||
        data['frameMs'] != 40 ||
        data['durationMs'] is! int ||
        data['durationMs'] <= 0 ||
        data['durationMs'] >= 600000 ||
        data['levels'] is! List) {
      throw const FormatException('Invalid speech envelope.');
    }
    final values = data['levels'] as List;
    if (values.length != (data['durationMs'] / 40).ceil() ||
        values.any((v) => v is! num || !v.isFinite || v < 0 || v > 1)) {
      throw const FormatException('Invalid speech levels.');
    }
    return SpeechEnvelope(
      40,
      data['durationMs'] as int,
      List.unmodifiable(values.map((v) => (v as num).toDouble())),
    );
  }

  static Future<SpeechEnvelope> load(LocalStoryAudio audio) async {
    if (!kDebugMode ||
        !kIsWeb ||
        !const bool.fromEnvironment('YORISOI_VOICE_PREVIEW')) {
      throw const FormatException('Debug only.');
    }
    final uri = audio.uri.replace(
      path: audio.uri.path.replaceFirst(RegExp(r'\.wav$'), '.envelope.json'),
    );
    return SpeechEnvelope.parse(
      await fetchLocalStoryEnvelope(uri),
      audio.audioHash,
    );
  }

  MouthState at(Duration position, {required bool audible}) {
    final ms = position.inMilliseconds;
    if (!audible || ms < 0 || ms >= durationMs) return MouthState.closed;
    final amplitude = levels[ms ~/ frameMs];
    if (amplitude < .10) return MouthState.closed;
    return amplitude < .55 ? MouthState.halfOpen : MouthState.open;
  }
}
