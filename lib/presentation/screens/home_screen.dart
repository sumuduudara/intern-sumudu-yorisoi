import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../app/account_boundary.dart';
import '../../domain/emotions/emotion_analysis_result.dart';
import '../../domain/emotions/safety_routing.dart';
import '../../domain/stories/story_draft.dart';
import '../../services/auth/firebase_auth_service.dart';
import '../../services/emotion/emotion_analysis_service.dart';
import '../../services/emotion/firebase_emotion_model.dart';
import '../../services/voice/speech_to_text_service.dart';
import '../../repositories/story_repository.dart';
import '../controllers/voice_input_controller.dart';
import 'welcome_screen.dart';
import 'privacy_documents.dart';
import 'safety_support.dart';
import 'settings_screen.dart';
import 'story_list_screen.dart';
import '../widgets/home/analysis_loading_view.dart';
import '../widgets/home/feeling_input_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.logoutAction,
    this.authService,
    this.displayName,
    this.previewOnly = false,
    this.analysisPreviewAction,
    this.voiceRecognition,
    this.emotionAnalyzer,
    this.storyRepository,
  }) : assert(analysisPreviewAction == null || previewOnly);

  final Future<void> Function()? logoutAction;
  final FirebaseAuthService? authService;
  final String? displayName;
  final bool previewOnly;
  final VoiceRecognition? voiceRecognition;
  final EmotionAnalyzer? emotionAnalyzer;
  final StoryRepository? storyRepository;

  /// Only used in explicit previewOnly mode, never in the production flow.
  final Future<void> Function(String text)? analysisPreviewAction;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isSigningOut = false;
  final _feelingController = TextEditingController();
  final _feelingFocus = FocusNode();
  bool _isAnalyzing = false;
  bool _canRetry = false;
  bool _allowRoomChoice = false;
  String? _inputError;
  int _analysisRequest = 0;
  late final VoiceInputController _voice;
  late final EmotionAnalyzer _emotionAnalyzer;

  AccountLifetime? _account;

  @override
  void initState() {
    super.initState();
    _account = AccountLifetime.of(context);
    _account?.addListener(_endSession);
    _emotionAnalyzer =
        widget.emotionAnalyzer ??
        EmotionAnalysisService(model: FirebaseEmotionModel());
    _voice = VoiceInputController(
      textController: _feelingController,
      recognition: widget.voiceRecognition ?? SpeechToTextService.instance,
    )..addListener(_voiceChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  bool _prompting = false;
  bool _voiceNoticeAccepted = false;
  bool get _active => mounted && _account?.ended != true;

  void _endSession() {
    _analysisRequest++;
    unawaited(_voice.cancel());
    _feelingController.clear();
  }

  Future<bool> _confirm(bool voice) async {
    if (_prompting || !_active) return false;
    _prompting = true;
    _feelingFocus.unfocus();
    try {
      final accepted = await confirmProcessing(context, voice: voice);
      return accepted && _active && !_isSigningOut;
    } finally {
      _prompting = false;
    }
  }

  Future<void> _microphone() async {
    if (!_active || _isAnalyzing || _isSigningOut || !_voice.canTap) return;
    if (!_voiceNoticeAccepted) {
      if (!await _confirm(true)) return;
      _voiceNoticeAccepted = true;
    }
    _feelingFocus.unfocus();
    setState(() {
      _inputError = null;
      _canRetry = false;
    });
    await _voice.toggle();
  }

  void _voiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" can be the OS permission dialog, not a background recording.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_voice.cancel());
    }
  }

  FirebaseAuthService? get _profile {
    if (widget.previewOnly) return null;
    return widget.authService ??
        (Firebase.apps.isEmpty ? null : FirebaseAuthService());
  }

  String? get _displayName {
    final profile = _profile;
    return profile == null ? widget.displayName : profile.displayName;
  }

  @override
  void dispose() {
    _account?.removeListener(_endSession);
    _analysisRequest++;
    WidgetsBinding.instance.removeObserver(this);
    _voice.removeListener(_voiceChanged);
    _voice.dispose();
    _feelingController.dispose();
    _feelingFocus.dispose();
    super.dispose();
  }

  void _cancelAnalysis() {
    _analysisRequest++;
    setState(() {
      _isAnalyzing = false;
      if (!widget.previewOnly) {
        _inputError = '結果の表示を中止しました。送信済みの通信は取り消せません。';
        _canRetry = false;
      }
    });
  }

  Future<void> _chooseRoom() async {
    if (!_active ||
        !_canRetry ||
        !_allowRoomChoice ||
        _prompting ||
        _voice.busy ||
        _isAnalyzing ||
        _isSigningOut) {
      return;
    }
    _prompting = true;
    try {
      final choice = await showDialog<EmotionCategory>(
        context: context,
        builder: (context) => SimpleDialog(
          constraints: const BoxConstraints(maxWidth: 350),
          backgroundColor: const Color(0xFFFFFAF7),
          title: const Text(
            'AIを使わずに選ぶ',
            style: TextStyle(
              fontFamily: 'Zen Maru Gothic',
              fontWeight: FontWeight.bold,
              color: Color(0xFF57413C),
            ),
          ),
          children: [
            for (final entry in StorySelection.approvedPets.entries)
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                onPressed: () => Navigator.pop(context, entry.key),
                child: Text(
                  '${entry.value.japanese} ・ ${entry.key.japanese}',
                  style: const TextStyle(
                    fontFamily: 'Zen Maru Gothic',
                    color: Color(0xFF57413C),
                  ),
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル'),
            ),
          ],
        ),
      );
      if (!mounted ||
          choice == null ||
          !_active ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      _openStories(EmotionAnalysisResult(main: choice));
    } finally {
      _prompting = false;
    }
  }

  void _openStories(EmotionAnalysisResult result) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            StoryListScreen(result: result, repository: widget.storyRepository),
      ),
    );
  }

  Future<void> _submitFeeling() async {
    if (!_active ||
        _isAnalyzing ||
        _isSigningOut ||
        _voice.busy ||
        _prompting) {
      return;
    }
    final text = _feelingController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _inputError = '今の気持ちを入力してください。';
        _canRetry = false;
      });
      _feelingFocus.requestFocus();
      return;
    }
    _feelingFocus.unfocus();
    final route = safetyRouteFor(text);
    if (route != SafetyRoute.ordinary) {
      _prompting = true;
      try {
        final proceed = await showSafetySupport(
          context,
          clarify: route == SafetyRoute.clarify,
        );
        if (!proceed ||
            route == SafetyRoute.urgent ||
            !_active ||
            widget.previewOnly) {
          return;
        }
      } finally {
        _prompting = false;
      }
    }
    if (!widget.previewOnly && !await _confirm(false)) return;
    if (!mounted ||
        !_active ||
        _voice.busy ||
        _isAnalyzing ||
        _isSigningOut ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final request = ++_analysisRequest;
    setState(() {
      _isAnalyzing = true;
      _inputError = null;
      _canRetry = false;
    });
    try {
      if (widget.previewOnly) {
        await _runVisualPreview(text, request);
        return;
      }
      final result = await _emotionAnalyzer.analyze(text);
      if (!mounted || request != _analysisRequest) return;
      if (ModalRoute.of(context)?.isCurrent == false) {
        setState(() => _isAnalyzing = false);
        return;
      }
      _feelingController.clear();
      _voice.clearFeedback();
      setState(() => _isAnalyzing = false);
      _openStories(result);
    } catch (error) {
      if (!mounted || request != _analysisRequest) return;
      setState(() {
        _isAnalyzing = false;
        _inputError = widget.previewOnly
            ? 'プレビューの表示に失敗しました。もう一度お試しください。'
            : (error is EmotionAnalysisException
                  ? error.japaneseMessage
                  : const EmotionAnalysisException(
                      EmotionAnalysisError.apiFailure,
                    ).japaneseMessage);
        _canRetry = true;
        _allowRoomChoice =
            !widget.previewOnly &&
            route == SafetyRoute.ordinary &&
            !(error is EmotionAnalysisException &&
                error.code == EmotionAnalysisError.blocked);
      });
    }
  }

  Future<void> _runVisualPreview(String text, int request) async {
    final action = widget.analysisPreviewAction;
    if (action == null) {
      await Future<void>.delayed(const Duration(seconds: 3));
    } else {
      await action(text);
    }
    if (!mounted || request != _analysisRequest) return;
    setState(() => _isAnalyzing = false);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('UIプレビュー'),
        content: const Text(
          '感情分析・おすすめ画面はまだ接続されていません。'
          '入力内容は送信していません。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('入力に戻る'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSettings() async {
    await _voice.cancel();
    if (!mounted || _account?.ended == true) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          authService: _profile,
          displayName: widget.displayName,
          onLogout: widget.previewOnly ? null : _logout,
        ),
      ),
    );
    // Firebase's updated displayName is read again when returning from Settings.
    if (mounted) setState(() {});
  }

  Future<bool> _logout() async {
    if (!_active || _isSigningOut) return false;
    setState(() => _isSigningOut = true);
    var openedWelcome = false;
    try {
      final action = widget.logoutAction;
      if (action != null) {
        await action();
      } else {
        await FirebaseAuthService().signOut();
      }
      if (!mounted || _account?.ended == true) return true;
      _endSession();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (route) => false,
      );
      openedWelcome = true;
    } catch (_) {
      if (!mounted) return false;
      // The Settings screen presents the retryable error.
    } finally {
      if (mounted && !openedWelcome) setState(() => _isSigningOut = false);
    }
    return openedWelcome;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isAnalyzing,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          unawaited(_voice.cancel());
        } else if (_isAnalyzing) {
          _cancelAnalysis();
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            if (_isAnalyzing)
              AnalysisLoadingView(
                message: _feelingController.text.trim(),
                displayName: _displayName,
                onCancel: _cancelAnalysis,
                previewOnly: widget.previewOnly,
              )
            else
              FeelingInputView(
                controller: _feelingController,
                focusNode: _feelingFocus,
                displayName: _displayName,
                onSubmit: _isSigningOut || _voice.busy ? null : _submitFeeling,
                onMicrophone: _isSigningOut || !_voice.canTap
                    ? null
                    : _microphone,
                voiceHint: _voice.hint,
                voiceListening: _voice.phase == VoiceInputPhase.listening,
                voiceBusy: _voice.busy,
                onSettings: _isSigningOut ? null : _showSettings,
                onChanged: (_) {
                  _voice.clearError();
                  if (_inputError != null) {
                    setState(() {
                      _inputError = null;
                      _canRetry = false;
                    });
                  }
                },
                error: _voice.error ?? _inputError,
                canRetry: _canRetry,
                onChooseRoom: _allowRoomChoice && _canRetry && !_voice.busy
                    ? _chooseRoom
                    : null,
                onSupport: () {
                  _feelingFocus.unfocus();
                  unawaited(_voice.cancel());
                },
              ),
            if (_isSigningOut)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0xCCFBF5EF),
                  child: Center(child: Text('ログアウト中...')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
