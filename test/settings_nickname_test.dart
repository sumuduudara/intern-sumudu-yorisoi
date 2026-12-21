import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/services/auth/firebase_auth_service.dart';
import 'package:yorisoi/presentation/screens/home_screen.dart';
import 'package:yorisoi/presentation/screens/settings_screen.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;

class Profile extends Fake implements FirebaseAuthService {
  String? user = 'user-a', name = '元の名前';
  Completer<void>? gate;
  bool fail = false;
  int writes = 0;
  final changes = StreamController<String?>.broadcast();
  @override
  Stream<String?> get accountChanges => changes.stream;
  @override
  String? get currentUserId => user;
  @override
  String? get displayName => name;
  @override
  Future<void> updateNickname({
    required String expectedUserId,
    required String nickname,
  }) async {
    writes++;
    await gate?.future;
    if (fail || user != expectedUserId) throw StateError('private');
    name = nickname;
  }
}

void main() {
  final field = find.byKey(const Key('settings-nickname'));
  final save = find.byKey(const Key('settings-nickname-save'));

  testWidgets(
    'Home refreshes after checkmark save and reads only the signed-in profile',
    (t) async {
      final a = Profile()..name = null;
      final b = Profile()
        ..user = 'user-b'
        ..name = null;
      addTearDown(a.changes.close);
      addTearDown(b.changes.close);
      Future<void> openHome(Profile profile) async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(MaterialApp(home: HomeScreen(authService: profile)));
        await t.pumpAndSettle();
      }

      await openHome(a);
      for (final name in ['さくら', 'あおい']) {
        await t.tap(find.byKey(const Key('home-settings')));
        await t.pumpAndSettle();
        await t.tap(field);
        await t.pump();
        expect(t.testTextInput.isVisible, isTrue);
        t.testTextInput.enterText(name);
        await t.pump();
        await t.tap(save);
        await t.pumpAndSettle();
        expect(find.text('保存しました'), findsOneWidget);
        await t.tap(find.byTooltip('戻る'));
        await t.pumpAndSettle();
        expect(find.text('こんばんは、$nameさん'), findsOneWidget);
      }
      await openHome(b);
      expect(find.text('こんばんは'), findsOneWidget);
      expect(b.writes, 0);
      await openHome(a);
      expect(find.text('こんばんは、あおいさん'), findsOneWidget);
    },
  );

  testWidgets(
    'a restored account can edit an unset nickname; switching clears it',
    (t) async {
      final profile = Profile()
        ..user = null
        ..name = null;
      addTearDown(profile.changes.close);
      await t.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            authService: profile,
            preferences: AudioPreferences(store: MemoryAudioStore()),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).readOnly, isTrue);
      profile.user = 'user-a';
      profile.changes.add(profile.user);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).readOnly, isFalse);
      await t.tapAt(t.getCenter(find.text('未設定')));
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);
      t.testTextInput.enterText('  あおい  ');
      await t.pump();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(profile.name, 'あおい');
      expect(find.text('保存しました'), findsOneWidget);
      profile.user = 'user-b';
      profile.name = null;
      profile.changes.add(profile.user);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('保存しました'), findsNothing);
      expect(save, findsNothing);
    },
  );

  testWidgets('the rounded nickname field accepts taps near its leading edge', (
    t,
  ) async {
    final profile = Profile()..name = null;
    addTearDown(profile.changes.close);
    await t.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          authService: profile,
          preferences: AudioPreferences(store: MemoryAudioStore()),
        ),
      ),
    );
    await t.pumpAndSettle();
    final box = t.getRect(
      find.ancestor(of: field, matching: find.byType(Container)).first,
    );
    await t.tapAt(box.centerLeft + const Offset(6, 0));
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
  });

  testWidgets(
    'nickname validates, saves trimmed profile once, and restores on reopening',
    (t) async {
      final profile = Profile();
      Future<void> open() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          MaterialApp(
            home: SettingsScreen(
              authService: profile,
              preferences: AudioPreferences(store: MemoryAudioStore()),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await open();
      await t.enterText(find.byKey(const Key('settings-nickname')), '  ');
      await t.tap(find.byKey(const Key('settings-nickname-save')));
      await t.pumpAndSettle();
      expect(profile.writes, 0);
      expect(find.textContaining('1〜30'), findsOneWidget);
      profile.gate = Completer<void>();
      await t.enterText(find.byKey(const Key('settings-nickname')), '  さくら  ');
      await t.tap(find.byKey(const Key('settings-nickname-save')));
      await t.pump();
      expect(profile.writes, 1);
      expect(
        t
            .widget<TextField>(find.byKey(const Key('settings-nickname')))
            .readOnly,
        true,
      );
      profile.gate!.complete();
      await t.pumpAndSettle();
      expect(profile.name, 'さくら');
      expect(find.text('保存しました'), findsOneWidget);
      await open();
      expect(
        t
            .widget<TextField>(find.byKey(const Key('settings-nickname')))
            .controller!
            .text,
        'さくら',
      );
    },
  );
  testWidgets(
    'changed account and failed saves do not report success or alter other profiles',
    (t) async {
      final profile = Profile();
      await t.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            authService: profile,
            preferences: AudioPreferences(store: MemoryAudioStore()),
          ),
        ),
      );
      await t.pumpAndSettle();
      profile.user = 'user-b';
      await t.enterText(find.byKey(const Key('settings-nickname')), '別の名前');
      await t.tap(find.byKey(const Key('settings-nickname-save')));
      await t.pumpAndSettle();
      expect(profile.name, '元の名前');
      expect(find.text('保存しました'), findsNothing);
      expect(find.textContaining('保存できませんでした'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      profile.user = 'user-a';
      await t.tap(find.byKey(const Key('settings-nickname-save')));
      await t.pumpAndSettle();
      expect(profile.name, '別の名前');
    },
  );
}
