import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'auth_service.dart';

/// [AuthService] sobre o Firebase Auth.
/// Com `--dart-define=USE_AUTH_EMULATOR=true` usa o emulador em localhost:9099.
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth;

  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  /// Configura idioma e emulador; aguardar antes de usar o serviço.
  Future<void> init() async {
    await _auth.setLanguageCode('pt-BR');
    if (const bool.fromEnvironment('USE_AUTH_EMULATOR')) {
      await _auth.useAuthEmulator('localhost', 9099);
    }
  }

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : AuthUser(uid: user.uid, email: user.email);
  }

  @override
  Future<void> ready() => _auth.authStateChanges().first;

  @override
  Future<String> idToken({bool forceRefresh = false}) async {
    final token = await _auth.currentUser?.getIdToken(forceRefresh);
    if (token == null) throw const AuthFailure('Faça login para continuar.');
    return token;
  }

  @override
  Future<void> signInWithEmail(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  @override
  Future<void> createAccount(String email, String password) => _guard(
    () => _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'invalid-email') return;
      throw AuthFailure(authErrorMessage(e.code));
    }
  }

  @override
  Future<void> signInWithGoogle() {
    if (!kIsWeb) {
      throw const AuthFailure(
        'Entrar com Google ainda não está disponível neste aparelho.',
      );
    }
    return _guard(() => _auth.signInWithPopup(GoogleAuthProvider()));
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<void> _guard(Future<Object?> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(authErrorMessage(e.code));
    }
  }
}
