import 'story.dart';
import 'story_audio_delivery.dart';

/// Navigation contract only. This does not start audio or generate content.
class StoryPlaybackRequest {
  const StoryPlaybackRequest({
    required this.storyId,
    required this.revision,
    this.audioDelivery,
  });
  factory StoryPlaybackRequest.fromStory(Story story) => StoryPlaybackRequest(
    storyId: story.storyId,
    revision: story.revision,
    audioDelivery: story.audioDelivery,
  );
  final String storyId;
  final int revision;
  final StoryAudioDelivery? audioDelivery;
}
