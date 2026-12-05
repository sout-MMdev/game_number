import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'porta_de_audio.dart';

/// Efeito decodificado (embrulhado para não depender de cast de tipo JS).
class _Efeito {
  _Efeito(this.buffer);
  final web.AudioBuffer buffer;
}

/// [PortaDeAudio] sobre o Web Audio do navegador.
///
/// No iPhone, o Safari só libera o som que nasce dentro de um toque. Por isso:
/// - um único contexto, criado e retomado no próprio toque ([destravar]);
/// - efeitos tocados por esse contexto (depois de liberado, não precisam de
///   gesto);
/// - um único elemento de música, reaproveitado em todas as faixas (só o
///   `src` muda) e ligado ao contexto, porque o `volume` do elemento não
///   funciona no iPhone.
///
/// Regra de ouro: nada de `await` antes de chamar `resume()` e `play()`.
class PortaDeAudioWeb implements PortaDeAudio {
  web.AudioContext? _ctx;
  web.HTMLAudioElement? _el;
  web.GainNode? _ganhoDaMusica;
  String? _url;
  bool _sessaoAjustada = false;

  @override
  bool get destravada => _ctx != null;

  /// Tudo síncrono e sem lançar: roda dentro do toque.
  @override
  void destravar() {
    _ajustarSessao();
    try {
      final ctx = _contexto();
      _retomar(ctx);
      // Buffer mudo de 1 amostra: termina de liberar o contexto no iOS.
      final mudo = ctx.createBufferSource()
        ..buffer = ctx.createBuffer(1, 1, 22050);
      mudo.connect(ctx.destination);
      mudo.start();
    } catch (_) {}
  }

  /// Sessão "ambient" (Safari): respeita o modo silencioso e não corta a
  /// música de outro app. Propriedade fora do padrão, lida por nome.
  void _ajustarSessao() {
    if (_sessaoAjustada) return;
    _sessaoAjustada = true;
    try {
      final sessao = (web.window.navigator as JSObject)['audioSession'];
      if (sessao.isA<JSObject>()) {
        (sessao as JSObject)['type'] = 'ambient'.toJS;
      }
    } catch (_) {}
  }

  web.AudioContext _contexto() => _ctx ??= web.AudioContext();

  /// Pede para retomar sem esperar; a recusa é ignorada (o próximo toque
  /// tenta de novo).
  void _retomar(web.AudioContext ctx) {
    if (ctx.state == 'running') return;
    ctx.resume().toDart.ignore();
  }

  /// O elemento de música, criado e ligado ao contexto uma vez só.
  web.HTMLAudioElement _elemento(web.AudioContext ctx) {
    final existente = _el;
    if (existente != null) return existente;
    final el = web.HTMLAudioElement()
      ..crossOrigin = 'anonymous'
      ..preload = 'auto'
      ..loop = true;
    final ganho = ctx.createGain();
    ctx.createMediaElementSource(el).connect(ganho);
    ganho.connect(ctx.destination);
    _el = el;
    _ganhoDaMusica = ganho;
    return el;
  }

  @override
  Future<void> tocarMusica(String url, {required double volume}) async {
    final ctx = _contexto();
    final el = _elemento(ctx);
    _ganhoDaMusica!.gain.value = volume;
    // Depois de um erro de carga o elemento só volta a tocar com src novo.
    if (url != _url || el.error != null) {
      el.src = url;
      _url = url;
      el.currentTime = 0;
    }
    _retomar(ctx);
    // play() chamado agora (dentro do toque); só depois espera a promessa.
    final tocando = el.play();
    await tocando.toDart;
  }

  @override
  void pausarMusica() => _el?.pause();

  @override
  void pararMusica() {
    final el = _el;
    if (el == null) return;
    el.pause();
    el.currentTime = 0;
  }

  @override
  Future<void> retomarMusica() async {
    final el = _el;
    if (el == null) return;
    final ctx = _ctx;
    if (ctx != null) _retomar(ctx);
    final tocando = el.play();
    await tocando.toDart;
  }

  @override
  Future<Object> carregarEfeito(String url) async {
    final ctx = _ctx;
    if (ctx == null) throw StateError('contexto de áudio ainda não existe');
    final resposta = await web.window.fetch(url.toJS).toDart;
    if (!resposta.ok) {
      throw StateError('efeito $url: HTTP ${resposta.status}');
    }
    final bytes = await resposta.arrayBuffer().toDart;
    final buffer = await ctx.decodeAudioData(bytes).toDart;
    return _Efeito(buffer);
  }

  @override
  void tocarEfeito(Object efeito, {required double volume}) {
    final ctx = _ctx;
    if (ctx == null || efeito is! _Efeito) return;
    final fonte = ctx.createBufferSource()..buffer = efeito.buffer;
    final ganho = ctx.createGain()..gain.value = volume;
    fonte.connect(ganho);
    ganho.connect(ctx.destination);
    fonte.start();
  }

  @override
  String urlDoAsset(String asset) => ui_web.assetManager.getAssetUrl(asset);
}
