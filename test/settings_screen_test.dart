import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/presentation/screens/settings_screen.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;

void main() {
  testWidgets(
    'Tab shows focus and Enter and Space activate both audio toggles',
    (t) async {
      final prefs = AudioPreferences(store: MemoryAudioStore());
      await t.pumpWidget(MaterialApp(home: SettingsScreen(preferences: prefs)));
      await t.pumpAndSettle();
      for (final name in ['mute', 'autoplay']) {
        final target = find.byKey(Key('settings-$name'));
        final gesture = find
            .descendant(of: target, matching: find.byType(GestureDetector))
            .first;
        bool focused() => Focus.of(t.element(gesture)).hasPrimaryFocus;
        for (var i = 0; i < 12 && !focused(); i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.pumpAndSettle();
        }
        expect(focused(), isTrue);
        final box = t.widget<DecoratedBox>(
          find
              .descendant(of: gesture, matching: find.byType(DecoratedBox))
              .first,
        );
        expect((box.decoration as BoxDecoration).border, isNotNull);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(name == 'mute' ? prefs.muted : prefs.autoPlay, isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.space);
        await t.pumpAndSettle();
        expect(name == 'mute' ? prefs.muted : prefs.autoPlay, isFalse);
      }
    },
  );

  testWidgets(
    'original Figma assets and real nickname preserve the reference layout',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            displayName: '実際の名前',
            preferences: AudioPreferences(store: MemoryAudioStore()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('実際の名前'), findsOneWidget);
      expect(find.text('Sumudu'), findsNothing);
      expect(find.text('OFF'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, true);
      final background = tester
          .widgetList<Image>(find.byType(Image))
          .where(
            (image) =>
                image.image is AssetImage &&
                (image.image as AssetImage).assetName ==
                    'assets/images/settings/background.png',
          );
      expect(background, hasLength(1));
      expect(tester.getTopLeft(find.text('ニックネーム')).dy, lessThan(165));
      expect(tester.getBottomLeft(find.text('ログアウト')).dy, lessThan(620));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Japanese controls save and restore; documents explicitly pending approval',
    (tester) async {
      final store = MemoryAudioStore();
      final prefs = AudioPreferences(store: store);
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(preferences: prefs)),
      );
      await tester.pumpAndSettle();
      tester
          .widget<Slider>(find.byKey(const Key('settings-volume')))
          .onChanged!(.42);
      await tester.pumpAndSettle();
      expect(prefs.volume, .42);
      await tester.tap(find.byKey(const Key('settings-mute')));
      await tester.pumpAndSettle();
      expect(prefs.muted, true);
      final restored = AudioPreferences(store: store);
      await restored.load();
      expect(restored.volume, .42);
      expect(restored.muted, true);
      await tester.tap(find.byKey(const Key('settings-autoplay')));
      await tester.pumpAndSettle();
      expect(prefs.autoPlay, true);
      final autoplayRestored = AudioPreferences(store: store);
      await autoplayRestored.load();
      expect(autoplayRestored.autoPlay, true);
      await tester.ensureVisible(find.text('プライバシー情報'));
      await tester.tap(find.text('プライバシー情報'));
      await tester.pumpAndSettle();
      expect(find.textContaining('公開URLはまだ登録'), findsOneWidget);
      expect(find.text('通知'), findsNothing);
    },
  );
  testWidgets(
    'logout cancellation does not call auth, confirmation guards duplicate operations and errors retry',
    (tester) async {
      var calls = 0;
      final pending = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            preferences: AudioPreferences(store: MemoryAudioStore()),
            onLogout: () {
              calls++;
              return pending.future;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('ログアウト'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'ログアウト'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ログアウト'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'ログアウト'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ログアウト'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ログアウトする'));
      await tester.pump();
      expect(calls, 1);
      expect(find.text('ログアウト中...'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'ログアウト中...'),
            )
            .onPressed,
        isNull,
      );
      pending.complete(false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-logout-error')), findsOneWidget);
    },
  );
  testWidgets('small screen and large Japanese text scroll without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, ch) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: ch!,
        ),
        home: SettingsScreen(
          preferences: AudioPreferences(store: MemoryAudioStore()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('アプリ情報'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
