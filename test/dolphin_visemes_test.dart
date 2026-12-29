import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/development/dolphin_visemes.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/services/audio/story_media_loader.dart';

import 'support/fake_story_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'development WAV timing is excluded from the Flutter asset manifest',
    () async {
      final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
      expect(
        assets.listAssets().where(
          (asset) =>
              asset.endsWith('/visemes.json') ||
              asset.endsWith('/dolphin_wav_visemes.json'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'mora vowels and pauses follow the audio position, including a seek',
    () {
      const duration = Duration(milliseconds: 352);
      final raw = jsonEncode({
        'version': 1,
        'stories': {
          'wav': [
            [8, 'pau'],
            [8, 'a'],
            [8, 'u'],
            [9, 'pau'],
          ],
        },
      });
      final shape = DolphinVisemes.parse(raw, 'wav', duration)!;
      expect(shape.opennessAt(const Duration(milliseconds: 40)), 0);
      expect(shape.opennessAt(const Duration(milliseconds: 125)), .82);
      expect(
        shape.opennessAt(const Duration(milliseconds: 215)),
        closeTo(.21, 1e-9),
      );
      expect(shape.opennessAt(const Duration(milliseconds: 270)), 0);
      expect(shape.opennessAt(const Duration(milliseconds: 125)), .82);
      expect(shape.opennessAt(duration), 0);
      expect(DolphinVisemes.parse(raw, 'different', duration), isNull);
      expect(
        DolphinVisemes.parse(raw, 'wav', const Duration(seconds: 1)),
        isNull,
      );
    },
  );

  test('verified MP3 timing preserves Dolphin vowel shapes and silence', () {
    final story = storyFixture(emotion: EmotionCategory.calm);
    final hash = 'a' * 64;
    final identity = {
      'storyId': story.storyId,
      'revision': story.revision,
      'audioSha256': hash,
    };
    Uint8List encode(Map<String, Object> data) =>
        Uint8List.fromList(utf8.encode(jsonEncode({...identity, ...data})));

    final timing = StorySpeechTiming.parse(
      phonemes: encode({
        'schemaVersion': 'yorisoi-phoneme-timeline-v1',
        'petType': 'dolphin',
        'sampleRateHz': 24000,
        'clock': 'gapless-decoded-pcm',
        'decodedSamples': 9216,
        'runs': [
          [3072, 'a', 'open'],
          [3072, 'pau', 'closed'],
          [3072, 'o', 'rounded'],
        ],
      }),
      envelope: encode({
        'schemaVersion': 'yorisoi-speech-envelope-v1',
        'frameMs': 40,
        'durationMs': 384,
        'levels': List.filled(10, 0),
      }),
      story: story,
      audioHash: hash,
      samples: 9216,
    );
    final shapes = DolphinVisemes.fromVerifiedTiming(timing);
    expect(
      shapes.opennessAt(const Duration(milliseconds: 60)),
      closeTo(.82, 1e-9),
    );
    expect(shapes.opennessAt(const Duration(milliseconds: 180)), 0);
    expect(
      shapes.opennessAt(const Duration(milliseconds: 300)),
      closeTo(.62, 1e-9),
    );
    expect(shapes.opennessAt(const Duration(milliseconds: 384)), 0);
  });

  test('all six bundled Dolphin WAV hashes have valid lip timing', () {
    final raw = File('tool/dolphin_wav_visemes.json').readAsStringSync();
    final stories = (jsonDecode(raw) as Map)['stories'] as Map;
    expect(stories.length, 6);
    for (final entry in stories.entries) {
      expect(entry.key, matches(r'^[0-9a-f]{64}$'));
      final frames = (entry.value as List).fold<int>(
        0,
        (sum, run) => sum + (run[0] as int),
      );
      final duration = Duration(
        microseconds: (frames * 256000000 / 24000).round(),
      );
      expect(
        DolphinVisemes.parse(raw, entry.key as String, duration),
        isNotNull,
      );
    }
  });
}
