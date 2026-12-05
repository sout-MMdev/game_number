import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'auth_service.dart';

/// [AuthService] sobre o Firebase Auth.
/// Com `--dart-define=USE_AUTH_EMULATOR=true` usa o emulador em localhost:9099.
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth;

  /// Entra com o Google saindo da página (redirecionamento) em vez de abrir
  /// uma janela: é o que funciona no navegador do celular.
  final bool usarRedirecionamento;

  /// Roda no navegador (padrão: [kIsWeb]); fora dele o Google não está
  /// disponível.
  final bool web;

  /// Tempo máximo esperando o resultado do redirecionamento no início.
  final Duration prazoDoRedirecionamento;
  String? _redirectError;

  FirebaseAuthService({
    FirebaseAuth? auth,
    this.usarRedirecionamento = false,
    this.web = kIsWeb,
    this.prazoDoRedirecionamento = const Duration(seconds: 15),
  }) : _auth = auth ?? FirebaseAuth.instance;

  /// Configura idioma e emulador; aguardar antes de usar o serviço.
  Future<void> init() async {
    await _auth.setLanguageCode('pt-BR');
    if (const bool.fromEnvironment('USE_AUTH_EMULATOR')) {
      await _auth.useAuthEmulator('localhost', 9099);
    }
    if (web) {
      // Ao voltar do Google (redirecionamento) o resultado só chega aqui.
      try {
        await _auth.getRedirectResult().timeout(prazoDoRedirecionamento);
      } on FirebaseAuthException catch (e) {
        _redirectError = authErrorMessage(e.code);
      } catch (_) {
        // Sem resultado de redirecionamento: nada a mostrar.
      }
    }
  }

  @override
  String? takeRedirectError() {
    final erro = _redirectError;
    _redirectError = null;
    return erro;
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
    if (!web) {
      throw const AuthFailure(
        'Entrar com Google ainda não está disponível neste aparelho.',
      );
    }
    return _guard(
      () => usarRedirecionamento
          ? _auth.signInWithRedirect(GoogleAuthProvider())
          : _auth.signInWithPopup(GoogleAuthProvider()),
    );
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
