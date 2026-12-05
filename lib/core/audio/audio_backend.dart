/// Contrato mínimo do player de áudio; o [AudioService] concentra as regras.
abstract class AudioBackend {
  /// Chamado de forma síncrona dentro do toque do usuário: libera o som do
  /// navegador (no iPhone, só o que nasce no próprio gesto é liberado).
  void desbloquear();
  Future<void> playLoop(String asset, {required double volume});
  Future<void> stopMusic();
  Future<void> pauseMusic();
  Future<void> resumeMusic();
  Future<void> playSfx(String asset, {required double volume});
}

/// Backend que não faz nada (testes e plataformas sem áudio).
class SilentAudioBackend implements AudioBackend {
  @override
  void desbloquear() {}
  @override
  Future<void> playLoop(String asset, {required double volume}) async {}
  @override
  Future<void> stopMusic() async {}
  @override
  Future<void> pauseMusic() async {}
  @override
  Future<void> resumeMusic() async {}
  @override
  Future<void> playSfx(String asset, {required double volume}) async {}
}
