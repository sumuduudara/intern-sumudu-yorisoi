import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/stories/narration_identity.dart';
import '../domain/stories/story.dart';
import '../domain/stories/story_preview.dart';
import '../domain/stories/story_preview_loader.dart';
import '../services/audio/story_media_loader.dart';
import 'local_mp3_fetch_stub.dart'
    if (dart.library.js_interop) 'local_mp3_fetch_web.dart';

bool get localMp3PreviewEnabled =>
    kDebugMode &&
    kIsWeb &&
    const bool.fromEnvironment('YORISOI_MP3_REVIEW') &&
    ['localhost', '127.0.0.1'].contains(Uri.base.host);

void _requireDebug() {
  if (!localMp3PreviewEnabled) {
    throw const StoryPlaybackException(StoryPlaybackError.permission);
  }
}

Future<List> _manifest() async {
  final data = jsonDecode(
    utf8.decode(await fetchReviewFile('manifest.json', 160000)),
  );
  if (data is! Map ||
      data['schemaVersion'] != 'yorisoi-production-audio-review-v1' ||
      data['status'] != 'draft' ||
      data['isActive'] != false ||
      data['humanApproved'] != false ||
      data['audioApproved'] != false ||
      data['stories'] is! List ||
      (data['stories'] as List).length != 24) {
    throw const FormatException('Invalid local review manifest.');
  }
  return data['stories'] as List;
}

Future<List<StoryPreview>> loadLocalMp3Stories(String emotion) async {
  _requireDebug();
  final rows = await _manifest();
  final meta = jsonEncode([
    for (final r in rows)
      {
        'storyId': r['storyId'],
        'revision': r['revision'],
        'contentSha256': r['sourceContentSha256'],
        'emotion': r['emotion'],
        'petType': r['petType'],
        'title': r['title'],
      },
  ]);
  return parsePreviewStories(
    meta,
    utf8.decode(await fetchReviewFile('narrations.json', 200000)),
    emotion,
  );
}

Future<StoryMediaPayload> loadLocalMp3(Story story) async {
  _requireDebug();
  if (story.isPublishable) {
    throw const StoryPlaybackException(StoryPlaybackError.permission);
  }
  try {
    final rows = (await _manifest()).where(
      (row) => row['storyId'] == story.storyId,
    );
    if (rows.length != 1) {
      throw const StoryPlaybackException(StoryPlaybackError.missing);
    }
    final row = rows.single as Map;
    if (row['revision'] != story.revision ||
        row['sourceContentSha256'] != narrationSha256(story.storyText) ||
        row['petType'] != story.petType.name ||
        row['humanApproved'] != false ||
        row['audioApproved'] != false ||
        row['isActive'] != false ||
        row['status'] != 'draft') {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    final tag = 'r${story.revision.toString().padLeft(3, '0')}';
    final build = row['configurationSha256'];
    if (build is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(build)) {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    final base =
        'audio/ja-JP/${row['emotion']}/${story.petType.name}/'
        '${story.storyId}/$tag/$build/${story.storyId}_$tag';
    if (row['audioFile'] != '$base.mp3') {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    final bytes = await fetchReviewFile('$base.mp3', 3 * 768 * 1024);
    final hash = row['audioSha256'] as String;
    if (!matchesMp3(bytes, hash, row['sizeBytes'] as int)) {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    final samples = verifiedMp3Samples(bytes);
    if (samples != row['decodedSamples']) {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    return StoryMediaPayload(
      bytes: bytes,
      duration: Duration(
        microseconds: (samples * 1000000 / StorySpeechTiming.sampleRate)
            .round(),
      ),
      credit: row['credit'] as String,
      loadTiming: () async {
        final files = await Future.wait([
          for (final (key, suffix) in [
            ('lipSync', 'lipsync'),
            ('speechEnvelope', 'envelope'),
          ])
            () async {
              final ref = row[key] as Map;
              if (ref['path'] != '$base.$suffix.json') {
                throw const StoryPlaybackException(StoryPlaybackError.invalid);
              }
              final data = await fetchReviewFile(
                ref['path'] as String,
                768 * 1024,
              );
              if (!matchesMp3(
                data,
                ref['sha256'] as String,
                ref['sizeBytes'] as int,
              )) {
                throw const StoryPlaybackException(StoryPlaybackError.invalid);
              }
              return data;
            }(),
        ]);
        return StorySpeechTiming.parse(
          phonemes: files[0],
          envelope: files[1],
          story: story,
          audioHash: hash,
          samples: samples,
        );
      },
    );
  } on FormatException {
    throw const StoryPlaybackException(StoryPlaybackError.missing);
  }
}
