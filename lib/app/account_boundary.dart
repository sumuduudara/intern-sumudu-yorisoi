import 'dart:async';

import 'package:flutter/material.dart';

/// Synchronous invalidation also works while a hidden tab isn't drawing frames.
class AccountLifetime extends ChangeNotifier {
  bool _ended = false;
  bool get ended => _ended;

  void _end() {
    if (_ended) return;
    _ended = true;
    notifyListeners();
  }

  static AccountLifetime? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AccountScope>()?.lifetime;
}

class _AccountScope extends InheritedWidget {
  const _AccountScope({
    required this.lifetime,
    required super.child,
    super.key,
  });
  final AccountLifetime lifetime;

  @override
  bool updateShouldNotify(_AccountScope oldWidget) => false;
}

/// Owns the entire navigator, including dialogs and routes above Home.
class AccountBoundary extends StatefulWidget {
  const AccountBoundary({
    super.key,
    required this.initialUid,
    required this.changes,
    required this.child,
  });
  final String? initialUid;
  final Stream<String?> changes;
  final Widget child;

  @override
  State<AccountBoundary> createState() => _AccountBoundaryState();
}

class _AccountBoundaryState extends State<AccountBoundary> {
  late String? _uid;
  late final StreamSubscription<String?> _subscription;
  AccountLifetime _lifetime = AccountLifetime();
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _uid = widget.initialUid;
    _subscription = widget.changes.listen(
      _changed,
      onError: (Object _) => _fail(),
      onDone: _fail,
      cancelOnError: true,
    );
  }

  void _fail() {
    if (!mounted || _failed) return;
    _lifetime._end();
    setState(() => _failed = true);
  }

  void _changed(String? next) {
    if (!mounted || _failed || next == _uid) return;
    final previous = _uid;
    _uid = next;
    // Initial sign-in must let registration finish its displayName update.
    if (previous == null) return;
    _lifetime._end();
    setState(() => _lifetime = AccountLifetime());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    _lifetime.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _failed
      ? const MaterialApp(
          home: Scaffold(
            body: SafeArea(
              child: Center(child: Text('ログイン状態を確認できません。アプリを開き直してください。')),
            ),
          ),
        )
      : _AccountScope(
          key: ObjectKey(_lifetime),
          lifetime: _lifetime,
          child: widget.child,
        );
}
