import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../services/audio/story_media_loader.dart';
import 'local_story_audio_fetch_stub.dart'
    if (dart.library.js_interop) 'local_story_audio_fetch_web.dart';

/// Dolphin mouth openness on the verified 256-sample audio clock.
class DolphinVisemes {
  DolphinVisemes._(this._frames);
  final List<double> _frames;

  static const _shapes = {
    'pau': 0.0,
    'cl': 0.0,
    'm': 0.0,
    'c': .13,
    'N': .15,
    'a': .82,
    'i': .29,
    'u': .21,
    'e': .48,
    'o': .62,
    'A': .14,
    'I': .08,
    'U': .05,
    'E': .12,
    'O': .13,
  };

  static Future<DolphinVisemes?> load(
    String audioHash,
    Duration duration,
  ) async {
    if (!kDebugMode ||
        !kIsWeb ||
        !const bool.fromEnvironment('YORISOI_VOICE_PREVIEW') ||
        !['localhost', '127.0.0.1'].contains(Uri.base.host)) {
      return null;
    }
    return parse(
      await fetchLocalStoryEnvelope(
        Uri.parse('http://127.0.0.1:8895/dolphin_wav_visemes.json'),
      ),
      audioHash,
      duration,
    );
  }

  static DolphinVisemes? parse(
    String raw,
    String audioHash,
    Duration duration,
  ) {
    final data = jsonDecode(raw);
    if (data is! Map || data['version'] != 1 || data['stories'] is! Map) {
      return null;
    }
    final runs = (data['stories'] as Map)[audioHash];
    if (runs is! List ||
        duration <= Duration.zero ||
        duration >= const Duration(minutes: 10)) {
      return null;
    }
    final expected = (duration.inMicroseconds * 24000 / 256000000).round();
    final frames = <double>[];
    for (final run in runs) {
      if (run is! List ||
          run.length != 2 ||
          run[0] is! int ||
          !_shapes.containsKey(run[1])) {
        return null;
      }
      final count = run[0] as int;
      if (count <= 0 || frames.length + count > expected + 1) return null;
      frames.addAll(List.filled(count, _shapes[run[1]]!));
    }
    if (frames.isEmpty || (frames.length - expected).abs() > 1) return null;
    return DolphinVisemes._(List.unmodifiable(frames));
  }

  /// The MP3 loader has already validated the timing against the decoded MP3.
  factory DolphinVisemes.fromVerifiedTiming(StorySpeechTiming timing) {
    final frames = <double>[];
    var start = 0;
    for (final cue in timing.phonemes) {
      final openness = cue.viseme == 'closed'
          ? 0.0
          : _shapes[cue.phoneme] ?? _shapes['c']!;
      frames.addAll(List.filled((cue.endSample - start) ~/ 256, openness));
      start = cue.endSample;
    }
    return DolphinVisemes._(List.unmodifiable(frames));
  }

  double opennessAt(Duration position) {
    final at = position.inMicroseconds * 24000 / 256000000;
    final index = at.floor();
    if (index < 0 || index >= _frames.length || _frames[index] == 0) return 0;
    double sample(int i) => i < 0 || i >= _frames.length ? 0 : _frames[i];
    // Smooth over one hop on either side without carrying a shape into silence.
    final fraction = at - index;
    return fraction < .5
        ? sample(index - 1) * (.5 - fraction) + sample(index) * (.5 + fraction)
        : sample(index) * (1.5 - fraction) +
              sample(index + 1) * (fraction - .5);
  }
}
