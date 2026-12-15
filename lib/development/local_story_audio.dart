import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/stories/story.dart';
import '../domain/stories/narration_identity.dart';
import 'local_story_audio_fetch_stub.dart'
    if (dart.library.js_interop) 'local_story_audio_fetch_web.dart';

/// Never a production repository. Local files are not bundled as app assets.
class LocalStoryAudio {
  const LocalStoryAudio({
    required this.uri,
    required this.duration,
    required this.credit,
    required this.contentHash,
    required this.audioHash,
  });
  final Uri uri;
  final Duration duration;
  final String credit;
  final String contentHash;
  final String audioHash;

  static Future<LocalStoryAudio> load(Story story) async {
    if (!kDebugMode ||
        !kIsWeb ||
        !const bool.fromEnvironment('YORISOI_VOICE_PREVIEW') ||
        !['localhost', '127.0.0.1'].contains(Uri.base.host)) {
      throw const FormatException('Local debug preview only.');
    }
    return fromManifest(await fetchLocalStoryAudioManifest(), story);
  }

  static LocalStoryAudio fromManifest(String raw, Story story) {
    Never invalid() =>
        throw const FormatException('Invalid local audio manifest.');
    final root = jsonDecode(raw);
    if (root is! Map ||
        root['schemaVersion'] != 'yorisoi-local-story-audio-v1' ||
        root['status'] != 'draft' ||
        root['humanApproved'] != false ||
        root['audioApproved'] != false ||
        root['stories'] is! List) {
      invalid();
    }
    final entries = (root['stories'] as List)
        .whereType<Map>()
        .where((r) => r['storyId'] == story.storyId)
        .toList();
    if (entries.length != 1) invalid();
    final entry = entries.single;
    final revision = story.revision.toString().padLeft(3, '0');
    final fingerprint = entry['configurationSha256'];
    final duration = entry['durationSeconds'];
    final credit = entry['credit'];
    bool hash(Object? value) =>
        value is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
    if (entry['revision'] != story.revision ||
        entry['contentSha256'] != narrationSha256(story.storyText) ||
        story.isActive || story.humanApproved || story.approvalStatus != 'draft' ||
        entry['emotion'] != story.emotion.englishKey ||
        entry['petType'] != story.petType.name ||
        entry['title'] != story.title ||
        entry['status'] != 'draft' ||
        entry['humanApproved'] != false ||
        entry['audioApproved'] != false ||
        !hash(entry['contentSha256']) ||
        !hash(entry['audioSha256']) ||
        !hash(fingerprint) ||
        duration is! num ||
        !duration.isFinite ||
        duration <= 0 ||
        duration >= 600 ||
        credit is! String ||
        !credit.startsWith('VOICEVOX:')) {
      invalid();
    }
    final expected =
        '${story.storyId}/r$revision/$fingerprint/${story.storyId}_r$revision.wav';
    if (entry['audioFile'] != expected) invalid();
    return LocalStoryAudio(
      uri: Uri.parse('http://127.0.0.1:8895/').resolve(expected),
      duration: Duration(milliseconds: (duration * 1000).round()),
      credit: credit,
      contentHash: entry['contentSha256'] as String,
      audioHash: entry['audioSha256'] as String,
    );
  }
}
