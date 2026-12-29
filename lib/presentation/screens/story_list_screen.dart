import 'dart:async';

import '../../services/settings/audio_preferences.dart';
import '../../services/audio/story_media_loader.dart';
import '../../services/audio/preview_audio_backend.dart';
import '../../development/local_mp3_preview.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../../domain/stories/story_draft.dart';
import '../../domain/stories/story_preview.dart';
import '../../domain/stories/story_preview_loader.dart';

import '../../domain/emotions/emotion_analysis_result.dart';
import '../../domain/stories/story.dart';
import '../../domain/stories/story_playback_request.dart';
import '../../repositories/firestore_story_repository.dart';
import '../../repositories/story_repository.dart';
import '../controllers/story_list_controller.dart';
import '../widgets/stories/story_list_view.dart';
import 'story_selection_handoff_screen.dart';
import 'pet_radio_preview_screen.dart';

typedef OpenStory = Future<void> Function(
  BuildContext context,
  StoryPlaybackRequest request,
);

class StoryListScreen extends StatefulWidget {
  const StoryListScreen({
    super.key,
    required this.result,
    this.repository,
    this.openStory,
    this.previewLoader,
    this.publishedMediaLoader,
    this.publishedPlayerFactory,
  });
  final EmotionAnalysisResult result;
  final StoryRepository? repository;
  final OpenStory? openStory;
  final PreviewAudioBackend Function()? publishedPlayerFactory;
  final Future<List<StoryPreview>> Function(String emotion)? previewLoader;
  final Future<StoryMediaPayload> Function(StoryPlaybackRequest)?
  publishedMediaLoader;

  @override
  State<StoryListScreen> createState() => _StoryListScreenState();
}

class _StoryListScreenState extends State<StoryListScreen> {
  late final StoryListController _controller;
  bool get _voicePreview =>
      kDebugMode &&
      (localMp3PreviewEnabled ||
          const bool.fromEnvironment('YORISOI_VOICE_PREVIEW') ||
          widget.previewLoader != null);

  AudioPlayer? _previewPlayer;
  bool _previewBusy = false;

  Future<void> _playPreview() async {
    if (_previewBusy) return;
    setState(() => _previewBusy = true);
    try {
      final pet = StorySelection.approvedPets[widget.result.main]!;
      final player = _previewPlayer ??= AudioPlayer();
      _sampleSettings ??= AudioPreferenceBinding(
        AudioPreferences.instance,
        player.setVolume,
        onFailure: player.pause,
      );
      await _sampleSettings!.synchronize();
      await player.setAsset('assets/audio/test/${pet.name}_test.wav');
      await player.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('音声を再生できませんでした。')));
      }
    } finally {
      if (mounted) setState(() => _previewBusy = false);
    }
  }

  AudioPreferenceBinding? _sampleSettings;
  List<StoryPreview> _previews = [];
  bool _previewLoading = true;
  String? _previewError;

  bool _previewRequestActive = false;
  Future<void> _loadPreviews() async {
    if (_previewRequestActive) return;
    _previewRequestActive = true;
    setState(() {
      _previewLoading = true;
      _previewError = null;
      _previews = [];
    });
    try {
      final items =
          await (widget.previewLoader ??
                  (localMp3PreviewEnabled
                      ? loadLocalMp3Stories
                      : loadPreviewStories))(widget.result.main.englishKey)
              .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        _previews = items;
        _previewLoading = false;
        _previewError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _previewLoading = false;
        _previewError =
            'ローカル音声サーバー（${localMp3PreviewEnabled ? 8897 : 8895}）と原稿の版を確認し、再試行してください。';
      });
    } finally {
      _previewRequestActive = false;
    }
  }

  bool _opening = false;
  String? _selectionError;

  @override
  void initState() {
    super.initState();
    // Resolve Firebase lazily inside load's try/catch; tests inject repository.
    _controller = StoryListController(
      result: widget.result,
      findForAnalysis: (result) =>
          (widget.repository ??
                  FirestoreStoryRepository.firebase(
                    firestore: FirebaseFirestore.instance,
                  ))
              .findForAnalysis(result),
    );
    if (_voicePreview) {
      _loadPreviews();
    } else {
      _controller.load();
    }
  }

  Future<void> _select(Story story) async {
    if (_voicePreview) {
      if (_previewLoading || _opening) return;
      if (!_previews.any(
        (item) =>
            item.storyId == story.storyId && item.revision == story.revision,
      )) {
        return;
      }

      setState(() => _opening = true);
      try {
        await _previewPlayer?.stop();
        if (!mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            settings: RouteSettings(
              name: '/local-draft-radio',
              arguments: {'storyId': story.storyId, 'revision': story.revision},
            ),
            builder: (_) => localMp3PreviewEnabled
                ? PetRadioPreviewScreen.localMp3(
                    story: story,
                    playerFactory: widget.publishedPlayerFactory,
                    mp3Loader: () => loadLocalMp3(story),
                  )
                : PetRadioPreviewScreen(story: story),
          ),
        );
      } catch (_) {
        if (mounted) {
          setState(() => _previewError = 'ローカル音声画面を開けませんでした。');
        }
      } finally {
        if (mounted) setState(() => _opening = false);
      }
      return;
    }

    if (_opening ||
        _controller.loading ||
        !_controller.stories.contains(story)) {
      return;
    }
    setState(() {
      _opening = true;
      _selectionError = null;
    });
    try {
      final request = StoryPlaybackRequest.fromStory(story);
      final open = widget.openStory;
      if (open != null) {
        await open(context, request);
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            settings: RouteSettings(
              name: request.audioDelivery == null
                  ? '/story-selection'
                  : '/pet-radio',
              arguments: request,
            ),
            builder: (_) => request.audioDelivery == null
                ? StorySelectionHandoffScreen(request: request)
                : PetRadioPreviewScreen.published(
                    story: story,
                    playerFactory: widget.publishedPlayerFactory,
                    mp3Loader: () =>
                        (widget.publishedMediaLoader ??
                        PublishedStoryMediaLoader.firebase(
                          FirebaseFirestore.instance,
                        ).load)(request),
                  ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _selectionError = 'お話を開けませんでした。もう一度お試しください。';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _opening = false;
        });
      }
    }
  }

  Future<void> _disposeSample() async {
    await _sampleSettings?.dispose();
    await _previewPlayer?.dispose();
  }

  @override
  void dispose() {
    unawaited(_disposeSample());
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: _voicePreview
        ? SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'DRAFT・未承認のローカル原稿／音声',
                    key: Key('local-story-draft-label'),
                  ),
                  ElevatedButton.icon(
                    onPressed: _previewBusy ? null : _playPreview,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(_previewBusy ? '再生中...' : '短い声サンプル（物語ではありません）'),
                  ),
                ],
              ),
            ),
          )
        : null,
    body: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => StoryListView(
        result: widget.result,
        stories: _voicePreview
            ? [for (final item in _previews) item.toPreviewCard()]
            : _controller.stories,
        loading: _voicePreview ? _previewLoading : _controller.loading,
        error: _voicePreview
            ? (_previewError != null && _previews.isEmpty
                  ? StoryDataError.readFailed
                  : null)
            : _controller.error,
        opening: _opening,
        selectionError: _voicePreview ? _previewError : _selectionError,
        onRetry: _voicePreview ? _loadPreviews : _controller.load,
        onSelect: _select,
        onBack: () => Navigator.of(context).pop(),
      ),
    ),
  );
}
