import 'audio_backend.dart';
import 'audio_service.dart';
import 'porta_de_audio_web.dart';
import 'web_audio_backend.dart';

/// Na web, o motor próprio (liberado no toque, para o iPhone), com todos os
/// efeitos do jogo carregados no primeiro toque.
AudioBackend criarBackendDeAudio() => WebAudioBackend(
  PortaDeAudioWeb(),
  efeitos: Sfx.values.map(AudioService.sfxAsset).toList(),
);
