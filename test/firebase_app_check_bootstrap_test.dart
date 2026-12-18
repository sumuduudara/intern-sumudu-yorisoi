import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/services/firebase_app_check_bootstrap.dart';

void main() {
  test(
    'release providers are platform-specific and require attestation',
    () async {
      final providers = <Object>[];
      Future<void> run(
        TargetPlatform platform, {
        bool web = false,
        String key = '',
        String? token = 'synthetic',
      }) => activateReleaseCheck(
        web: web,
        platform: platform,
        siteKey: key,
        activate: (p) async {
          providers.add(p);
        },
        token: () async => token,
      );
      await expectLater(
        run(TargetPlatform.android, web: true),
        throwsStateError,
      );
      await expectLater(run(TargetPlatform.linux), throwsUnsupportedError);
      expect(providers, isEmpty);
      await run(TargetPlatform.linux, web: true, key: 'synthetic');
      await run(TargetPlatform.android);
      await run(TargetPlatform.iOS);
      expect(providers, [
        isA<ReCaptchaEnterpriseProvider>(),
        isA<AndroidPlayIntegrityProvider>(),
        isA<AppleAppAttestWithDeviceCheckFallbackProvider>(),
      ]);
      for (final token in [null, '', '  ']) {
        await expectLater(
          run(TargetPlatform.android, token: token),
          throwsStateError,
        );
      }
      expect(providers.whereType<WebDebugProvider>(), isEmpty);
    },
  );

  test('failed provider activation never requests a token or retries in debug mode', () async {
    var calls = 0;
    await expectLater(
      activateReleaseCheck(
        web: true,
        platform: TargetPlatform.android,
        siteKey: 'synthetic',
        activate: (provider) async {
          expect(provider, isA<ReCaptchaEnterpriseProvider>());
          calls++;
          throw StateError('synthetic rejection');
        },
        token: () async => fail('Token requested after failed activation'),
      ),
      throwsStateError,
    );
    expect(calls, 1);
  });

  bool allowed({
    bool enabled = true,
    bool isWeb = true,
    bool isDebug = true,
    String url = 'http://localhost:8879',
  }) => shouldUseLocalAppCheckDebug(
    enabled: enabled,
    isWeb: isWeb,
    isDebug: isDebug,
    origin: Uri.parse(url),
  );

  test('permits explicitly enabled localhost Web debug runs', () {
    for (final host in ['localhost', '127.0.0.1', '[::1]']) {
      expect(allowed(url: 'http://$host:8879'), isTrue);
    }
  });

  test('never enables debug attestation implicitly or in release/native', () {
    expect(allowed(enabled: false), isFalse);
    expect(allowed(isWeb: false), isFalse);
    expect(allowed(isDebug: false), isFalse);
  });

  test('rejects public origins, deceptive hostnames and non-Web schemes', () {
    for (final url in [
      'https://yorisoi.example',
      'https://localhost.example',
      'https://127.0.0.1.example',
      'file:///localhost/index.html',
    ]) {
      expect(allowed(url: url), isFalse, reason: url);
    }
  });
}
