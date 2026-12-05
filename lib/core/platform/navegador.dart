export 'navegador_stub.dart' if (dart.library.js_interop) 'navegador_web.dart';

/// O que o app precisa saber do navegador onde roda (só faz sentido na web).
abstract class Navegador {
  bool get celular;
  bool get iPhone;
  bool get android;

  /// Aberto pelo ícone da tela inicial (modo "app"), não numa aba.
  bool get instalado;

  /// Endereço (hostname) da página.
  String get host;

  /// O navegador já ofereceu a instalação (Android/Chrome).
  bool get podePedirInstalacao;

  /// Abre o aviso de instalação do navegador; true se a pessoa aceitou.
  Future<bool> pedirInstalacao();
}

/// [Navegador] de valores fixos: padrão da VM e dublê de testes.
class NavegadorFixo implements Navegador {
  @override
  final bool celular;
  @override
  final bool iPhone;
  @override
  final bool android;
  @override
  final bool instalado;
  @override
  final String host;
  @override
  final bool podePedirInstalacao;

  /// O que [pedirInstalacao] devolve.
  final bool aceitarInstalacao;

  /// Quantas vezes [pedirInstalacao] foi chamado.
  int pedidosDeInstalacao = 0;

  NavegadorFixo({
    this.celular = false,
    this.iPhone = false,
    this.android = false,
    this.instalado = false,
    this.host = '',
    this.podePedirInstalacao = false,
    this.aceitarInstalacao = false,
  });

  @override
  Future<bool> pedirInstalacao() async {
    pedidosDeInstalacao++;
    return aceitarInstalacao;
  }
}
