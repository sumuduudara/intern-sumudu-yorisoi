import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/development/local_mp3_preview.dart';
import 'package:yorisoi/domain/stories/story.dart';
import 'package:yorisoi/domain/stories/story_playback_request.dart';
import 'package:yorisoi/domain/stories/story_preview.dart';
import 'package:yorisoi/services/audio/story_media_loader.dart';

import 'support/registered_audio_fixture.dart';

Matcher mediaError(StoryPlaybackError error) =>
    isA<StoryPlaybackException>().having((e) => e.error, 'category', error);

void main() {
  final fixture = RegisteredAudioFixture();
  final request = StoryPlaybackRequest.fromStory(fixture.story);

  test(
    'ordered assembly uses the selected build and defers sidecar reads',
    () async {
      final calls = <String>[];
      final gates = [for (var i = 0; i < 3; i++) Completer<StoryMediaPart>()];
      final loader = PublishedStoryMediaLoader(
        findStory: (_) async => fixture.story,
        getPart: (path) async {
          calls.add(path);
          final part = path.split('/').last;
          if (part.startsWith('mp3')) {
            return gates[int.parse(part.lastCharacter)].future;
          }
          return fixture.row(part);
        },
      );
      final result = loader.load(request);
      await Future<void>.delayed(Duration.zero);
      for (final i in [2, 0, 1]) {
        gates[i].complete(fixture.row('mp3_$i'));
      }
      final payload = await result;
      expect(payload.bytes, fixture.bytes);
      expect(payload.duration.inMilliseconds, 1024);
      expect(calls, [
        for (var i = 0; i < 3; i++)
          request.audioDelivery!.documentPathFor('mp3_$i'),
      ]);
      expect((await payload.loadTiming()).phonemes.single.endSample, 24576);
      expect(calls.length, 5);
    },
  );

  test(
    'withdrawn, different revision or different build never reads media',
    () async {
      for (final story in <Story?>[
        null,
        RegisteredAudioFixture(number: 2).story,
        Story.fromJson({...fixture.story.toJson(), 'isActive': false}),
      ]) {
        final loader = PublishedStoryMediaLoader(
          findStory: (_) async => story,
          getPart: (_) async =>
              fail('Unauthorized bytes must never be requested.'),
        );
        await expectLater(
          loader.load(request),
          throwsA(mediaError(StoryPlaybackError.withdrawn)),
        );
      }
    },
  );

  for (final (name, error) in [
    ('no document', StoryPlaybackError.missing),
    ('corrupt part', StoryPlaybackError.invalid),
    ('permission-denied', StoryPlaybackError.permission),
    ('unavailable', StoryPlaybackError.network),
  ]) {
    test('fails closed for $name', () async {
      final loader = PublishedStoryMediaLoader(
        findStory: (_) async => fixture.story,
        getPart: (path) async {
          final namePart = path.split('/').last;
          switch (name) {
            case 'no document':
              return null;
            case 'corrupt part':
              return fixture.row(
                namePart,
                override: Uint8List(fixture.parts[namePart]!.length),
              );
            default:
              throw FirebaseException(plugin: 'cloud_firestore', code: name);
          }
        },
      );
      await expectLater(loader.load(request), throwsA(mediaError(error)));
    });
  }

  test(
    'the MPEG profile rejects a damaged interior frame or truncated MP3',
    () {
      final corrupt = Uint8List.fromList(fixture.bytes)..[288] = 0;
      expect(
        () => verifiedMp3Samples(corrupt),
        throwsA(mediaError(StoryPlaybackError.invalid)),
      );
      expect(
        () => verifiedMp3Samples(
          fixture.bytes.sublist(0, fixture.bytes.length - 288),
        ),
        throwsA(mediaError(StoryPlaybackError.invalid)),
      );
    },
  );

  test('fallback and phonemes reject wrong identity and duration', () {
    for (final changed in [
      {'storyId': 'happy_dog_099'},
      {'revision': 99},
      {'audioSha256': 'b' * 64},
      {'durationMs': 1040},
    ]) {
      final envelope =
          jsonDecode(utf8.decode(fixture.parts['envelope']!)) as Map;
      expect(
        () => StorySpeechTiming.parse(
          phonemes: fixture.parts['phonemes']!,
          envelope: Uint8List.fromList(
            utf8.encode(jsonEncode({...envelope, ...changed})),
          ),
          story: fixture.story,
          audioHash: request.audioDelivery!.audioSha256,
          samples: 24576,
        ),
        throwsA(mediaError(StoryPlaybackError.invalid)),
      );
    }
  });

  test(
    'all 24 local review MP3s pass the Flutter media parsers',
    () async {
      final bundle = Platform.environment['YORISOI_ISSUE45_BUNDLE']!;
      final manifest =
          jsonDecode(await File('$bundle/manifest.json').readAsString()) as Map;
      final source = Platform.environment['YORISOI_ISSUE44_BUNDLE']!;
      final narrations = jsonDecode(
        await File('$source/narrations.json').readAsString(),
      ) as Map;
      final stories = {
        for (final row in narrations['stories'] as List)
          row['storyId'] as String: StoryPreview.fromJson(
            row as Map<String, dynamic>,
          ).toPreviewCard(),
      };
      final verified = <String>{};
      for (final row in manifest['stories'] as List) {
        final story = stories[row['storyId']]!;
        expect(row['revision'], story.revision, reason: story.storyId);
        expect(verified.add(story.storyId), isTrue);
        final bytes = await File('$bundle/${row['audioFile']}').readAsBytes();
        final hash = row['audioSha256'] as String;
        expect(
          matchesMp3(bytes, hash, row['sizeBytes'] as int),
          isTrue,
          reason: story.storyId,
        );
        final samples = verifiedMp3Samples(bytes);
        expect(samples, row['decodedSamples'], reason: story.storyId);
        Future<Uint8List> timing(String name) async {
          final ref = row[name] as Map;
          final data = await File('$bundle/${ref['path']}').readAsBytes();
          expect(
            matchesMp3(data, ref['sha256'] as String, ref['sizeBytes'] as int),
            isTrue,
            reason: story.storyId,
          );
          return data;
        }

        final sync = StorySpeechTiming.parse(
          phonemes: await timing('lipSync'),
          envelope: await timing('speechEnvelope'),
          story: story,
          audioHash: hash,
          samples: samples,
        );
        expect(sync.phonemes.last.endSample, samples, reason: story.storyId);
      }
      expect(verified, hasLength(24));
    },
    skip:
        Platform.environment['YORISOI_ISSUE45_BUNDLE'] == null ||
        Platform.environment['YORISOI_ISSUE44_BUNDLE'] == null,
  );

  test(
    'review fetch is disabled outside its dedicated debug Chrome entry',
    () async {
      expect(localMp3PreviewEnabled, false);
      await expectLater(
        loadLocalMp3Stories('happy'),
        throwsA(mediaError(StoryPlaybackError.permission)),
      );
      await expectLater(
        loadLocalMp3(fixture.story),
        throwsA(mediaError(StoryPlaybackError.permission)),
      );
    },
  );
}

extension on String {
  String get lastCharacter => substring(length - 1);
}
