import 'dart:convert';
import 'package:flutter/services.dart';
import 'story_preview.dart';

Future<List<StoryPreview>> loadPreviewStories(
  String emotion,
) async {
  final raw = await rootBundle.loadString(
    'assets/audio/test/story_preview.json',
  );

  final data = jsonDecode(raw) as List<dynamic>;

  return [
    for (final item in data)
      if (item['emotion'] == emotion)
        StoryPreview.fromJson(
          Map<String, dynamic>.from(item as Map),
        ),
  ];
}
