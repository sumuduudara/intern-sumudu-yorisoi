import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Debug attestation is deliberately restricted to opt-in localhost Web runs.
bool shouldUseLocalAppCheckDebug({
  required bool enabled,
  required bool isWeb,
  required bool isDebug,
  required Uri origin,
}) {
  return enabled &&
      isWeb &&
      isDebug &&
      (origin.scheme == 'http' || origin.scheme == 'https') &&
      const {'localhost', '127.0.0.1', '::1', '[::1]'}.contains(origin.host);
}

/// Call after Firebase.initializeApp and before creating Firebase AI clients.
/// Trust the generated token in Firebase Console; never put it in source code.
/// Profile/release require real attestation before authentication starts.
Future<void> initializeLocalAppCheck() async {
  if (!kDebugMode) {
    final check = FirebaseAppCheck.instance;
    await activateReleaseCheck(
      web: kIsWeb,
      platform: defaultTargetPlatform,
      siteKey: const String.fromEnvironment(
        'YORISOI_RECAPTCHA_ENTERPRISE_SITE_KEY',
      ),
      activate: (provider) async {
        if (provider is WebProvider) {
          await check.activate(providerWeb: provider);
        } else if (provider is AndroidAppCheckProvider) {
          await check.activate(providerAndroid: provider);
        } else if (provider is AppleAppCheckProvider) {
          await check.activate(providerApple: provider);
        } else {
          throw UnsupportedError('Unsupported attestation provider');
        }
      },
      token: () => check.getToken(),
    );
    return;
  }
  if (!shouldUseLocalAppCheckDebug(
    enabled: const bool.fromEnvironment('YORISOI_APP_CHECK_DEBUG'),
    isWeb: kIsWeb,
    isDebug: kDebugMode,
    origin: Uri.base,
  )) {
    if (kDebugMode && const bool.fromEnvironment('YORISOI_AI_DIAGNOSTICS')) {
      debugPrint('YORISOI_APP_CHECK debug_provider_not_activated');
    }
    return;
  }

  await FirebaseAppCheck.instance.activate(providerWeb: WebDebugProvider());
  if (kDebugMode && const bool.fromEnvironment('YORISOI_AI_DIAGNOSTICS')) {
    debugPrint('YORISOI_APP_CHECK debug_provider_activated');
  }
}

/// No debug provider or unauthenticated retry in profile/release builds.
Future<void> activateReleaseCheck({
  required bool web,
  required TargetPlatform platform,
  required String siteKey,
  required Future<void> Function(Object provider) activate,
  required Future<String?> Function() token,
}) async {
  if (web) {
    if (siteKey.trim().isEmpty) {
      throw StateError('Missing App Check configuration');
    }
    await activate(ReCaptchaEnterpriseProvider(siteKey.trim()));
  } else {
    await activate(switch (platform) {
      TargetPlatform.android => const AndroidPlayIntegrityProvider(),
      TargetPlatform.iOS =>
        const AppleAppAttestWithDeviceCheckFallbackProvider(),
      _ => throw UnsupportedError('Unsupported App Check platform'),
    });
  }
  if ((await token())?.trim().isNotEmpty != true) {
    throw StateError('App Check unavailable');
  }
}
