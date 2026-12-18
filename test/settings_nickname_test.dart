import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/services/auth/firebase_auth_service.dart';
import 'package:yorisoi/presentation/screens/settings_screen.dart';
import 'package:yorisoi/services/settings/audio_preferences.dart';

import 'audio_preferences_test.dart' show MemoryAudioStore;

class Profile extends Fake implements FirebaseAuthService {
  String? user = 'user-a', name = '元の名前';
  Completer<void>? gate;
  bool fail = false;
  int writes = 0;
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
