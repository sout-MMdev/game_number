import 'package:audioplayers/audioplayers.dart';

import 'audio_backend.dart';

/// Backend real com o pacote audioplayers. Sem lógica: só repassa as chamadas
/// (usa canais de plataforma, então não roda em teste de unidade).
class AudioplayersBackend implements AudioBackend {
  AudioplayersBackend() {
    // Os assets ficam em `src/`, não em `assets/`: prefixo vazio.
    _music.audioCache = AudioCache(prefix: '');
    _music.setReleaseMode(ReleaseMode.loop);
  }

  final AudioPlayer _music = AudioPlayer();
  final Map<String, AudioPlayer> _sfx = {};

  AudioPlayer _sfxPlayer(String asset) {
    return _sfx.putIfAbsent(asset, () {
      final p = AudioPlayer();
      p.audioCache = AudioCache(prefix: '');
      return p;
    });
  }

  @override
  Future<void> playLoop(String asset, {required double volume}) async {
    await _music.setReleaseMode(ReleaseMode.loop);
    await _music.setVolume(volume);
    await _music.play(AssetSource(asset));
  }

  @override
  Future<void> stopMusic() => _music.stop();

  @override
  Future<void> pauseMusic() => _music.pause();

  @override
  Future<void> resumeMusic() => _music.resume();

  @override
  Future<void> playSfx(String asset, {required double volume}) async {
    final p = _sfxPlayer(asset);
    await p.setVolume(volume);
    await p.play(AssetSource(asset));
  }
}
