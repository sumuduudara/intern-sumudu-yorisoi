import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/app/account_boundary.dart';
import 'package:yorisoi/app/yorisoi_app.dart';
import 'package:yorisoi/presentation/screens/login_screen.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/home_screen.dart';
import 'package:yorisoi/presentation/screens/registration_screen.dart';
import 'package:yorisoi/presentation/screens/privacy_documents.dart';
import 'package:yorisoi/presentation/screens/settings_screen.dart';
import 'package:yorisoi/presentation/screens/story_list_screen.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;
import 'support/fake_emotion_analyzer.dart';
import 'support/fake_story_repository.dart';
import 'support/fake_voice_recognition.dart';
import 'support/processing_notice.dart';

void main() {
  final input = find.byKey(const Key('feeling-input'));
  final mic = find.byKey(const Key('home-microphone'));
  final share = find.byKey(const Key('share-feeling'));
  const result = EmotionAnalysisResult(main: EmotionCategory.calm);
  late StreamController<String?> changes;
  late FakeVoiceRecognition speech;
  late FakeEmotionAnalyzer ai;
  late Completer<EmotionAnalysisResult> pending;

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    changes = StreamController<String?>(sync: true);
    addTearDown(changes.close);
    speech = FakeVoiceRecognition();
    pending = Completer<EmotionAnalysisResult>();
    ai = FakeEmotionAnalyzer((_) => pending.future);
    await t.pumpWidget(
      AccountBoundary(
        initialUid: 'A',
        changes: changes.stream,
        child: MaterialApp(
          home: HomeScreen(
            voiceRecognition: speech,
            emotionAnalyzer: ai,
            storyRepository: FakeStoryRepository(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('cancel both notices before provider calls', (t) async {
    await open(t);
    await t.enterText(input, '架空の例文');
    for (final target in [mic, share]) {
      await t.tap(target);
      await t.pumpAndSettle();
      expect(find.textContaining('架空の例文のみ'), findsOneWidget);
      await t.tap(find.text('キャンセル'));
      await t.pumpAndSettle();
    }
    expect(speech.status, isNull);
    expect(ai.inputs, isEmpty);
    expect(find.text('架空の例文'), findsOneWidget);
  });

  for (final next in [null, 'B']) {
    testWidgets(
      'account change to $next invalidates AI before the next frame',
      (t) async {
        await open(t);
        await t.enterText(input, 'テスト入力');
        await t.tap(share);
        await acceptProcessing(t);
        final previous = t.state(find.byType(HomeScreen));
        changes.add('A');
        await t.pump();
        expect(t.state(find.byType(HomeScreen)), same(previous));
        changes.add(next);
        pending.complete(result);
        await t.pumpAndSettle();
        expect(ai.inputs, ['テスト入力']);
        expect(find.byType(StoryListScreen), findsNothing);
        expect(t.state(find.byType(HomeScreen)), isNot(same(previous)));
        expect(t.widget<TextField>(input).controller!.text, isEmpty);
        expect(Navigator.of(t.element(input)).canPop(), isFalse);
      },
    );
  }

  testWidgets('logout cancels active speech and drops late transcripts', (
    t,
  ) async {
    await open(t);
    await t.enterText(input, 'テスト入力');
    await t.tap(mic);
    await acceptProcessing(t);
    final callback = speech.result!;
    callback('仮の文字起こし', false);
    changes.add(null);
    callback('遅れた結果', true);
    await t.pumpAndSettle();
    expect(speech.cancels, 1);
    expect(t.widget<TextField>(input).controller!.text, isEmpty);
    expect(ai.inputs, isEmpty);
  });

  testWidgets(
    'successful speech submission clears field and writes no preferences',
    (t) async {
      await open(t);
      await t.tap(mic);
      await acceptProcessing(t);
      speech.result!('テスト音声', true);
      await t.pumpAndSettle();
      expect(ai.inputs, isEmpty);
      await t.tap(share);
      await acceptProcessing(t);
      pending.complete(result);
      await t.pumpAndSettle();
      expect(find.byType(StoryListScreen), findsOneWidget);
      expect(ai.inputs, ['テスト音声']);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.textContaining('音声を入力しました'), findsNothing);
    },
  );

  testWidgets(
    'auth observer failure closes all routes without exposing details',
    (t) async {
      await open(t);
      await t.tap(mic);
      await t.pumpAndSettle();
      changes.addError(StateError('SYNTHETIC_PRIVATE'));
      await t.pumpAndSettle();
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(find.textContaining('ログイン状態を確認できません'), findsOneWidget);
      expect(find.textContaining('SYNTHETIC_PRIVATE'), findsNothing);
    },
  );

  testWidgets(
    'logout removes protected Home and rechecks the restored session',
    (t) async {
      final users = StreamController<String?>(sync: true);
      addTearDown(users.close);
      var loggedIn = true;
      await t.pumpWidget(
        AccountBoundary(
          initialUid: 'A',
          changes: users.stream,
          child: YorisoiApp(restoreSession: () async => loggedIn),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(input, '架空の例文');
      loggedIn = false;
      users.add(null);
      await t.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(
        Navigator.of(t.element(find.byType(LoginScreen))).canPop(),
        isFalse,
      );
    },
  );

  const viewports = [Size(1440, 900), Size(320, 640), Size(390, 844)];
  void checkDialog(WidgetTester t, Size size) {
    final surface = find
        .descendant(
          of: find.byType(Dialog).last,
          matching: find.byType(Material),
        )
        .first;
    final bounds = t.getRect(surface);
    expect(bounds.width, lessThanOrEqualTo(350));
    expect(bounds.center.dx, closeTo(size.width / 2, 1));
    expect(bounds.center.dy, closeTo(size.height / 2, 1));
    expect(bounds.left, greaterThanOrEqualTo(20));
    expect(bounds.top, greaterThanOrEqualTo(24));
  }

  for (final size in [...viewports, const Size(320, 568)]) {
    testWidgets('processing dialogs stay mobile sized and scroll at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final voice in [false, true]) {
        final result = confirmProcessing(
          t.element(find.byType(Scaffold)),
          voice: voice,
        );
        await t.pumpAndSettle();
        checkDialog(t, size);
        expect(
          find.textContaining(voice ? '音声認識サービス' : 'Gemini'),
          findsOneWidget,
        );
        expect(find.textContaining('架空の例文のみ'), findsOneWidget);
        final button = find.byKey(const Key('confirm-processing'));
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
        expect(await result, isTrue);
        expect(t.takeException(), isNull);
      }
    });
  }

  for (final size in viewports) {
    for (final signup in [true, false]) {
      testWidgets(
        'read both bundled legal drafts from signup=$signup at $size',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          await t.pumpWidget(
            MaterialApp(
              home: signup
                  ? const RegistrationScreen()
                  : SettingsScreen(
                      preferences: AudioPreferences(store: MemoryAudioStore()),
                    ),
            ),
          );
          await t.pumpAndSettle();
          final entry = signup
              ? find.byKey(const Key('registration-privacy'))
              : find.text('プライバシー情報');
          await t.ensureVisible(entry);
          await t.pumpAndSettle();
          await t.tap(entry);
          await t.pumpAndSettle();
          checkDialog(t, size);
          for (final title in ['プライバシーポリシー', '利用規約']) {
            await t.tap(find.text('$title（草案）'));
            await t.pumpAndSettle();
            expect(find.textContaining('正式な公開文書ではありません'), findsOneWidget);
            checkDialog(t, size);
            final header = find.byKey(const Key('legal-document-title'));
            expect(
              find.descendant(of: header, matching: find.text(title)),
              findsOneWidget,
            );
            final close = find.text('文書を閉じる');
            final titleRect = t.getRect(header);
            final closeRect = t.getRect(close);
            final body = find.byKey(const Key('legal-document-body'));
            final scroll = t.state<ScrollableState>(
              find.descendant(of: body, matching: find.byType(Scrollable)),
            );
            expect(scroll.position.maxScrollExtent, greaterThan(0));
            await t.drag(body, const Offset(0, -220));
            await t.pumpAndSettle();
            expect(scroll.position.pixels, greaterThan(0));
            expect(t.getRect(header), titleRect);
            expect(t.getRect(close), closeRect);
            expect(close.hitTestable(), findsOneWidget);
            await t.tap(find.text('文書を閉じる'));
            await t.pumpAndSettle();
          }
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
