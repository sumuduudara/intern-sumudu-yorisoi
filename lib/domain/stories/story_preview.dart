import 'story.dart';
import 'narration_identity.dart';

/// Local unapproved narration, never an eligible production Story.
class StoryPreview {
  const StoryPreview({
    required this.storyId,
    required this.emotion,
    required this.petType,
    required this.title,
    required this.revision,
    required this.storyText,
    required this.contentSha256,
    required this.description,
  });
  final String storyId,
      emotion,
      petType,
      title,
      storyText,
      contentSha256,
      description;
  final int revision;

  factory StoryPreview.fromJson(Map<String, dynamic> json) {
    if (json['status'] != 'draft' ||
        json['humanApproved'] != false ||
        json['audioApproved'] != false ||
        json['storyText'] is! String ||
        json['contentSha256'] != narrationSha256(json['storyText'] as String)) {
      throw const FormatException('Invalid local narration identity.');
    }
    final item = StoryPreview(
      storyId: json['storyId'] as String,
      emotion: json['emotion'] as String,
      petType: json['petType'] as String,
      title: json['title'] as String,
      revision: json['revision'] as int,
      storyText: canonicalNarration(json['storyText'] as String),
      contentSha256: json['contentSha256'] as String,
      description: json['description'] as String,
    );
    final count = item.storyText
        .replaceAll(RegExp(r'\s', unicode: true), '')
        .runes
        .length;
    if (count < 600 || count > 900 || !item.storyText.contains('あなた')) {
      throw const FormatException('Invalid local narration.');
    }
    item.toPreviewCard(); // Reuse ID, mapping, revision, Japanese validation.
    return item;
  }

  Story toPreviewCard() => Story.fromJson({
    'storyId': storyId,
    'revision': revision,
    'emotion': emotion,
    'petType': petType,
    'title': title,
    'description': description,
    'storyText': storyText,
    'language': 'ja-JP',
    'isActive': false,
    'humanApproved': false,
    'approvalStatus': 'draft',
    'audioStatus': 'not_generated',
    'displayOrder': 1,
    'createdAt': '2026-12-14T00:00:00Z',
  });
}
