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
  String? _matchId;
  int? _nextIndex; // próximo índice do rodízio (null até o sorteio)
  bool _pending = false; // há faixa desejada que ainda não tocou
  bool _paused = false;

  bool get musicOn => _musicOn;
  bool get sfxOn => _sfxOn;
  String? get currentTrack => _track;

  Future<void> setMusicOn(bool value) async {
    if (_musicOn == value) return;
    _musicOn = value;
    notifyListeners();
    try {
      await _storage?.setMusicOn(value);
    } catch (_) {}
    if (value) {
      await _tocarDesejada();
    } else {
      _paused = false;
      await _seguro(_motor.stopMusic);
    }
  }

  Future<void> setSfxOn(bool value) async {
    if (_sfxOn == value) return;
    _sfxOn = value;
    notifyListeners();
    try {
      await _storage?.setSfxOn(value);
    } catch (_) {}
  }

  Future<void> playMenuMusic() async {
    if (_track == menuTrack && _matchId == null) return;
    _matchId = null;
    _track = menuTrack;
    await _tocarDesejada();
  }

  Future<void> playMatchMusic(String matchId) async {
    if (_matchId == matchId) return;
    _matchId = matchId;
    final i = (_nextIndex ?? _random.nextInt(matchTracks.length)) %
        matchTracks.length;
    _nextIndex = (i + 1) % matchTracks.length;
    _track = matchTracks[i];
    await _tocarDesejada();
  }

  Future<void> stopMusic() async {
    _track = null;
    _matchId = null;
    _pending = false;
    await _seguro(_motor.stopMusic);
  }

  Future<void> playSfx(Sfx sfx) async {
    if (!_sfxOn) return;
    await _seguro(() => _motor.playSfx(sfxAsset(sfx), volume: sfxVolume));
  }

  /// Chamado após um gesto do usuário: toca a música que ficou pendente.
  Future<void> unlock() async {
    if (_pending) await _tocarDesejada();
  }

  Future<void> pauseForBackground() async {
    _paused = true;
    if (!_musicOn || _track == null || _pending) return;
    await _seguro(_motor.pauseMusic);
  }

  Future<void> resumeFromBackground() async {
    if (!_paused) return;
    _paused = false;
    if (!_musicOn || _track == null || _pending) return;
    await _seguro(_motor.resumeMusic);
  }

  Future<void> _tocarDesejada() async {
    final track = _track;
    if (track == null) return;
    if (!_musicOn) {
      _pending = false;
      return;
    }
    _paused = false;
    try {
      await _motor.playLoop(track, volume: musicVolume);
      _pending = false;
    } catch (_) {
      _pending = true;
    }
  }

  Future<void> _seguro(Future<void> Function() acao) async {
    try {
      await acao();
    } catch (_) {}
  }
}
