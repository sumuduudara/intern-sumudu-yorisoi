import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorisoi/services/auth/firebase_auth_service.dart';

class _Credential extends Fake implements UserCredential {
  User? createdUser;
  @override
  User? get user => createdUser;
}

class _User extends Fake implements User {
  @override
  String uid = 'test-created-user';
  String? savedName;
  Object? profileError;
  int profileWrites = 0;
  void Function()? onProfileWrite;
  @override
  Future<void> updateDisplayName(String? displayName) async {
    profileWrites++;
    if (profileError != null) throw profileError!;
    savedName = displayName;
    onProfileWrite?.call();
  }

  Object? reloadError;
  Object? tokenError;
  String? token = 'fake-test-token';
  int reloadCalls = 0;
  bool? forceRefresh;
  void Function()? onReload;

  @override
  Future<void> reload() async {
    reloadCalls++;
    if (reloadError != null) throw reloadError!;
    onReload?.call();
  }

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    this.forceRefresh = forceRefresh;
    if (tokenError != null) throw tokenError!;
    return token;
  }
}

class _Auth extends Fake implements FirebaseAuth {
  int creates = 0;
  Object? createError;
  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    creates++;
    this.email = email;
    this.password = password;
    if (createError != null) throw createError!;
    user = credential.createdUser;
    return credential;
  }

  User? user;
  Stream<User?>? initialState;
  final credential = _Credential();
  String? email;
  String? password;
  Object? loginError;
  Object? signOutError;
  Object? resetError;
  String? resetEmail;
  int signOutCalls = 0;

  @override
  User? get currentUser => user;

  @override
  Stream<User?> authStateChanges() => initialState ?? Stream.value(user);

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    this.email = email;
    this.password = password;
    if (loginError != null) throw loginError!;
    return credential;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
    user = null;
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    resetEmail = email;
    if (resetError != null) throw resetError!;
  }
}

void main() {
  test(
    'nickname saves the current account only and trims the profile',
    () async {
      final user = _User();
      final auth = _Auth()..user = user;
      final service = FirebaseAuthService(auth: auth);
      await service.updateNickname(
        expectedUserId: user.uid,
        nickname: '  さくら  ',
      );
      expect(user.savedName, 'さくら');
      await expectLater(
        service.updateNickname(
          expectedUserId: 'different-user',
          nickname: 'wrong',
        ),
        throwsStateError,
      );
      expect(user.profileWrites, 1);
      auth.user = null;
      await expectLater(
        service.updateNickname(expectedUserId: user.uid, nickname: 'wrong'),
        throwsStateError,
      );
      expect(user.profileWrites, 1);
    },
  );
  test(
    'nickname invalid inputs and profile failure never report success',
    () async {
      final user = _User();
      final service = FirebaseAuthService(auth: _Auth()..user = user);
      for (final input in ['', '  ', 'あ' * 31, 'name\nline']) {
        await expectLater(
          service.updateNickname(expectedUserId: user.uid, nickname: input),
          throwsFormatException,
        );
      }
      expect(user.profileWrites, 0);
      user.profileError = FirebaseAuthException(code: 'network-request-failed');
      await expectLater(
        service.updateNickname(expectedUserId: user.uid, nickname: 'さくら'),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(user.savedName, isNull);
    },
  );

  test(
    'session change during profile write does not report current-user success',
    () async {
      final user = _User();
      final other = _User();
      final auth = _Auth()..user = user;
      user.onProfileWrite = () => auth.user = other;
      // Same UID represents the same account, so use signed-out state here.
      user.onProfileWrite = () => auth.user = null;
      await expectLater(
        FirebaseAuthService(auth: auth)
            .updateNickname(expectedUserId: user.uid, nickname: 'さくら'),
        throwsStateError,
      );
      expect(other.savedName, isNull);
    },
  );
  test(
    'register creates once then persists trimmed optional displayName',
    () async {
      final user = _User();
      final auth = _Auth()..credential.createdUser = user;
      final result = await FirebaseAuthService(auth: auth).register(
        email: ' test@example.invalid ',
        password: '123456',
        nickname: '  さくら  ',
      );
      expect(result, same(auth.credential));
      expect(auth.creates, 1);
      expect(auth.email, 'test@example.invalid');
      expect(auth.password, '123456');
      expect(user.savedName, 'さくら');
    },
  );
  test('blank nickname never writes profile', () async {
    final user = _User();
    final auth = _Auth()..credential.createdUser = user;
    await FirebaseAuthService(auth: auth).register(
      email: 'test@example.invalid',
      password: '123456',
      nickname: '  ',
    );
    expect(user.profileWrites, 0);
  });
  test('creation failure does not update a previous user profile', () async {
    final user = _User();
    final error = FirebaseAuthException(code: 'email-already-in-use');
    final auth = _Auth()
      ..user = user
      ..createError = error;
    await expectLater(
      FirebaseAuthService(auth: auth).register(
        email: 'test@example.invalid',
        password: '123456',
        nickname: 'さくら',
      ),
      throwsA(same(error)),
    );
    expect(user.profileWrites, 0);
  });
  test(
    'profile failure preserves created account; retry never recreates account',
    () async {
      final user = _User()..profileError = StateError('private error');
      final auth = _Auth()..credential.createdUser = user;
      final service = FirebaseAuthService(auth: auth);
      try {
        await service.register(
          email: 'test@example.invalid',
          password: '123456',
          nickname: 'さくら',
        );
        fail('Expected partial profile failure');
      } on RegistrationProfileException catch (error) {
        expect(error.userId, user.uid);
        expect(error.toString(), isNot(contains('private')));
        expect(auth.currentUser, same(user));
        user.profileError = null;
        await service.retryRegistrationNickname(
          expectedUserId: error.userId,
          nickname: '  さくら  ',
        );
      }
      expect(auth.creates, 1);
      expect(user.savedName, 'さくら');
      expect(auth.signOutCalls, 0);
    },
  );
  test('profile retry rejects changed session and blank nickname', () async {
    final user = _User();
    final auth = _Auth()..user = user;
    final service = FirebaseAuthService(auth: auth);
    for (final id in [null, 'different-user']) {
      await expectLater(
        service.retryRegistrationNickname(expectedUserId: id, nickname: 'さくら'),
        throwsA(isA<RegistrationProfileException>()),
      );
    }
    await expectLater(
      service.retryRegistrationNickname(
        expectedUserId: user.uid,
        nickname: ' ',
      ),
      throwsA(isA<RegistrationProfileException>()),
    );
    expect(user.profileWrites, 0);
    expect(auth.creates, 0);
  });
  test('logout calls SDK and next startup has no session to restore', () async {
    final auth = _Auth()..user = _User();
    final service = FirebaseAuthService(auth: auth);
    expect(await service.restoreSession(), isTrue);
    await service.signOut();
    expect(auth.signOutCalls, 1);
    expect(auth.currentUser, isNull);
    expect(await service.restoreSession(), isFalse);
  });

  test(
    'logout failure propagates and does not pretend user signed out',
    () async {
      final user = _User();
      final error = FirebaseAuthException(code: 'network-request-failed');
      final auth = _Auth()
        ..user = user
        ..signOutError = error;
      await expectLater(
        FirebaseAuthService(auth: auth).signOut(),
        throwsA(same(error)),
      );
      expect(auth.currentUser, same(user));
    },
  );

  test(
    'password reset sends trimmed email without changing the session',
    () async {
      final user = _User();
      final auth = _Auth()..user = user;
      await FirebaseAuthService(auth: auth)
          .sendPasswordResetEmail(email: ' student@example.com ');
      expect(auth.resetEmail, 'student@example.com');
      expect(auth.currentUser, same(user));
      expect(auth.signOutCalls, 0);
    },
  );

  test('password reset SDK error propagates to UI', () async {
    final error = FirebaseAuthException(code: 'too-many-requests');
    final auth = _Auth()..resetError = error;
    await expectLater(
      FirebaseAuthService(auth: auth)
          .sendPasswordResetEmail(email: 'student@example.com'),
      throwsA(same(error)),
    );
  });

  test('login forwards trimmed email and unchanged password to SDK', () async {
    final auth = _Auth();
    final service = FirebaseAuthService(auth: auth);
    expect(
      await service.login(
        email: ' student@example.com ',
        password: ' test input ',
      ),
      same(auth.credential),
    );
    expect(auth.email, 'student@example.com');
    expect(auth.password, ' test input ');
  });

  test('login propagates SDK failure to caller', () async {
    final error = FirebaseAuthException(code: 'invalid-credential');
    final auth = _Auth()..loginError = error;
    await expectLater(
      FirebaseAuthService(auth: auth)
          .login(email: 'student@example.com', password: 'test input'),
      throwsA(same(error)),
    );
  });

  test('no saved user does not open home', () async {
    expect(await FirebaseAuthService(auth: _Auth()).restoreSession(), isFalse);
  });

  test('restoration waits for initial Firebase auth event', () async {
    final events = StreamController<User?>();
    addTearDown(events.close);
    final auth = _Auth()..initialState = events.stream;
    var completed = false;
    final result = FirebaseAuthService(auth: auth)
        .restoreSession()
        .then((value) {
          completed = true;
          return value;
        });
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    events.add(null);
    expect(await result, isFalse);
  });

  test(
    'saved user is reloaded and token force-refreshed before restoring',
    () async {
      final user = _User();
      final auth = _Auth()..user = user;
      expect(await FirebaseAuthService(auth: auth).restoreSession(), isTrue);
      expect(user.reloadCalls, 1);
      expect(user.forceRefresh, isTrue);
      expect(auth.signOutCalls, 0);
    },
  );

  test('uses the SDK current user after reload', () async {
    final original = _User();
    final refreshed = _User();
    final auth = _Auth()..user = original;
    original.onReload = () => auth.user = refreshed;
    expect(await FirebaseAuthService(auth: auth).restoreSession(), isTrue);
    expect(original.forceRefresh, isNull);
    expect(refreshed.forceRefresh, isTrue);
  });

  test(
    'restoration cannot refresh or sign out a replacement account',
    () async {
      final original = _User();
      final replacement = _User()..uid = 'synthetic-other';
      final auth = _Auth()..user = original;
      original.onReload = () => auth.user = replacement;
      expect(await FirebaseAuthService(auth: auth).restoreSession(), isFalse);
      expect(replacement.forceRefresh, isNull);
      expect(auth.user, same(replacement));
    },
  );

  test('user disappearing during reload is not restored', () async {
    final user = _User();
    final auth = _Auth()..user = user;
    user.onReload = () => auth.user = null;
    expect(await FirebaseAuthService(auth: auth).restoreSession(), isFalse);
  });

  for (final code in [
    'user-disabled',
    'user-not-found',
    'invalid-user-token',
    'user-token-expired',
  ]) {
    test('$code clears invalid saved session', () async {
      final user = _User()..reloadError = FirebaseAuthException(code: code);
      final auth = _Auth()..user = user;
      expect(await FirebaseAuthService(auth: auth).restoreSession(), isFalse);
      expect(auth.signOutCalls, 1);
      expect(auth.currentUser, isNull);
    });
  }

  test('invalid session during forced refresh also signs out', () async {
    final user = _User()
      ..tokenError = FirebaseAuthException(code: 'user-token-expired');
    final auth = _Auth()..user = user;
    expect(await FirebaseAuthService(auth: auth).restoreSession(), isFalse);
    expect(auth.signOutCalls, 1);
  });

  for (final duringTokenRefresh in [false, true]) {
    test(
      'network failure propagates without clearing saved user (refresh: $duringTokenRefresh)',
      () async {
        final error = FirebaseAuthException(code: 'network-request-failed');
        final user = _User();
        if (duringTokenRefresh) {
          user.tokenError = error;
        } else {
          user.reloadError = error;
        }
        final auth = _Auth()..user = user;
        await expectLater(
          FirebaseAuthService(auth: auth).restoreSession(),
          throwsA(same(error)),
        );
        expect(auth.signOutCalls, 0);
        expect(auth.currentUser, same(user));
      },
    );
  }

  for (final token in <String?>[null, '']) {
    test(
      'missing or empty ID token clears the unusable session ($token)',
      () async {
        final user = _User()..token = token;
        final auth = _Auth()..user = user;
        expect(await FirebaseAuthService(auth: auth).restoreSession(), isFalse);
        expect(auth.signOutCalls, 1);
      },
    );
  }
}
