import 'dart:convert';

import 'package:flutter/services.dart';

import '../../development/local_story_audio_fetch_stub.dart'
    if (dart.library.js_interop) '../../development/local_story_audio_fetch_web.dart';
import 'story_preview.dart';

/// Metadata alone never substitutes for a real, hash-bound spoken manuscript.
List<StoryPreview> parsePreviewStories(
  String metadata,
  String narrations,
  String emotion,
) {
  final index = jsonDecode(metadata);
  final source = jsonDecode(narrations);
  if (index is! List ||
      source is! Map ||
      source['schemaVersion'] != 'yorisoi-local-narrations-v1' ||
      source['status'] != 'draft' ||
      source['humanApproved'] != false ||
      source['audioApproved'] != false ||
      source['stories'] is! List) {
    throw const FormatException('Invalid local narration catalog.');
  }
  final rows = (source['stories'] as List)
      .map((r) => StoryPreview.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();
  if (rows.length != 24 ||
      index.length != 24 ||
      rows.map((r) => r.storyId).toSet().length != 24 ||
      index.map((r) => (r as Map)['storyId']).toSet().length != 24) {
    throw const FormatException('Incomplete local narration catalog.');
  }
  for (final row in rows) {
    final item = index.singleWhere((r) => r['storyId'] == row.storyId);
    if (item['revision'] != row.revision ||
        item['contentSha256'] != row.contentSha256 ||
        item['emotion'] != row.emotion ||
        item['petType'] != row.petType ||
        item['title'] != row.title) {
      throw const FormatException('Stale local narration catalog.');
    }
  }
  for (final group in rows.map((r) => r.emotion).toSet()) {
    if (rows.where((r) => r.emotion == group).length != 3) {
      throw const FormatException('Expected three stories per emotion.');
    }
  }
  return List.unmodifiable(rows.where((r) => r.emotion == emotion));
}

Future<List<StoryPreview>> loadPreviewStories(String emotion) async =>
    parsePreviewStories(
      await rootBundle.loadString(
        'assets/audio/test/story_preview.json',
        cache: false,
      ),
      await fetchLocalStoryEnvelope(
        Uri.parse('http://127.0.0.1:8895/narrations.json'),
      ),
      emotion,
    );
