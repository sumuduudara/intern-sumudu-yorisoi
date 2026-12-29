import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/domain/stories/story.dart';
import 'package:yorisoi/services/audio/story_media_loader.dart';

import 'fake_story_repository.dart';

/// Synthetic structural MPEG fixture. Real decoding is verified in Chrome.
class RegisteredAudioFixture {
  RegisteredAudioFixture({
    int number = 1,
    EmotionCategory emotion = EmotionCategory.happy,
  }) {
    final data = storyFixture(number: number, emotion: emotion).toJson();
    final pet = data['petType'] as String;
    const credits = {
      'cat': 'VOICEVOX:ずんだもん',
      'rabbit': 'VOICEVOX:雨晴はう',
      'dog': 'VOICEVOX:雀松朱司',
      'dolphin': 'VOICEVOX:白上虎太郎',
    };
    final id = data['storyId'] as String;
    final revision = data['revision'] as int;
    final frames = 46;
    bytes = Uint8List((frames + 1) * 288);
    for (var offset = 0; offset < bytes.length; offset += 288) {
      bytes.setAll(offset, [255, 243, 164, 192]);
    }
    bytes.setAll(13, ascii.encode('Info'));
    final header = ByteData.sublistView(bytes);
    header.setUint32(17, 15);
    header.setUint32(21, frames);
    header.setUint32(25, bytes.length);
    bytes.setAll(154, [36, 5, 64]); // delay 576, padding 1344
    final hash = sha256.convert(bytes).toString();
    const samples = 24576;
    final bind = {'storyId': id, 'revision': revision, 'audioSha256': hash};
    final width = bytes.length ~/ 3;
    parts = <String, Uint8List>{
      'mp3_0': bytes.sublist(0, width),
      'mp3_1': bytes.sublist(width, 2 * width),
      'mp3_2': bytes.sublist(2 * width),
      'phonemes': _encode({
        ...bind,
        'schemaVersion': 'yorisoi-phoneme-timeline-v1',
        'petType': pet,
        'clock': 'gapless-decoded-pcm',
        'sampleRateHz': 24000,
        'decodedSamples': samples,
        'runs': [
          [samples, 'a', 'open'],
        ],
      }),
      'envelope': _encode({
        ...bind,
        'schemaVersion': 'yorisoi-speech-envelope-v1',
        'durationMs': 1024,
        'frameMs': 40,
        'levels': List.filled(26, .5),
      }),
    };
    final config = 'a' * 64;
    story = Story.fromJson({
      ...data,
      'audioPath': null,
      'duration': 1.024,
      'contentSha256': sha256
          .convert(utf8.encode(data['storyText'] as String))
          .toString(),
      'audioDelivery': {
        'schemaVersion': 'yorisoi-firestore-media-v1',
        'buildId': '${id}_r${revision.toString().padLeft(3, '0')}_$config',
        'configurationSha256': config,
        'audioSha256': hash,
        'sizeBytes': bytes.length,
        'credit': credits[pet],
        'parts': {
          for (final entry in parts.entries)
            entry.key: {
              'sizeBytes': entry.value.length,
              'sha256': sha256.convert(entry.value).toString(),
            },
        },
      },
    });
  }

  late final Story story;
  late final Uint8List bytes;
  late final Map<String, Uint8List> parts;

  static Uint8List _encode(Object value) =>
      Uint8List.fromList(utf8.encode(jsonEncode(value)));

  StoryMediaPart row(String part, {Uint8List? override}) {
    final ref = story.audioDelivery!.part(part);
    return StoryMediaPart(
      storyId: story.storyId,
      hash: ref.sha256,
      size: ref.sizeBytes,
      bytes: override ?? parts[part]!,
    );
  }

  StorySpeechTiming timing() => StorySpeechTiming.parse(
    phonemes: parts['phonemes']!,
    envelope: parts['envelope']!,
    story: story,
    audioHash: story.audioDelivery!.audioSha256,
    samples: 24576,
  );
}
