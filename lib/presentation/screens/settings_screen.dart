import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../services/auth/firebase_auth_service.dart';

import '../../services/settings/audio_preferences.dart';
import '../widgets/settings/settings_view.dart';

/// App settings; legal documents remain unavailable until approved content exists.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.preferences,
    this.onLogout,
    this.displayName,
    this.authService,
  });
  final String? displayName;
  final FirebaseAuthService? authService;
  final AudioPreferences? preferences;

  /// Existing Home/Auth flow performs signOut and clears protected routes.
  final Future<bool> Function()? onLogout;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AudioPreferences _audio;
  late final FirebaseAuthService? _auth;
  late final String? _userId;
  late final TextEditingController _nickname;
  bool _savingNickname = false;
  String? _nicknameError, _nicknameStatus;
  bool _loggingOut = false;
  String? _logoutError;
  @override
  void initState() {
    super.initState();
    _auth =
        widget.authService ??
        (Firebase.apps.isEmpty ? null : FirebaseAuthService());
    _userId = _auth?.currentUserId;
    _nickname = TextEditingController(
      text: _auth?.displayName ?? widget.displayName ?? '',
    );
    _audio = widget.preferences ?? AudioPreferences.instance;
    unawaited(_audio.load());
  }

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _saveNickname() async {
    if (_savingNickname || _loggingOut || _userId == null) return;
    final name = _nickname.text.trim();
    if (name.isEmpty ||
        name.runes.length > 30 ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(name)) {
      setState(() {
        _nicknameError = 'ニックネームは1〜30文字で入力してください。';
        _nicknameStatus = null;
      });
      return;
    }
    setState(() {
      _savingNickname = true;
      _nicknameError = null;
      _nicknameStatus = null;
    });
    try {
      await _auth!.updateNickname(expectedUserId: _userId, nickname: name);
      if (mounted) {
        _nickname.text = name;
        setState(() => _nicknameStatus = '保存しました');
        FocusScope.of(context).unfocus();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _nicknameError = '保存できませんでした。ログイン状態と接続を確認して再試行してください。');
      }
    } finally {
      if (mounted) setState(() => _savingNickname = false);
    }
  }

  Future<void> _logout() async {
    if (_loggingOut || _savingNickname || widget.onLogout == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('ログアウトしますか？'),
        content: const Text('この端末でのログインを終了します。音声設定は端末に残ります。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('ログアウトする'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _loggingOut = true;
      _logoutError = null;
    });
    try {
      final success = await widget.onLogout!();
      if (mounted && !success) {
        setState(() => _logoutError = 'ログアウトできませんでした。もう一度お試しください。');
      }
    } catch (_) {
      if (mounted) setState(() => _logoutError = 'ログアウトできませんでした。もう一度お試しください。');
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  void _information(String title, String text) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(text)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('閉じる')),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_loggingOut && !_savingNickname,
    child: AnimatedBuilder(
      animation: _audio,
      builder: (context, _) => SettingsView(
        audio: _audio,
        nicknameController: _nickname,
        nicknameEditable: _userId != null && !_savingNickname && !_loggingOut,
        savingNickname: _savingNickname,
        nicknameMessage: _nicknameError ?? _nicknameStatus,
        onSaveNickname: _saveNickname,
        onNicknameChanged: (_) {
          if (_nicknameStatus != null || _nicknameError != null) {
            setState(() {
              _nicknameStatus = null;
              _nicknameError = null;
            });
          }
        },
        loggingOut: _loggingOut,
        logoutError: _logoutError,
        onBack: _loggingOut || _savingNickname
            ? null
            : () => Navigator.of(context).maybePop(),
        onLogout: _loggingOut || _savingNickname || widget.onLogout == null
            ? null
            : _logout,
        onPrivacy: () => _information(
          'プライバシー情報',
          'プライバシーポリシー\n承認済みの正式な文書・公開URLはまだ登録されていません。公開前に内容の確認が必要です。\n\n利用規約\n承認済みの正式な文書・公開URLはまだ登録されていません。',
        ),
        onInformation: () => _information(
          'Yorisoiについて',
          'Yorisoi\n開発版 0.1.0+1\n事前収録のお話を聴くアプリです。実際のライブ配信ではありません。\n音声・素材のクレジットは各再生画面に表示します。',
        ),
      ),
    ),
  );
}
