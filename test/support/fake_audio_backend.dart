import 'package:guess_the_number/core/audio/audio_backend.dart';

/// Backend falso: registra as chamadas e pode ser configurado para lançar.
class FakeAudioBackend implements AudioBackend {
  final List<String> calls = [];
  bool falhaNoPlayLoop = false;
  bool falhaNoPlaySfx = false;
  bool falhaNosDemais = false;

  void _demais() {
    if (falhaNosDemais) throw StateError('falha simulada');
  }

  @override
  Future<void> playLoop(String asset, {required double volume}) async {
    if (falhaNoPlayLoop) throw StateError('falha simulada');
    calls.add('loop:$asset@$volume');
  }

  @override
  Future<void> stopMusic() async {
    _demais();
    calls.add('stop');
  }

  @override
  Future<void> pauseMusic() async {
    _demais();
    calls.add('pause');
  }

  @override
  Future<void> resumeMusic() async {
    _demais();
    calls.add('resume');
  }

  @override
  Future<void> playSfx(String asset, {required double volume}) async {
    if (falhaNoPlaySfx) throw StateError('falha simulada');
    calls.add('sfx:$asset@$volume');
  }
}
