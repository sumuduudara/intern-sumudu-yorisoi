import 'story.dart';

class StoryPreview {
  const StoryPreview({
    required this.storyId,
    required this.emotion,
    required this.petType,
    required this.title,
    required this.revision,
  });

  final String storyId;
  final String emotion;
  final String petType;
  final String title;
  final int revision;

  factory StoryPreview.fromJson(Map<String, dynamic> json) {
    return StoryPreview(
      storyId: json['storyId'] as String,
      emotion: json['emotion'] as String,
      petType: json['petType'] as String,
      title: json['title'] as String,
      revision: json['revision'] as int,
    );
  }

  Story toPreviewCard() => Story.fromJson({
    'storyId': storyId,
    'revision': revision,
    'emotion': emotion,
    'petType': petType,
    'title': title,
    'description': 'ローカル音声テスト用（原稿・音声とも未承認）',
    'storyText': 'テスト用のお話です。',
    'language': 'ja-JP',
    'isActive': false,
    'humanApproved': false,
    'approvalStatus': 'draft',
    'audioStatus': 'not_generated',
    'displayOrder': 1,
    'createdAt': '2026-11-26T00:00:00Z',
  });

}
