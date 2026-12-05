import 'package:audioplayers/audioplayers.dart';

import 'audio_backend.dart';

/// Backend real com o pacote audioplayers. Sem lógica: só repassa as chamadas
/// (usa canais de plataforma, então não roda em teste de unidade).
class AudioplayersBackend implements AudioBackend {
  AudioplayersBackend() {
    // Os assets ficam em `src/`, não em `assets/`: prefixo vazio.
    _music.audioCache = AudioCache(prefix: '');
    // Ninguém usa a posição: sem isto o atualizador agenda um quadro por
    // vsync enquanto a música toca (o app nunca ficaria ocioso).
    _music.positionUpdater = null;
  }

  final AudioPlayer _music = AudioPlayer();
  final Map<String, AudioPlayer> _sfx = {};

  AudioPlayer _sfxPlayer(String asset) {
    return _sfx.putIfAbsent(asset, () {
      final p = AudioPlayer();
      p.audioCache = AudioCache(prefix: '');
      p.positionUpdater = null;
      // Efeitos misturam com a música: o foco padrão (gain) faria cada efeito
      // pausar a música para sempre no Android.
      _misturar(p);
      return p;
    });
  }

  /// Não pode lançar (nem de forma assíncrona): falha aqui só perde a mistura.
  void _misturar(AudioPlayer p) {
    try {
      p
          .setAudioContext(
            AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
                .build(),
          )
          .catchError((Object _) {});
    } catch (_) {}
  }

  /// Fora da web (Android/iOS nativos) não há trava de gesto: nada a fazer.
  @override
  void desbloquear() {}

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
