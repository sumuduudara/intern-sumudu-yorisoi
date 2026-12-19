import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/account_boundary.dart';
import 'app/yorisoi_app.dart';
import 'firebase_options.dart';
import 'presentation/screens/safety_support.dart';
import 'services/auth/firebase_auth_service.dart';
import 'services/firebase_app_check_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await initializeLocalAppCheck();
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('安全な接続を確認できません。設定と通信環境を確認して、アプリを開き直してください。'),
                  SupportButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  final authService = FirebaseAuthService();
  runApp(
    AccountBoundary(
      initialUid: authService.currentUserId,
      changes: authService.accountChanges,
      child: YorisoiApp(restoreSession: authService.restoreSession),
    ),
  );
}
