import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/auth/auth_service.dart';
import 'package:guess_the_number/core/auth/firebase_auth_service.dart';

class _AuthFalso implements FirebaseAuth {
  final List<String> chamadas = [];
  Object? erroDoRedirect;
  bool redirectTravado = false;

  @override
  Future<void> setLanguageCode(String? languageCode) async {}

  @override
  Future<UserCredential> signInWithPopup(AuthProvider provider) async {
    chamadas.add('signInWithPopup');
    return _semResultado;
  }

  @override
  Future<void> signInWithRedirect(AuthProvider provider) async {
    chamadas.add('signInWithRedirect');
  }

  @override
  Future<UserCredential> getRedirectResult() async {
    chamadas.add('getRedirectResult');
    if (redirectTravado) return Completer<UserCredential>().future;
    final erro = erroDoRedirect;
    if (erro != null) throw erro;
    return _semResultado;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Never get _semResultado => throw UnimplementedError();

void main() {
  test('redirecionamento no celular: usa signInWithRedirect', () async {
    final auth = _AuthFalso();
    final s = FirebaseAuthService(
      auth: auth,
      usarRedirecionamento: true,
      web: true,
    );
    await s.signInWithGoogle();
    expect(auth.chamadas, ['signInWithRedirect']);
  });

  test('sem redirecionamento: usa signInWithPopup', () async {
    final auth = _AuthFalso();
    final s = FirebaseAuthService(auth: auth, web: true);
    try {
      await s.signInWithGoogle();
    } on UnimplementedError {
      // o dublê não devolve credencial
    }
    expect(auth.chamadas, ['signInWithPopup']);
  });

  test('fora da web lança AuthFailure', () {
    final s = FirebaseAuthService(auth: _AuthFalso(), web: false);
    expect(() => s.signInWithGoogle(), throwsA(isA<AuthFailure>()));
  });

  test(
    'init guarda o erro do redirecionamento e takeRedirectError limpa',
    () async {
      final auth = _AuthFalso()
        ..erroDoRedirect = FirebaseAuthException(
          code: 'account-exists-with-different-credential',
        );
      final s = FirebaseAuthService(auth: auth, web: true);
      await s.init();
      expect(
        s.takeRedirectError(),
        authErrorMessage('account-exists-with-different-credential'),
      );
      expect(s.takeRedirectError(), isNull);
    },
  );

  test('init sem erro no redirecionamento: nada a mostrar', () async {
    final auth = _AuthFalso();
    final s = FirebaseAuthService(auth: auth, web: true);
    // getRedirectResult do dublê lança UnimplementedError (ignorado).
    await s.init();
    expect(auth.chamadas, contains('getRedirectResult'));
    expect(s.takeRedirectError(), isNull);
  });

  test('fora da web, init não chama getRedirectResult', () async {
    final auth = _AuthFalso();
    final s = FirebaseAuthService(auth: auth, web: false);
    await s.init();
    expect(auth.chamadas, isNot(contains('getRedirectResult')));
  });

  for (final codigo in ['redirect-cancelled-by-user', 'user-cancelled']) {
    test('cancelar o Google ($codigo) no redirecionamento é silencioso', () async {
      final auth = _AuthFalso()
        ..erroDoRedirect = FirebaseAuthException(code: codigo);
      final s = FirebaseAuthService(auth: auth, web: true);
      await s.init();
      expect(s.takeRedirectError(), isNull);
    });
  }

  test('getRedirectResult que nunca responde: init termina no prazo', () async {
    final auth = _AuthFalso()..redirectTravado = true;
    final s = FirebaseAuthService(
      auth: auth,
      web: true,
      prazoDoRedirecionamento: const Duration(milliseconds: 50),
    );
    await s.init();
    expect(s.takeRedirectError(), isNull);
  });
}
