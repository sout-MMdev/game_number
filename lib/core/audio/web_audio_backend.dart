import 'dart:async';

import 'audio_backend.dart';
import 'porta_de_audio.dart';

/// Motor de som da web: um contexto de áudio liberado no toque, efeitos
/// decodificados na memória e um único elemento para a música.
///
/// Regras (o navegador fica atrás da [PortaDeAudio]):
/// - [desbloquear] destrava a porta a cada toque e, na primeira vez em que
///   ela fica destravada, já carrega os [efeitos];
/// - efeito com a porta travada é ignorado, e falha de efeito nunca escapa;
/// - erro da música sobe: o [AudioService] deixa a faixa pendente e tenta de
///   novo no próximo toque.
class WebAudioBackend implements AudioBackend {
  WebAudioBackend(this._porta, {this.efeitos = const []});

  final PortaDeAudio _porta;

  /// Assets dos efeitos, carregados já no primeiro toque.
  final List<String> efeitos;
  final Map<String, Future<Object>> _cache = {};
  bool _efeitosPedidos = false;

  @override
  void desbloquear() {
    try {
      _porta.destravar();
      if (_efeitosPedidos || !_porta.destravada) return;
      _efeitosPedidos = true;
      for (final asset in efeitos) {
        unawaited(_efeito(asset));
      }
    } catch (_) {}
  }

  /// Efeito carregado (ou em carga). Falha tira a entrada do cache para a
  /// próxima tentativa baixar de novo; o erro fica tratado aqui mesmo, então
  /// a carga antecipada sem ninguém esperando não vira erro solto.
  Future<Object> _efeito(String asset) {
    final pronto = _cache[asset];
    if (pronto != null) return pronto;
    final carga = _carregar(asset);
    _cache[asset] = carga;
    carga.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_cache[asset], carga)) _cache.remove(asset);
      },
    );
    return carga;
  }

  // `async` para que até um erro síncrono da porta vire Future com erro.
  Future<Object> _carregar(String asset) async =>
      _porta.carregarEfeito(_porta.urlDoAsset(asset));

  @override
  Future<void> playSfx(String asset, {required double volume}) async {
    try {
      if (!_porta.destravada) return;
      final efeito = await _efeito(asset);
      _porta.tocarEfeito(efeito, volume: volume);
    } catch (_) {}
  }

  // Sem `await` antes de tocarMusica: no toque, o play() nasce no gesto.
  @override
  Future<void> playLoop(String asset, {required double volume}) async {
    await _porta.tocarMusica(_porta.urlDoAsset(asset), volume: volume);
  }

  @override
  Future<void> stopMusic() async => _porta.pararMusica();

  @override
  Future<void> pauseMusic() async => _porta.pausarMusica();

  @override
  Future<void> resumeMusic() async {
    await _porta.retomarMusica();
  }
}
