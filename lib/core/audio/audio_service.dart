import 'dart:math';

import 'package:flutter/foundation.dart';

import '../storage/local_storage.dart';
import 'audio_backend.dart';

enum Sfx { clique, inicio, vitoria, derrota }

/// Regras de áudio do jogo: música por cena, rodízio, efeitos, preferências
/// e desbloqueio (navegadores só liberam áudio após um gesto do usuário).
class AudioService extends ChangeNotifier {
  AudioService({
    required AudioBackend backend,
    LocalStorage? storage,
    Random? random,
    Duration limitePlayLoop = const Duration(seconds: 20),
    bool exigeToqueInicial = false,
  })  : _motor = backend,
        _storage = storage,
        _random = random ?? Random(),
        _limite = limitePlayLoop,
        _destravado = !exigeToqueInicial,
        _musicOn = storage?.musicOn ?? true,
        _sfxOn = storage?.sfxOn ?? true;

  factory AudioService.silent() => AudioService(backend: SilentAudioBackend());

  static const String menuTrack =
      'src/audio/musica/cscprod-eternal-surge-275773.mp3';
  static const List<String> matchTracks = [
    'src/audio/musica/lnplusmusic-game-gaming-music-644130.mp3',
    'src/audio/musica/sub_clair-game-music-628077.mp3',
    'src/audio/musica/monume-retro-arcade-game-music-629809.mp3',
  ];
  static const double musicVolume = 0.35;
  static const double sfxVolume = 0.8;

  static String sfxAsset(Sfx s) => 'src/audio/efeitos/${s.name}.wav';

  final AudioBackend _motor;
  final LocalStorage? _storage;
  final Random _random;
  final Duration _limite;

  bool _musicOn;
  bool _sfxOn;
  String? _track; // faixa desejada da cena atual
  String? _lastMatchId; // última partida que ganhou faixa
  int? _lastMatchIndex; // índice dessa faixa no rodízio
  int? _nextIndex; // próximo índice do rodízio (null até o sorteio)
  String? _started; // faixa que o backend carregou (tocando ou pausada)
  bool _backendPausado = false;
  bool _precisaParar = false;
  String? _falhouEm; // faixa cujo playLoop falhou (fica pendente)
  bool _pending = false; // há faixa desejada que ainda não tocou
  bool _paused = false; // aba em segundo plano
  bool _destravado; // false até o primeiro unlock (navegador bloqueia som)
  bool _rodando = false;
  Future<void>? _runner;

  bool get musicOn => _musicOn;
  bool get sfxOn => _sfxOn;
  String? get currentTrack => _track;

  Future<void> setMusicOn(bool value) async {
    if (_musicOn == value) return;
    _musicOn = value;
    notifyListeners();
    if (value) {
      _falhouEm = null;
      await _salvar(() => _storage?.setMusicOn(value));
      await _sincronizar();
    } else {
      _precisaParar = true;
      await _sincronizar();
      await _salvar(() => _storage?.setMusicOn(value));
    }
  }

  Future<void> setSfxOn(bool value) async {
    if (_sfxOn == value) return;
    _sfxOn = value;
    notifyListeners();
    await _salvar(() => _storage?.setSfxOn(value));
  }

  Future<void> playMenuMusic() async {
    if (_track == menuTrack) return;
    _track = menuTrack;
    await _sincronizar();
  }

  Future<void> playMatchMusic(String matchId) async {
    final int i;
    if (matchId == _lastMatchId) {
      i = _lastMatchIndex!;
    } else {
      i = (_nextIndex ?? _random.nextInt(matchTracks.length)) %
          matchTracks.length;
      _nextIndex = (i + 1) % matchTracks.length;
      _lastMatchId = matchId;
      _lastMatchIndex = i;
    }
    if (_track == matchTracks[i]) return;
    _track = matchTracks[i];
    await _sincronizar();
  }

  Future<void> stopMusic() async {
    _track = null;
    _precisaParar = true;
    await _sincronizar();
  }

  Future<void> playSfx(Sfx sfx) async {
    if (!_sfxOn) return;
    await _seguro(() => _motor.playSfx(sfxAsset(sfx), volume: sfxVolume));
  }

  /// Chamado após um gesto do usuário: toca a música que ficou pendente.
  ///
  /// Tudo até o `playLoop` roda de forma síncrona, ainda dentro do toque
  /// (o iPhone só libera o som que nasce no próprio gesto): não pôr `await`
  /// antes de [AudioBackend.desbloquear] nem antes de [_sincronizar].
  Future<void> unlock() async {
    try {
      _motor.desbloquear();
    } catch (_) {}
    if (!_destravado) {
      _destravado = true;
      _falhouEm = null;
      await _sincronizar();
      return;
    }
    if (_rodando) return _runner;
    if (!_pending) return;
    _falhouEm = null;
    await _sincronizar();
  }

  Future<void> pauseForBackground() async {
    _paused = true;
    await _sincronizar();
  }

  Future<void> resumeFromBackground() async {
    if (!_paused) return;
    _paused = false;
    _falhouEm = null;
    await _sincronizar();
  }

  /// Leva o que está audível ao estado desejado (faixa, ligado, pausado).
  /// Só um laço roda por vez, então as chamadas ao backend nunca se cruzam
  /// e uma chamada antiga não sobrescreve uma mais nova.
  Future<void> _sincronizar() {
    if (_rodando) return _runner!;
    final f = _executar();
    if (_rodando) _runner = f;
    return f;
  }

  Future<void> _executar() async {
    _rodando = true;
    try {
      while (true) {
        final acao = _proximaAcao();
        if (acao == null) break;
        await acao;
      }
    } finally {
      _rodando = false;
      _runner = null;
    }
  }

  Future<void>? _proximaAcao() {
    final track = _track;
    if (!_musicOn || track == null) {
      _pending = false;
      if (_started == null && !_precisaParar) return null;
      _precisaParar = false;
      _started = null;
      _backendPausado = false;
      return _seguro(_motor.stopMusic);
    }
    if (_paused) {
      // Aba escondida: nunca inicia faixa; pausa o que estiver audível.
      _pending = _started != track;
      if (_started == null || _backendPausado) return null;
      _backendPausado = true;
      return _seguro(_motor.pauseMusic);
    }
    if (_started != track) {
      if (!_destravado || _falhouEm == track) {
        _pending = true;
        return null;
      }
      return _tocar(track);
    }
    _pending = false;
    if (_backendPausado) {
      _backendPausado = false;
      return _seguro(_motor.resumeMusic);
    }
    return null;
  }

  Future<void> _tocar(String track) async {
    try {
      await _motor
          .playLoop(track, volume: musicVolume)
          .timeout(_limite);
      _started = track;
      _backendPausado = false;
      _falhouEm = null;
    } catch (_) {
      _falhouEm = track;
    }
  }

  Future<void> _salvar(Future<void>? Function() acao) async {
    try {
      await acao();
    } catch (_) {}
  }

  Future<void> _seguro(Future<void> Function() acao) async {
    try {
      await acao();
    } catch (_) {}
  }
}
