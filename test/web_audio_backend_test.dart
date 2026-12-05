import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/audio/porta_de_audio.dart';
import 'package:guess_the_number/core/audio/web_audio_backend.dart';

/// Porta falsa: registra o que o motor pediu ao navegador.
class _PortaFalsa implements PortaDeAudio {
  final List<String> chamadas = [];
  final List<String> carregados = [];
  final List<String> tocados = [];
  int destravamentos = 0;
  bool falharDestravar = false;
  bool falharCarga = false;
  Object? erroNaMusica;
  bool _destravada = false;

  @override
  void destravar() {
    destravamentos++;
    if (falharDestravar) throw StateError('falha simulada');
    _destravada = true;
  }

  @override
  bool get destravada => _destravada;

  @override
  Future<void> tocarMusica(String url, {required double volume}) async {
    chamadas.add('musica:$url@$volume');
    final erro = erroNaMusica;
    if (erro != null) throw erro;
  }

  @override
  void pausarMusica() => chamadas.add('pausar');

  @override
  Future<void> retomarMusica() async => chamadas.add('retomar');

  @override
  void pararMusica() => chamadas.add('parar');

  @override
  Future<Object> carregarEfeito(String url) async {
    carregados.add(url);
    if (falharCarga) throw StateError('falha simulada');
    return 'buffer:$url';
  }

  @override
  void tocarEfeito(Object efeito, {required double volume}) =>
      tocados.add('$efeito@$volume');

  @override
  String urlDoAsset(String asset) => 'assets/$asset';
}

void main() {
  late _PortaFalsa porta;

  setUp(() => porta = _PortaFalsa());

  group('desbloquear', () {
    test(
      'destrava a porta a cada chamada e carrega os efeitos uma vez só',
      () async {
        final b = WebAudioBackend(porta, efeitos: ['a.wav', 'b.wav']);
        b.desbloquear();
        expect(porta.destravamentos, 1);
        b.desbloquear();
        expect(porta.destravamentos, 2);
        await pumpEventQueue();
        expect(porta.carregados, ['assets/a.wav', 'assets/b.wav']);

        // O efeito já carregado não é baixado de novo.
        await b.playSfx('a.wav', volume: 0.8);
        expect(porta.carregados, hasLength(2));
        expect(porta.tocados, ['buffer:assets/a.wav@0.8']);
      },
    );

    test('falha ao destravar não escapa nem carrega efeitos', () async {
      porta.falharDestravar = true;
      final b = WebAudioBackend(porta, efeitos: ['a.wav']);
      expect(b.desbloquear, returnsNormally);
      await pumpEventQueue();
      expect(porta.carregados, isEmpty);
    });

    test(
      'falha na carga antecipada não escapa e a carga é tentada de novo',
      () async {
        porta.falharCarga = true;
        final b = WebAudioBackend(porta, efeitos: ['a.wav']);
        b.desbloquear();
        await pumpEventQueue();
        expect(porta.carregados, ['assets/a.wav']);

        porta.falharCarga = false;
        await b.playSfx('a.wav', volume: 0.8);
        expect(porta.carregados, ['assets/a.wav', 'assets/a.wav']);
        expect(porta.tocados, ['buffer:assets/a.wav@0.8']);
      },
    );
  });

  group('playSfx', () {
    test('com a porta travada não toca nem carrega', () async {
      final b = WebAudioBackend(porta, efeitos: ['a.wav']);
      await b.playSfx('a.wav', volume: 0.8);
      expect(porta.carregados, isEmpty);
      expect(porta.tocados, isEmpty);
    });

    test('depois de destravar toca o efeito carregado com o volume', () async {
      final b = WebAudioBackend(porta);
      b.desbloquear();
      await b.playSfx('a.wav', volume: 0.8);
      expect(porta.carregados, ['assets/a.wav']);
      expect(porta.tocados, ['buffer:assets/a.wav@0.8']);
    });

    test(
      'carga que falha não lança e o próximo efeito carrega de novo',
      () async {
        final b = WebAudioBackend(porta);
        b.desbloquear();
        porta.falharCarga = true;
        await expectLater(b.playSfx('a.wav', volume: 0.8), completes);
        expect(porta.tocados, isEmpty);

        porta.falharCarga = false;
        await b.playSfx('a.wav', volume: 0.8);
        expect(porta.carregados, ['assets/a.wav', 'assets/a.wav']);
        expect(porta.tocados, ['buffer:assets/a.wav@0.8']);
      },
    );
  });

  group('música', () {
    test('playLoop toca a URL do asset com o volume, sem espera', () async {
      final b = WebAudioBackend(porta);
      final f = b.playLoop('m.mp3', volume: 0.35);
      // Chamado na hora: no iPhone o play() precisa nascer dentro do toque.
      expect(porta.chamadas, ['musica:assets/m.mp3@0.35']);
      await f;
    });

    test('erro da porta ao tocar a música chega a quem chamou', () async {
      porta.erroNaMusica = StateError('NotAllowedError');
      final b = WebAudioBackend(porta);
      await expectLater(
        b.playLoop('m.mp3', volume: 0.35),
        throwsA(isA<StateError>()),
      );
    });

    test('parar, pausar e retomar repassam para a porta', () async {
      final b = WebAudioBackend(porta);
      await b.stopMusic();
      await b.pauseMusic();
      await b.resumeMusic();
      expect(porta.chamadas, ['parar', 'pausar', 'retomar']);
    });
  });
}
