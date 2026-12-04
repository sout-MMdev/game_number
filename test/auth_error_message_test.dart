import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/auth/auth_service.dart';

void main() {
  const generic = 'Não foi possível entrar agora. Tente de novo.';
  const google = 'Entrar com Google ainda não funciona neste endereço. Use e-mail e senha.';

  test('credencial errada vira E-mail ou senha incorretos.', () {
    for (final c in [
      'wrong-password',
      'user-not-found',
      'invalid-credential',
      'invalid-login-credentials',
    ]) {
      expect(authErrorMessage(c), 'E-mail ou senha incorretos.', reason: c);
    }
  });

  test('fechar a janela do Google não gera mensagem', () {
    expect(authErrorMessage('popup-closed-by-user'), isNull);
    expect(authErrorMessage('cancelled-popup-request'), isNull);
  });

  test('domínio não autorizado explica que o Google não funciona neste endereço',
      () {
    expect(authErrorMessage('unauthorized-domain'), google);
    expect(authErrorMessage('operation-not-supported-in-this-environment'),
        google);
  });

  test('código desconhecido usa a mensagem genérica', () {
    expect(authErrorMessage('qualquer-coisa'), generic);
  });

  test('demais códigos', () {
    expect(authErrorMessage('invalid-email'), 'E-mail inválido.');
    expect(authErrorMessage('email-already-in-use'),
        'Já existe uma conta com esse e-mail.');
    expect(authErrorMessage('weak-password'),
        'A senha precisa ter pelo menos 6 caracteres.');
    expect(authErrorMessage('too-many-requests'),
        'Muitas tentativas. Espere um pouco e tente de novo.');
    expect(authErrorMessage('network-request-failed'),
        'Sem internet. Confira a conexão e tente de novo.');
    expect(authErrorMessage('popup-blocked'),
        'O navegador bloqueou a janela do Google. Libere pop-ups para este site.');
    expect(authErrorMessage('user-disabled'), 'Esta conta foi desativada.');
  });
}
