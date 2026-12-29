import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/domain/stories/story.dart';
import 'package:yorisoi/presentation/screens/story_list_screen.dart';
import 'package:yorisoi/presentation/screens/story_selection_handoff_screen.dart';
import 'package:yorisoi/presentation/screens/home_screen.dart';
import 'package:yorisoi/repositories/json_story_repository.dart';
import 'package:yorisoi/repositories/story_repository.dart';

import 'support/processing_notice.dart';
import 'published_pet_radio_test.dart'
    show Mp3TestPlayer, media, runtimeDuration;

import 'package:yorisoi/domain/stories/story_playback_request.dart';
import 'package:yorisoi/presentation/screens/pet_radio_preview_screen.dart';

import 'support/fake_story_repository.dart';
import 'support/fake_emotion_analyzer.dart';

const happy = EmotionAnalysisResult(
  main: EmotionCategory.happy,
  secondary: EmotionCategory.lonely,
);

Future<void> openList(
  WidgetTester tester,
  StoryRepository repo, {
  OpenStory? open,
  StoryListScreen Function()? screen,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home:
          screen?.call() ??
          StoryListScreen(result: happy, repository: repo, openStory: open),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'registered Dog media reaches Pet Radio while draft stays hidden',
    (tester) async {
      Story registered(int number, {required bool approved}) {
        final data = storyFixture(
          number: number,
          approved: approved,
          active: approved,
          audioReady: approved,
        ).toJson();
        final id = data['storyId'] as String;
        final tag = data['revision'].toString().padLeft(3, '0');
        final hash = 'a' * 64;
        return Story.fromJson({
          ...data,
          'audioPath': null,
          'contentSha256': sha256
              .convert(utf8.encode(data['storyText'] as String))
              .toString(),
          'audioDelivery': {
            'schemaVersion': 'yorisoi-firestore-media-v1',
            'buildId': '${id}_r${tag}_$hash',
            'configurationSha256': hash,
            'audioSha256': 'b' * 64,
            'sizeBytes': 3,
            'credit': 'VOICEVOX:雀松朱司',
            'parts': {
              for (final name in [
                'mp3_0',
                'mp3_1',
                'mp3_2',
                'phonemes',
                'envelope',
              ])
                name: {'sizeBytes': 1, 'sha256': 'c' * 64},
            },
          },
        });
      }

      final repository = FakeStoryRepository(
        items: [registered(1, approved: true), registered(2, approved: false)],
      );
      StoryPlaybackRequest? current;
      final player = Mp3TestPlayer()..duration = runtimeDuration;
      await openList(
        tester,
        repository,
        screen: () => StoryListScreen(
          result: happy,
          repository: repository,
          publishedPlayerFactory: () => player,
          publishedMediaLoader: (request) async {
            current = request;
            return media();
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('select-happy_dog_002')), findsNothing);
      final select = find.byKey(const ValueKey('select-happy_dog_001'));
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PetRadioPreviewScreen), findsOneWidget);
      expect(current!.storyId, 'happy_dog_001');
      expect(
        current!.audioDelivery!.documentPathFor('envelope'),
        endsWith('/parts/envelope'),
      );
      expect(player.calls, contains('verified-mp3'));
      expect(find.text('再生画面は準備中です。音声は再生していません。'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final width in [320.0, 390.0, 520.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'empty-state text remains separated and wraps at width $width / scale $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: StoryListScreen(
                  result: const EmotionAnalysisResult(
                    main: EmotionCategory.stressed,
                    secondary: EmotionCategory.anxious,
                  ),
                  repository: FakeStoryRepository(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Rect bounds(String key) => tester.getRect(find.byKey(Key(key)));
          expect(
            bounds('story-speech-bubble').bottom,
            lessThanOrEqualTo(bounds('story-pet-description').top - 11.9),
          );
          expect(
            bounds('story-state-panel').top,
            greaterThanOrEqualTo(bounds('story-pet-description').bottom + 24),
          );
          for (final key in ['story-list-empty', 'story-list-empty-detail']) {
            final finder = find.byKey(Key(key));
            expect(
              tester.renderObject<RenderParagraph>(finder).didExceedMaxLines,
              isFalse,
            );
            expect(tester.widget<Text>(finder).maxLines, isNull);
            final panel = bounds('story-state-panel');
            expect(bounds(key).left, greaterThanOrEqualTo(panel.left + 29.9));
            expect(bounds(key).right, lessThanOrEqualTo(panel.right - 29.9));
          }
          await tester.ensureVisible(find.byKey(const Key('story-list-retry')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('temporary-story-list')), findsNothing);
        },
      );
    }
  }
  testWidgets(
    'Home analysis hands the same result to repository and returns with input cleared',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = FakeStoryRepository(items: [storyFixture()]);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            emotionAnalyzer: FakeEmotionAnalyzer((_) async => happy),
            storyRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('feeling-input')),
        '今日はとても楽しいです',
      );
      await tester.tap(find.byKey(const Key('share-feeling')));
      await acceptProcessing(tester);
      await tester.pumpAndSettle();
      expect(find.byType(StoryListScreen), findsOneWidget);
      expect(repo.analyses.single, same(happy));
      final select = find.byKey(const ValueKey('select-happy_dog_001'));
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(find.byType(StorySelectionHandoffScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('feeling-input')))
            .controller!
            .text,
        isEmpty,
      );
    },
  );
  testWidgets(
    'loads repository, then cards expose real metadata and original pet asset',
    (tester) async {
      final pending = Completer<List<Story>>();
      final repo = FakeStoryRepository(read: () => pending.future);
      await openList(tester, repo);
      expect(find.byKey(const Key('story-list-loading')), findsOneWidget);
      expect(find.byKey(const Key('temporary-story-list')), findsNothing);
      expect(repo.analyses.single, same(happy));
      pending.complete([storyFixture()]);
      await tester.pumpAndSettle();
      expect(find.text('テスト用のお話001'), findsOneWidget);
      expect(find.text('約2分 · 2:30'), findsOneWidget);
      expect(find.text('Choose a story · 1'), findsOneWidget);
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .where(
              (image) =>
                  image.image ==
                  const AssetImage('assets/images/story_list/pet_dog.png'),
            ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'selection retains actual ID/revision in honest future-player handoff',
    (tester) async {
      await openList(
        tester,
        FakeStoryRepository(items: [storyFixture(number: 2)]),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('select-happy_dog_002'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final screen = tester.widget<StorySelectionHandoffScreen>(
        find.byType(StorySelectionHandoffScreen),
      );
      expect(screen.request.storyId, 'happy_dog_002');
      expect(screen.request.revision, 1);
      expect(find.textContaining('音声は再生していません'), findsOneWidget);
      await tester.tap(find.text('お話一覧に戻る'));
      await tester.pumpAndSettle();
      expect(find.byType(StoryListScreen), findsOneWidget);
    },
  );

  testWidgets('repeated selections invoke navigation only once while pending', (
    tester,
  ) async {
    final pending = Completer<void>();
    var opens = 0;
    await openList(
      tester,
      FakeStoryRepository(items: [storyFixture()]),
      open: (_, request) {
        opens++;
        expect(request.storyId, 'happy_dog_001');
        return pending.future;
      },
    );
    await tester.pumpAndSettle();
    final callback = tester
        .widget<TextButton>(find.byKey(const ValueKey('select-happy_dog_001')))
        .onPressed!;
    callback();
    callback();
    await tester.pump();
    expect(opens, 1);
    pending.completeError(StateError('private navigation detail'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private navigation'), findsNothing);
    expect(find.byKey(const Key('story-selection-error')), findsOneWidget);
  });

  testWidgets(
    'real JSON repository draft gate produces empty UI, never fake cards',
    (tester) async {
      final fixture = jsonDecode(
        File('test/fixtures/story_library_demo.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      fixture['publicationStatus'] = 'draft';
      var audioChecks = 0;
      final repo = JsonStoryRepository(
        readCatalog: () async => jsonEncode(fixture),
        audioAvailable: (_) async {
          audioChecks++;
          return true;
        },
      );
      await openList(tester, repo);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('story-list-empty')), findsOneWidget);
      expect(find.text('このお話を選ぶ'), findsNothing);
      expect(audioChecks, 0);
    },
  );

  for (final code in StoryDataError.values) {
    testWidgets(
      '$code is safe, distinguishable from empty and manually retryable',
      (tester) async {
        var fail = true;
        final repo = FakeStoryRepository(
          read: () async {
            if (fail) throw StoryDataException(code);
            return [];
          },
        );
        await openList(tester, repo);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('story-list-error')), findsOneWidget);
        expect(find.byKey(const Key('story-list-empty')), findsNothing);
        fail = false;
        await tester.tap(find.text('再試行'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('story-list-empty')), findsOneWidget);
        expect(repo.analyses, hasLength(2));
      },
    );
  }

  testWidgets('slow read times out; disposal ignores late result', (
    tester,
  ) async {
    final pending = Completer<List<Story>>();
    await openList(tester, FakeStoryRepository(read: () => pending.future));
    await tester.pump(const Duration(seconds: 21));
    expect(find.byKey(const Key('story-list-error')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    pending.complete([storyFixture()]);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'list fits narrow viewport with doubled text and long descriptions',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: StoryListScreen(
              result: happy,
              repository: FakeStoryRepository(items: [storyFixture()]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('select-happy_dog_001')),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
