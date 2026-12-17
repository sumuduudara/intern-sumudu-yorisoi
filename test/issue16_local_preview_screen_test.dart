import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/domain/stories/story_preview.dart';
import 'package:yorisoi/domain/stories/story_preview_loader.dart';
import 'package:yorisoi/presentation/screens/story_list_screen.dart';
import 'package:yorisoi/presentation/widgets/stories/story_choice_card.dart';
import 'package:yorisoi/presentation/widgets/stories/story_emotion_message.dart';

import 'issue16_narration_test.dart' show catalog, index;

void main() {
  for (final emotion in [EmotionCategory.sad, EmotionCategory.happy]) {
    testWidgets(
      '$emotion local narration failure is retryable, never a successful empty library',
      (tester) async {
        var calls = 0;
        final gate = Completer<List<StoryPreview>>();
        await tester.pumpWidget(
          MaterialApp(
            home: StoryListScreen(
              result: EmotionAnalysisResult(main: emotion),
              previewLoader: (key) async {
                expect(key, emotion.englishKey);
                calls++;
                if (calls == 1) throw const FormatException('PRIVATE_TEST');
                return gate.future;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('お話を読み込めませんでした。もう一度お試しください。'), findsOneWidget);
        expect(find.text('いま公開されているおはなしはありません。'), findsNothing);
        expect(
          find.byKey(const Key('local-story-draft-label')),
          findsOneWidget,
        );
        expect(find.textContaining('8895'), findsOneWidget);
        await tester.tap(find.text('再試行'));
        await tester.pump();
        expect(calls, 2);
        expect(find.text('再試行'), findsNothing);
        gate.complete(
          parsePreviewStories(index, jsonEncode(catalog()), emotion.englishKey),
        );
        await tester.pumpAndSettle();
        expect(find.byType(StoryChoiceCard), findsNWidgets(3));
        expect(calls, 2);
        expect(find.textContaining('8895'), findsNothing);
        for (final card in tester.widgetList<StoryChoiceCard>(
          find.byType(StoryChoiceCard),
        )) {
          expect(
            card.story.storyId,
            startsWith(
              emotion == EmotionCategory.happy ? 'happy_dog_' : 'sad_cat_',
            ),
          );
          expect(card.story.isPublishable, isFalse);
        }
        expect(find.textContaining('PRIVATE_TEST'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'all eight local groups show three r3 cards and emotion-specific copy',
    (tester) async {
      for (final emotion in EmotionCategory.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: StoryListScreen(
              key: ValueKey(emotion),
              result: EmotionAnalysisResult(main: emotion),
              previewLoader: (key) async =>
                  parsePreviewStories(index, jsonEncode(catalog()), key),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final cards = tester
            .widgetList<StoryChoiceCard>(find.byType(StoryChoiceCard))
            .toList();
        expect(cards, hasLength(3));
        expect(
          cards.every(
            (c) =>
                c.story.revision == 3 &&
                !c.story.isPublishable &&
                c.story.emotion == emotion,
          ),
          true,
        );
        expect(
          find.text(StoryEmotionMessage.forEmotion(emotion).message),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('local-story-draft-label')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
