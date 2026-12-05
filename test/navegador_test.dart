import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/platform/navegador.dart';

void main() {
  test('NavegadorFixo padrão: nada verdadeiro e sem instalação', () async {
    final n = NavegadorFixo();
    expect(n.celular, isFalse);
    expect(n.iPhone, isFalse);
    expect(n.android, isFalse);
    expect(n.instalado, isFalse);
    expect(n.host, '');
    expect(n.podePedirInstalacao, isFalse);
    expect(await n.pedirInstalacao(), isFalse);
    expect(n.pedidosDeInstalacao, 1);
  });

  test('navegadorDoSistema na VM devolve um navegador fixo', () {
    final n = navegadorDoSistema();
    expect(n.celular, isFalse);
    expect(n.host, '');
  });
}
