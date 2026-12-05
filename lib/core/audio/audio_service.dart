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
  })  : _motor = backend,
        _storage = storage,
        _random = random ?? Random(),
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

  bool _musicOn;
  bool _sfxOn;
  String? _track; // faixa desejada da cena atual
  String? _lastMatchId; // última partida que ganhou faixa
  int? _lastMatchIndex; // índice dessa faixa no rodízio
  int? _nextIndex; // próximo índice do rodízio (null até o sorteio)
  String? _started; // faixa que o backend já começou (tocando ou pausada)
  bool _pending = false; // há faixa desejada que ainda não tocou
  bool _paused = false; // aba em segundo plano
  int _gen = 0; // muda a cada comando que invalida playLoops em andamento
  int _inFlight = 0; // playLoops ainda não concluídos

  bool get musicOn => _musicOn;
  bool get sfxOn => _sfxOn;
  String? get currentTrack => _track;

  Future<void> setMusicOn(bool value) async {
    if (_musicOn == value) return;
    _musicOn = value;
    _gen++;
    notifyListeners();
    if (value) {
      await _salvar(() => _storage?.setMusicOn(value));
      await _tocarDesejada();
    } else {
      _started = null;
      await _seguro(_motor.stopMusic);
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
    await _tocarDesejada();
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
    await _tocarDesejada();
  }

  Future<void> stopMusic() async {
    _track = null;
    _pending = false;
    _started = null;
    _gen++;
    await _seguro(_motor.stopMusic);
  }

  Future<void> playSfx(Sfx sfx) async {
    if (!_sfxOn) return;
    await _seguro(() => _motor.playSfx(sfxAsset(sfx), volume: sfxVolume));
  }

  /// Chamado após um gesto do usuário: toca a música que ficou pendente.
  Future<void> unlock() async {
    if (_pending && _inFlight == 0) await _tocarDesejada();
  }

  Future<void> pauseForBackground() async {
    _paused = true;
    _gen++;
    if (!_musicOn || _track == null || _started != _track) return;
    await _seguro(_motor.pauseMusic);
  }

  Future<void> resumeFromBackground() async {
    if (!_paused) return;
    _paused = false;
    _gen++;
    if (!_musicOn || _track == null || _inFlight > 0) return;
    if (_started == _track) {
      await _seguro(_motor.resumeMusic);
    } else {
      await _tocarDesejada();
    }
  }

  Future<void> _tocarDesejada() async {
    final track = _track;
    if (track == null) return;
    if (!_musicOn) {
      _pending = false;
      return;
    }
    if (_paused) {
      // Aba escondida: só lembra; resumeFromBackground toca ao voltar.
      _pending = _started != track;
      return;
    }
    final gen = ++_gen;
    _inFlight++;
    var ok = true;
    try {
      await _motor.playLoop(track, volume: musicVolume);
    } catch (_) {
      ok = false;
    }
    _inFlight--;
    if (ok) _started = track;
    if (gen == _gen) {
      _pending = !ok;
      return;
    }
    // Chamada antiga: um comando mais novo já mudou o estado desejado.
    if (ok) {
      if (!_musicOn || _track == null) {
        _started = null;
        await _seguro(_motor.stopMusic);
      } else if (_paused) {
        await _seguro(_motor.pauseMusic);
      }
    } else if (_inFlight == 0 && _musicOn && _track != null) {
      _pending = _started != _track;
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
