import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app/theme/app_theme.dart';
import 'domain/emotions/emotion_analysis_result.dart';
import 'development/local_mp3_preview.dart';
import 'presentation/screens/story_list_screen.dart';

/// Local content review only. No Firebase initialization or live AI requests.
void main() {
  if (!kDebugMode ||
      (!const bool.fromEnvironment('YORISOI_VOICE_PREVIEW') &&
          !localMp3PreviewEnabled) ||
      !['localhost', '127.0.0.1'].contains(Uri.base.host)) {
    throw StateError('Local debug voice preview only.');
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _AudioReview(),
    ),
  );
}

class _AudioReview extends StatefulWidget {
  const _AudioReview();
  @override
  State<_AudioReview> createState() => _AudioReviewState();
}

class _AudioReviewState extends State<_AudioReview> {
  EmotionCategory _emotion = EmotionCategory.sad;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        SafeArea(
          bottom: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Flexible(child: Text('DRAFT / ローカル音声・公開不可')),
              const SizedBox(width: 8),
              DropdownButton<EmotionCategory>(
                value: _emotion,
                items: [
                  for (final emotion in EmotionCategory.values)
                    DropdownMenuItem(
                      value: emotion,
                      child: Text(emotion.japanese),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _emotion = value);
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: StoryListScreen(
            key: ValueKey(_emotion),
            result: EmotionAnalysisResult(main: _emotion),
          ),
        ),
      ],
    ),
  );
}
