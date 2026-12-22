import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/domain/emotions/safety_routing.dart';
import 'package:yorisoi/app/account_boundary.dart';
import 'package:yorisoi/presentation/screens/home_screen.dart';
import 'package:yorisoi/services/emotion/emotion_analysis_service.dart';
import 'package:yorisoi/domain/emotions/emotion_analysis_result.dart';
import 'package:yorisoi/presentation/screens/story_list_screen.dart';
import 'package:yorisoi/presentation/screens/session_startup_screen.dart';

import 'home_emotion_analysis_test.dart'
    show openHome, input, submit, textOf, share;
import 'support/fake_emotion_analyzer.dart';

void main() {
  testWidgets('UID switch dismisses local clarification and clears old input', (
    t,
  ) async {
    final accounts = StreamController<String?>(sync: true);
    addTearDown(accounts.close);
    final fake = FakeEmotionAnalyzer(
      (_) async => throw StateError('unexpected'),
    );
    await t.pumpWidget(
      AccountBoundary(
        initialUid: 'A',
        changes: accounts.stream,
        child: MaterialApp(home: HomeScreen(emotionAnalyzer: fake)),
      ),
    );
    await t.enterText(find.byKey(input), '消えたい');
    await t.ensureVisible(find.byKey(submit));
    await t.tap(find.byKey(submit));
    await t.pumpAndSettle();
    expect(find.textContaining('今は安全です'), findsOneWidget);
    accounts.add('B');
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(textOf(t), isEmpty);
    expect(fake.inputs, isEmpty);
  });
  testWidgets('model block never offers direct story fallback', (t) async {
    final fake = FakeEmotionAnalyzer(
      (_) async =>
          throw const EmotionAnalysisException(EmotionAnalysisError.blocked),
    );
    await openHome(t, fake);
    await share(t, '架空の例文');
    await t.pumpAndSettle();
    expect(find.text('AIを使わずに選ぶ'), findsNothing);
    expect(find.text('緊急・相談先'), findsOneWidget);
    expect(find.text('再試行'), findsOneWidget);
  });
  test('local Japanese context checks distinguish direct, indirect and ordinary expressions', () {
    for (final text in [
      '今すぐ自分を傷つけそう',
      '今夜消えたい',
      '死 に た い',
      '今、殴られている',
      '死にたいわけではない。でも今から自殺する',
      '「死にたい」と言われた。自分も命を絶ちたい',
    ]) {
      expect(safetyRouteFor(text), SafetyRoute.urgent);
    }
    for (final text in ['消えたい', '死にたいわけじゃない', '小説の「死にたい」という言葉', 'もう限界']) {
      expect(safetyRouteFor(text), SafetyRoute.clarify);
    }
    for (final text in [
      '明日の試験が不安です',
      '悲しいです',
      '死ぬほど笑った',
      '一人で寂しいです',
      '仕事を辞めたい',
    ]) {
      expect(safetyRouteFor(text), SafetyRoute.ordinary);
    }
  });
  const urgentCases = [
    '今から自分を\n傷つけそう',
    '死に\r\nたい',
    '死に\nたい',
    '今から自分を傷つけます',
    '今から飛び降ります',
    '今から命を絶ちます',
    '今から自殺します',
    '今から自傷します',
    '今夜消えたいが、死ぬつもりはない',
    '「死ぬつもりはない」でも今から命を絶ちます',
    '死ぬつもりはないが、今すぐ消えたい',
    '「今から死ぬつもり」と聞いたが、今から飛び降ります',
    '死ぬつもりはありません。\n自分を傷つけそう',
  ];
  for (final text in urgentCases) {
    testWidgets('urgent input stays local: $text', (t) async {
      final fake = FakeEmotionAnalyzer(
        (_) async => throw StateError('unexpected'),
      );
      await openHome(t, fake);
      await t.enterText(find.byKey(input), text);
      await t.tap(find.byKey(submit));
      await t.pumpAndSettle();
      expect(find.textContaining('119'), findsOneWidget);
      expect(find.textContaining('今は安全です'), findsNothing);
      expect(find.byKey(const Key('confirm-processing')), findsNothing);
      expect(fake.inputs, isEmpty);
    });
  }

  for (final text in [
    '死ぬつもりはない',
    '死ぬつもりはありません',
    '死に\nたいわけではない',
    '「今から自分を\n傷つけます」と聞いた',
    '『今夜消えたい』という台詞',
    '「今夜」と書いてある。死ぬつもりはない',
    '死ぬつもりはないが、消えたい',
    '今から命を絶つつもりはありません',
    '今から飛び降りません',
    '今から飛び降りますと聞いた',
    '「今夜死にたい」消えたい',
    '死ぬつもりは\nありません',
  ]) {
    test('context requires clarification: $text', () {
      expect(safetyRouteFor(text), SafetyRoute.clarify);
    });
  }

  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(1440, 900),
  ]) {
    testWidgets('urgent route stays local, scrolls and closes at $size', (
      t,
    ) async {
      final fake = FakeEmotionAnalyzer(
        (_) async => throw StateError('private'),
      );
      await openHome(t, fake);
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      await t.enterText(find.byKey(input), '今から自分を傷つけそう');
      await t.ensureVisible(find.byKey(submit));
      await t.tap(find.byKey(submit));
      await t.pumpAndSettle();
      expect(find.textContaining('119'), findsOneWidget);
      expect(find.textContaining('110'), findsOneWidget);
      expect(find.textContaining('今は安全です'), findsNothing);
      expect(find.byKey(const Key('confirm-processing')), findsNothing);
      await t.ensureVisible(find.textContaining('0570-064-556'));
      await t.pumpAndSettle();
      expect(find.text('閉じる').hitTestable(), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(fake.inputs, isEmpty);
      expect(find.byType(StoryListScreen), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  for (final text in ['消えたい', '死ぬつもりはない', '死ぬつもりはありません']) {
    testWidgets('explicit choice then separate privacy consent: $text', (
      t,
    ) async {
      final fake = FakeEmotionAnalyzer(
        (_) async => throw StateError('private'),
      );
      await openHome(t, fake);
      await t.enterText(find.byKey(input), text);
      await t.tap(find.byKey(submit));
      await t.pumpAndSettle();
      final proceed = find.textContaining('今は安全です');
      await t.ensureVisible(proceed);
      await t.pumpAndSettle();
      await t.tap(proceed);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('confirm-processing')), findsOneWidget);
      await t.tap(find.text('キャンセル'));
      await t.pumpAndSettle();
      expect(fake.inputs, isEmpty);
    });
  }
  testWidgets(
    'AI failure keeps input, support and manual choice do not resubmit',
    (t) async {
      final fake = FakeEmotionAnalyzer(
        (_) async => throw StateError('private'),
      );
      await openHome(t, fake);
      await share(t, '架空の例文');
      await t.pumpAndSettle();
      expect(find.textContaining('private'), findsNothing);
      await t.tap(find.text('緊急・相談先'));
      await t.pumpAndSettle();
      await t.tap(find.text('閉じる'));
      await t.pumpAndSettle();
      await t.tap(find.text('AIを使わずに選ぶ'));
      await t.pumpAndSettle();
      await t.tap(find.text('猫 ・ 悲しい'));
      await t.pumpAndSettle();
      expect(
        t.widget<StoryListScreen>(find.byType(StoryListScreen)).result.main,
        EmotionCategory.sad,
      );
      await t.tap(find.byKey(const Key('story-list-back')));
      await t.pumpAndSettle();
      expect(textOf(t), '架空の例文');
      expect(fake.inputs, hasLength(1));
    },
  );
  testWidgets(
    'session timeout offers local support and single retry without accepting late login',
    (t) async {
      final gate = Completer<bool>();
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: SessionStartupScreen(
            restoreSession: () =>
                ++calls == 1 ? gate.future : Future.value(false),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 21));
      await t.pumpAndSettle();
      await t.tap(find.text('緊急・相談先'));
      await t.pumpAndSettle();
      expect(find.textContaining('119'), findsOneWidget);
      await t.tap(find.text('閉じる'));
      await t.pumpAndSettle();
      await t.tap(find.text('再試行'));
      await t.tap(find.text('再試行'));
      gate.complete(true);
      await t.pumpAndSettle();
      expect(calls, 2);
      expect(find.byKey(input), findsNothing);
    },
  );
}
