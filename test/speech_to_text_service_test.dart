import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:yorisoi/presentation/controllers/voice_input_controller.dart';
import 'package:yorisoi/services/voice/speech_to_text_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late SpeechToTextService service;

  Future<void> event(String method, Object argument) async {
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, argument)),
      null,
    );
  }

  setUp(() {
    calls = [];
    service = SpeechToTextService(speech: stt.SpeechToText.withMethodChannel());
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'listen' => true,
        'locales' => ['ja_JP:日本語'],
        _ => null,
      };
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets(
    'callbacks from a failed permission request cannot reach the next account',
    (tester) async {
      final plugin = stt.SpeechToText.withMethodChannel();
      final shared = SpeechToTextService(speech: plugin);
      final permission = Completer<bool>();
      var attempts = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'initialize' && ++attempts == 1) {
          return permission.future;
        }
        if (call.method == 'cancel') return null;
        return true;
      });
      VoiceInputController home() {
        final text = TextEditingController();
        final controller = VoiceInputController(
          textController: text,
          recognition: shared,
          isWeb: true,
        );
        addTearDown(text.dispose);
        addTearDown(controller.dispose);
        return controller;
      }

      final first = home();
      final second = home();
      final opening = first.toggle();
      await tester.pump();
      final staleStatus = plugin.statusListener!;
      final staleError = plugin.errorListener!;
      final closing = first.cancel();
      final replacement = second.toggle();
      await tester.pump();
      expect(attempts, 1);
      permission.complete(false);
      await tester.pump();
      await Future.wait([opening, closing, replacement]);
      expect(attempts, 2);
      staleStatus('listening');
      expect(second.phase, VoiceInputPhase.preparing);
      plugin.statusListener!('listening');
      staleError(SpeechRecognitionError('network', false));
      staleStatus('done');
      await tester.pump();
      expect(second.phase, VoiceInputPhase.listening);
      expect(second.error, isNull);
      await second.cancel();
    },
  );

  testWidgets(
    'shared plugin registers the next Home only after pending initialization and cancel',
    (tester) async {
      final permission = Completer<bool>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'initialize') return permission.future;
        if (call.method == 'listen') return true;
        return null;
      });
      VoiceInputController home() {
        final text = TextEditingController();
        final controller = VoiceInputController(
          textController: text,
          recognition: service,
          isWeb: true,
        );
        addTearDown(text.dispose);
        addTearDown(controller.dispose);
        return controller;
      }

      final first = home();
      final second = home();
      final opening = first.toggle();
      await tester.pump();
      final closing = first.cancel();
      final replacement = second.toggle();
      await tester.pump();
      expect(calls.map((c) => c.method), ['initialize']);
      permission.complete(true);
      await tester.pump();
      await Future.wait([opening, closing, replacement]);
      expect(calls.map((c) => c.method), ['initialize', 'cancel', 'listen']);
      await event('notifyStatus', 'listening');
      expect(second.phase, VoiceInputPhase.listening);
      await event(
        'notifyError',
        jsonEncode({'errorMsg': 'network', 'permanent': false}),
      );
      await tester.pump();
      expect(second.error, contains('接続'));
      expect(first.error, isNull);
      expect(second.busy, isFalse);
    },
  );

  testWidgets(
    'Android does not stop after 3 seconds without a partial result',
    (tester) async {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await service.initialize(onStatus: (_) {}, onError: (_) {});
        await service.listen(localeId: 'ja_JP', onResult: (_, _) {});
        final options = calls.singleWhere((call) => call.method == 'listen');
        expect(options.arguments['localeId'], 'ja_JP');
        expect(options.arguments['pauseFor'], isNull);
        expect(options.arguments['listenFor'], 20000);
        await event('notifyStatus', 'listening');
        await tester.pump(const Duration(seconds: 4));
        expect(calls.where((call) => call.method == 'stop'), isEmpty);
        await tester.pump(const Duration(seconds: 16));
        expect(calls.where((call) => call.method == 'stop'), hasLength(1));
        await service.cancel();
      } finally {
        debugDefaultTargetPlatformOverride = previous;
      }
    },
  );

  testWidgets('native end does not hide a delayed language service error', (
    tester,
  ) async {
    final text = TextEditingController(text: '元の文');
    final voice = VoiceInputController(
      textController: text,
      recognition: service,
      isWeb: false,
    );
    addTearDown(() {
      voice.dispose();
      text.dispose();
    });
    await voice.toggle();
    await event('notifyStatus', 'listening');
    await event('notifyStatus', 'notListening');
    await event('notifyStatus', 'doneNoResult');
    await tester.pump();
    expect(voice.phase, VoiceInputPhase.stopping);
    expect(calls.where((call) => call.method == 'stop'), isEmpty);
    await event(
      'notifyError',
      jsonEncode({'errorMsg': 'error_language_unavailable', 'permanent': true}),
    );
    await tester.pump();
    expect(voice.busy, isFalse);
    expect(voice.error, contains('日本語'));
    expect(text.text, '元の文');
  });

  test('successful initialization happens once and routes callbacks to current Home', () async {
    final first = <String>[];
    final second = <String>[];
    expect(
      await service.initialize(onStatus: first.add, onError: first.add),
      isTrue,
    );
    await service.cancel();
    expect(
      await service.initialize(onStatus: second.add, onError: second.add),
      isTrue,
    );
    await event('notifyStatus', 'listening');
    await event(
      'notifyError',
      jsonEncode({'errorMsg': 'network', 'permanent': false}),
    );
    expect(first, isEmpty);
    expect(second, ['listening', 'network']);
    final init = calls.where((call) => call.method == 'initialize').single;
    expect(init.arguments['debugLogging'], false);
    expect(init.arguments['noBluetooth'], true);
    await service.cancel();
  });

  testWidgets(
    'real plugin options and 2-second partial-to-final fallback keep web-like results',
    (tester) async {
      final text = TextEditingController(text: '元の文');
      final voice = VoiceInputController(
        textController: text,
        recognition: service,
        isWeb: true,
      );
      addTearDown(() {
        voice.dispose();
        text.dispose();
      });
      await voice.toggle();
      final listen = calls.singleWhere((call) => call.method == 'listen');
      expect(listen.arguments['localeId'], 'ja-JP');
      expect(listen.arguments['partialResults'], true);
      expect(listen.arguments['listenFor'], 20000);
      expect(listen.arguments['listenMode'], stt.ListenMode.dictation.index);
      await event('notifyStatus', 'listening');
      await event(
        'textRecognition',
        jsonEncode({
          'alternates': [
            {'recognizedWords': 'とても寂しいです', 'confidence': -1.0},
          ],
          'resultType': 0,
        }),
      );
      await event('notifyStatus', 'notListening');
      await event('notifyStatus', 'done');
      await tester.pump();
      expect(voice.phase, VoiceInputPhase.stopping);
      await tester.pump(const Duration(seconds: 2));
      expect(voice.busy, isFalse);
      expect(text.text, '元の文\nとても寂しいです');
      expect(voice.error, isNull);
      expect(calls.where((call) => call.method == 'cancel'), hasLength(1));
    },
  );
}
