import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Account creation succeeded, but its optional profile update did not.
/// Never include the raw SDK error, email or nickname in exception strings.
class RegistrationProfileException implements Exception {
  const RegistrationProfileException({required this.userId});
  final String? userId;
  @override
  String toString() => 'RegistrationProfileException(accountCreated: true)';
}

class FirebaseAuthService {
  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  Stream<String?> get accountChanges =>
      _auth.authStateChanges().map((user) => user?.uid).distinct();

  String? get currentUserId => _auth.currentUser?.uid;
  String? get displayName => _auth.currentUser?.displayName;

  /// Write only to the account that opened Settings, never a replacement session.
  Future<void> updateNickname({
    required String expectedUserId,
    required String nickname,
  }) async {
    final name = nickname.trim();
    if (name.isEmpty ||
        name.runes.length > 30 ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(name)) {
      throw const FormatException('Invalid nickname');
    }
    final user = _auth.currentUser;
    if (user == null || user.uid != expectedUserId) {
      throw StateError('Account changed');
    }
    await user.updateDisplayName(name);
    if (_auth.currentUser?.uid != expectedUserId) {
      throw StateError('Account changed');
    }
    // updateDisplayName updates the Firebase SDK's persisted user profile.
    // A failure propagates; no local nickname is written as a false success.
  }

  /// Firebase clears the persisted session as well as the current user.
  Future<void> signOut() => _auth.signOut();

  Future<void> sendPasswordResetEmail({required String email}) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Web remembers this session across reloads on the same browser origin.
  /// Android/iOS persistence is managed by the Firebase SDK itself.
  Future<void> _configurePersistence() async {
    if (kIsWeb) await _auth.setPersistence(Persistence.LOCAL);
  }

  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    await _configurePersistence();
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Wait for Firebase's initial restored state, then check it with the server.
  /// Network errors propagate so startup can offer retry without signing out.
  Future<bool> restoreSession() async {
    await _configurePersistence();
    final user = await _auth.authStateChanges().first;
    if (user == null) return false;

    try {
      await user.reload();
      final refreshedUser = _auth.currentUser;
      if (refreshedUser == null || refreshedUser.uid != user.uid) return false;
      final token = await refreshedUser.getIdToken(true);
      if (currentUserId != user.uid) return false;
      if (token == null || token.isEmpty) {
        await _auth.signOut();
        return false;
      }
      return true;
    } on FirebaseAuthException catch (error) {
      if (currentUserId != user.uid) return false;
      const invalidSessionCodes = {
        'user-disabled',
        'user-not-found',
        'invalid-user-token',
        'user-token-expired',
      };
      if (!invalidSessionCodes.contains(error.code)) rethrow;
      await _auth.signOut();
      return false;
    }
  }

  Future<UserCredential> register({
    required String email,
    required String password,
    String? nickname,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final name = nickname?.trim() ?? '';
    if (name.isNotEmpty) {
      try {
        final user = credential.user;
        if (user == null) throw StateError('Missing created user');
        await user.updateDisplayName(name);
      } catch (_) {
        throw RegistrationProfileException(userId: credential.user?.uid);
      }
    }
    return credential;
  }

  /// Retry only the optional profile write; never create a second account.
  Future<void> retryRegistrationNickname({
    required String? expectedUserId,
    required String nickname,
  }) async {
    final user = _auth.currentUser;
    if (expectedUserId == null || user == null || user.uid != expectedUserId) {
      throw const RegistrationProfileException(userId: null);
    }
    try {
      final name = nickname.trim();
      if (name.isEmpty) throw StateError('Use explicit continue-without-name');
      await user.updateDisplayName(name);
    } catch (_) {
      throw RegistrationProfileException(userId: expectedUserId);
    }
  }
}
