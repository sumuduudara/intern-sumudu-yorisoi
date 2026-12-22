import 'package:flutter/material.dart';

import 'home_screen.dart';
import 'login_screen.dart';
import 'safety_support.dart';

/// Checks the saved session once at startup, before displaying either screen.
class SessionStartupScreen extends StatefulWidget {
  const SessionStartupScreen({super.key, required this.restoreSession});

  final Future<bool> Function() restoreSession;

  @override
  State<SessionStartupScreen> createState() => _SessionStartupScreenState();
}

class _SessionStartupScreenState extends State<SessionStartupScreen> {
  late Future<bool> _session;
  Future<bool> _restore() =>
      Future<bool>.sync(widget.restoreSession)
          .timeout(const Duration(seconds: 20));

  @override
  void initState() {
    super.initState();
    _session = _restore();
  }

  void _retry(Future<bool> failed) {
    if (!identical(_session, failed)) return;
    final session = _restore();
    setState(() {
      _session = session;
    });
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _session;
    return FutureBuilder<bool>(
      future: attempt,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('ログイン状態を確認中...'),
                  SupportButton(),
                ],
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'ログイン状態を確認できませんでした。接続を確認してください。',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _retry(attempt),
                        child: const Text('再試行'),
                      ),
                      const SupportButton(),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        return snapshot.data == true ? const HomeScreen() : const LoginScreen();
      },
    );
  }
}
