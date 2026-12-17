import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/domain/stories/narration_identity.dart';
import 'package:yorisoi/domain/stories/story.dart';
import 'package:yorisoi/domain/stories/story_preview_loader.dart';
import 'package:yorisoi/development/local_story_audio.dart';
import 'package:yorisoi/presentation/widgets/stories/story_emotion_message.dart';

Map<String, dynamic> catalog() {
  final archive = jsonDecode(
    File(
      'content/story_draft_candidates/yorisoi_24_story_draft_candidates_revision3_2026-12-14.json',
    ).readAsStringSync(),
  );
  return {
    'schemaVersion': 'yorisoi-local-narrations-v1',
    'status': 'draft',
    'humanApproved': false,
    'audioApproved': false,
    'stories': [
      for (final r in archive['drafts'])
        {
          'storyId': r['story_id'],
          'revision': r['revision'],
          'emotion': r['emotion']['key'],
          'petType': r['pet']['key'],
          'title': r['title'],
          'contentSha256': r['content_sha256'],
          'storyText': r['story_text'],
          'description': r['narrative']['event'] + '。',
          'status': 'draft',
          'humanApproved': false,
          'audioApproved': false,
        },
    ],
  };
}

String get index =>
    File('assets/audio/test/story_preview.json').readAsStringSync();

void main() {
  for (final prefix in ['　', '  ', '\t', '\n']) {
    test(
      'canonical manuscript survives preview and JSON round trip: ${prefix.codeUnits}',
      () {
        final source = catalog();
        final row = source['stories'].first;
        final metadata = jsonDecode(index) as List;
        final expected = '$prefix${row['storyText']}　 ';
        final hash = narrationSha256(expected);
        row['storyText'] = '${expected.replaceAll('\n', '\r\n')}\r\n';
        row['contentSha256'] = hash;
        metadata.singleWhere(
          (m) => m['storyId'] == row['storyId'],
        )['contentSha256'] = hash;
        final item = parsePreviewStories(
          jsonEncode(metadata),
          jsonEncode(source),
          row['emotion'],
        ).first;
        final card = item.toPreviewCard();
        final restored = Story.fromJson(jsonDecode(jsonEncode(card.toJson())));
        expect(item.storyText, expected);
        expect(restored.storyText, expected);
        expect(narrationSha256(restored.storyText), hash);
        expect(narrationSha256(restored.storyText.trim()), isNot(hash));
        expect(restored.isPublishable, false);
      },
    );
  }
  for (final emotion in EmotionCategory.values) {
    test(
      'r3 ${emotion.name}: three real, hash-bound, unpublished manuscripts',
      () {
        final items = parsePreviewStories(
          index,
          jsonEncode(catalog()),
          emotion.englishKey,
        );
        expect(items, hasLength(3));
        for (final item in items) {
          expect(item.revision, 3);
          expect(item.storyText, contains('あなた'));
          expect(item.contentSha256, narrationSha256(item.storyText));
          expect(item.toPreviewCard().storyText, item.storyText);
          expect(item.toPreviewCard().isPublishable, isFalse);
        }
      },
    );
  }
  test('all eight emotion messages are distinct and appropriate', () {
    final messages = EmotionCategory.values
        .map(StoryEmotionMessage.forEmotion)
        .toList();
    expect(messages.map((m) => m.message).toSet(), hasLength(8));
    expect(
      StoryEmotionMessage.forEmotion(EmotionCategory.happy).message,
      contains('喜び'),
    );
    expect(
      StoryEmotionMessage.forEmotion(EmotionCategory.angry).message,
      contains('怒った気持ち'),
    );
    expect(
      StoryEmotionMessage.forEmotion(EmotionCategory.other).heading,
      contains('名前のない'),
    );
  });
  test(
    'changed text, stale r2 index and mismatched content hash are rejected',
    () {
      for (final mutate in <void Function(Map<String, dynamic>)>[
        (c) => c['stories'][0]['storyText'] += '別の文。',
        (c) => c['stories'][0]['revision'] = 2,
        (c) => c['stories'][0]['contentSha256'] = 'a' * 64,
        (c) => c['stories'][0]['humanApproved'] = true,
        (c) => c['stories'].removeLast(),
        (c) => c['stories'][0]['petType'] = 'dog',
      ]) {
        final c = catalog();
        mutate(c);
        expect(
          () => parsePreviewStories(index, jsonEncode(c), 'sad'),
          throwsFormatException,
        );
      }
    },
  );
  test('same ID/revision with old audio hash of text is not playable', () {
    final story = parsePreviewStories(
      index,
      jsonEncode(catalog()),
      'sad',
    ).first.toPreviewCard();
    final fingerprint = 'a' * 64;
    final entry = {
      'storyId': story.storyId,
      'revision': 3,
      'title': story.title,
      'emotion': 'sad',
      'petType': 'cat',
      'contentSha256': narrationSha256(story.storyText),
      'audioSha256': 'b' * 64,
      'configurationSha256': fingerprint,
      'durationSeconds': 150,
      'credit': 'VOICEVOX:TEST_ONLY',
      'status': 'draft',
      'humanApproved': false,
      'audioApproved': false,
      'audioFile':
          '${story.storyId}/r003/$fingerprint/${story.storyId}_r003.wav',
    };
    String raw() => jsonEncode({
      'schemaVersion': 'yorisoi-local-story-audio-v1',
      'status': 'draft',
      'humanApproved': false,
      'audioApproved': false,
      'stories': [entry],
    });
    expect(
      LocalStoryAudio.fromManifest(raw(), story).contentHash,
      narrationSha256(story.storyText),
    );
    entry['contentSha256'] = 'c' * 64;
    expect(
      () => LocalStoryAudio.fromManifest(raw(), story),
      throwsFormatException,
    );
    entry['contentSha256'] = narrationSha256(story.storyText);
    entry['revision'] = 2;
    expect(
      () => LocalStoryAudio.fromManifest(raw(), story),
      throwsFormatException,
    );
  });
  test('spoken welcome and closing are included in exact UTF-8 identity', () {
    final text = catalog()['stories'][0]['storyText'] as String;
    expect(
      narrationSha256(text),
      narrationSha256('${text.replaceAll('\n', '\r\n')}\r\n'),
    );
    expect(
      narrationSha256(text),
      isNot(narrationSha256(text.replaceFirst('猫', '犬'))),
    );
    expect(narrationSha256(text), isNot(narrationSha256('$text新しい結び。')));
  });
}
