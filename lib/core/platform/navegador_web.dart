import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'navegador.dart';

/// Evento `beforeinstallprompt` guardado por `web/index.html`.
extension type _EventoDeInstalacao._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
  external JSPromise<JSObject> get userChoice;
}

/// [Navegador] sobre o navegador de verdade. Nada aqui pode lançar erro.
class NavegadorWeb implements Navegador {
  final StreamController<void> _mudancas = StreamController<void>.broadcast();
  bool _ouvindo = false;

  /// `web/index.html` dispara 'gtn-instalacao' quando a oferta muda.
  @override
  Stream<void> get mudancas {
    if (!_ouvindo) {
      _ouvindo = true;
      _tentar(() {
        web.window.addEventListener(
          'gtn-instalacao',
          ((web.Event _) => _mudancas.add(null)).toJS,
        );
      }, null);
    }
    return _mudancas.stream;
  }

  String get _agente => _tentar(() => web.window.navigator.userAgent, '');

  @override
  bool get iPhone => _tentar(() {
    if (RegExp('iPhone|iPad|iPod').hasMatch(_agente)) return true;
    // iPad novo se apresenta como Mac, mas tem tela de toque.
    return _agente.contains('Macintosh') &&
        web.window.navigator.maxTouchPoints > 1;
  }, false);

  @override
  bool get android => _agente.contains('Android');

  @override
  bool get celular => iPhone || android;

  @override
  bool get instalado => _tentar(() {
    if (web.window.matchMedia('(display-mode: standalone)').matches) {
      return true;
    }
    final standalone = (web.window.navigator as JSObject)['standalone'];
    return standalone.isA<JSBoolean>() && (standalone as JSBoolean).toDart;
  }, false);

  @override
  String get host => _tentar(() => web.window.location.hostname, '');

  _EventoDeInstalacao? get _evento => _tentar(() {
    final valor = web.window['gtnInstallPrompt'];
    return valor.isA<JSObject>() ? valor as _EventoDeInstalacao : null;
  }, null);

  @override
  bool get podePedirInstalacao => _evento != null;

  @override
  Future<bool> pedirInstalacao() async {
    try {
      final evento = _evento;
      if (evento == null) return false;
      await evento.prompt().toDart;
      final escolha = await evento.userChoice.toDart;
      final resultado = escolha['outcome'];
      return resultado.isA<JSString>() &&
          (resultado as JSString).toDart == 'accepted';
    } catch (_) {
      return false;
    } finally {
      // O evento só vale uma vez; se prompt() falhar, não deixa a oferta
      // pendurada para sempre.
      _tentar(() => (web.window as JSObject)['gtnInstallPrompt'] = null, null);
    }
  }
}

T _tentar<T>(T Function() ler, T padrao) {
  try {
    return ler();
  } catch (_) {
    return padrao;
  }
}

Navegador navegadorDoSistema() => NavegadorWeb();
