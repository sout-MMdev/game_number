import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/auth/auth_domain.dart';

void main() {
  const base = FirebaseOptions(
    apiKey: 'k',
    appId: 'a',
    messagingSenderId: 's',
    projectId: 'p',
    authDomain: 'p.firebaseapp.com',
  );

  test('no site publicado usa o domínio do próprio site', () {
    final o = opcoesParaOSite(base, host: 'guess-the-number.web.app');
    expect(o.authDomain, 'guess-the-number.web.app');
    expect(o.apiKey, base.apiKey);
    expect(o.appId, base.appId);
    expect(o.projectId, base.projectId);
    expect(o.messagingSenderId, base.messagingSenderId);
  });

  for (final host in ['localhost', 'x.firebaseapp.com', '']) {
    test('host "$host" mantém o authDomain da base', () {
      expect(opcoesParaOSite(base, host: host).authDomain, base.authDomain);
    });
  }
}
