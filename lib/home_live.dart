import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'app/theme/app_theme.dart';
import 'firebase_options.dart';
import 'presentation/screens/home_screen.dart';
import 'services/firebase_app_check_bootstrap.dart';

/// Development-only live Home verification without creating a test account.
/// Uses real Firebase and Gemini. Normal authentication still starts in main.dart.
Future<void> main() async {
  if (!kDebugMode) return;
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await initializeLocalAppCheck();
  runApp(
    MaterialApp(
      title: 'Yorisoi - Live Home Check',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const HomeScreen(),
    ),
  );
}
