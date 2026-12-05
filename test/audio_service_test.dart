import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/audio/audio_service.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio_backend.dart';

/// Random que sempre devolve o mesmo índice.
class _RandomFixo implements Random {
  _RandomFixo(this.valor);
  final int valor;
  @override
  int nextInt(int max) => valor;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

String _loop(String asset) => 'loop:$asset@0.35';

void main() {
  late FakeAudioBackend backend;

  Future<AudioService> criar({
    Map<String, Object> prefs = const {},
    int sorteio = 0,
    bool exigeToque = false,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final storage = await LocalStorage.init();
    return AudioService(
      backend: backend,
      storage: storage,
      random: _RandomFixo(sorteio),
      exigeToqueInicial: exigeToque,
    );
  }

  setUp(() => backend = FakeAudioBackend());

  test('menu toca a faixa do menu em laço com volume 0,35', () async {
    final s = await criar();
    await s.playMenuMusic();
    expect(backend.calls, [_loop(AudioService.menuTrack)]);
    expect(s.currentTrack, AudioService.menuTrack);
  });

  test('pedir o menu de novo não reinicia', () async {
    final s = await criar();
    await s.playMenuMusic();
    await s.playMenuMusic();
    expect(backend.calls, hasLength(1));
  });

  test('partidas seguidas avançam o rodízio a partir do sorteio', () async {
    final s = await criar(sorteio: 1);
    final t = AudioService.matchTracks;
    await s.playMatchMusic('a');
    await s.playMatchMusic('b');
    await s.playMatchMusic('c');
    await s.playMatchMusic('d');
    expect(backend.calls, [
      _loop(t[1]),
      _loop(t[2]),
      _loop(t[0]),
      _loop(t[1]),
    ]);
  });

  test('mesma partida não troca a faixa', () async {
    final s = await criar();
    await s.playMatchMusic('a');
    await s.playMatchMusic('a');
    expect(backend.calls, hasLength(1));
    expect(s.currentTrack, AudioService.matchTracks[0]);
  });

  test('efeito toca com volume 0,8 e não toca com efeitos desligados',
      () async {
    final s = await criar();
    await s.playSfx(Sfx.clique);
    expect(backend.calls, ['sfx:${AudioService.sfxAsset(Sfx.clique)}@0.8']);
    await s.setSfxOn(false);
    await s.playSfx(Sfx.vitoria);
    expect(backend.calls, hasLength(1));
    expect(s.sfxOn, isFalse);
  });

  test(
      'música desligada não toca, grava rn_music_on=false e religar toca a faixa da cena',
      () async {
    final s = await criar();
    await s.playMenuMusic();
    backend.calls.clear();
    await s.setMusicOn(false);
    expect(backend.calls, ['stop']);
    expect((await SharedPreferences.getInstance()).getBool('rn_music_on'),
        isFalse);
    await s.playMatchMusic('a');
    expect(backend.calls, ['stop']);
    expect(s.currentTrack, AudioService.matchTracks[0]);
    await s.setMusicOn(true);
    expect(backend.calls.last, _loop(AudioService.matchTracks[0]));
  });

  test('falha no playLoop deixa pendente e unlock toca', () async {
    final s = await criar();
    backend.falhaNoPlayLoop = true;
    await s.playMenuMusic();
    expect(backend.calls, isEmpty);
    backend.falhaNoPlayLoop = false;
    await s.unlock();
    expect(backend.calls, [_loop(AudioService.menuTrack)]);
    await s.unlock();
    expect(backend.calls, hasLength(1));
  });

  test('unlock sem pendência não chama o backend', () async {
    final s = await criar();
    await s.unlock();
    await s.playMenuMusic();
    backend.calls.clear();
    await s.unlock();
    expect(backend.calls, isEmpty);
  });

  test('falha no playSfx não escapa', () async {
    final s = await criar();
    backend.falhaNoPlaySfx = true;
    await s.playSfx(Sfx.derrota);
    expect(backend.calls, isEmpty);
  });

  test('falhas nos demais métodos do backend não escapam', () async {
    final s = await criar();
    await s.playMenuMusic();
    backend.falhaNosDemais = true;
    await s.pauseForBackground();
    await s.resumeFromBackground();
    await s.setMusicOn(false);
    await s.stopMusic();
  });

  test(
      'segundo plano pausa e retoma; não retoma se a música foi desligada no meio',
      () async {
    final s = await criar();
    await s.playMenuMusic();
    backend.calls.clear();
    await s.pauseForBackground();
    await s.resumeFromBackground();
    expect(backend.calls, ['pause', 'resume']);

    backend.calls.clear();
    await s.pauseForBackground();
    await s.setMusicOn(false);
    backend.calls.clear();
    await s.resumeFromBackground();
    expect(backend.calls, isEmpty);
  });

  test('preferências salvas são lidas ao criar o serviço', () async {
    final s = await criar(prefs: {'rn_music_on': false, 'rn_sfx_on': false});
    expect(s.musicOn, isFalse);
    expect(s.sfxOn, isFalse);
    await s.playMenuMusic();
    await s.playSfx(Sfx.inicio);
    expect(backend.calls, isEmpty);
  });

  test('serviço silencioso não lança', () async {
    final s = AudioService.silent();
    await s.playMenuMusic();
    await s.playMatchMusic('a');
    await s.playSfx(Sfx.clique);
    await s.unlock();
    await s.pauseForBackground();
    await s.resumeFromBackground();
    await s.stopMusic();
  });

  group('corridas e segundo plano', () {
    test('desligar a música durante o playLoop não deixa música tocando',
        () async {
      final s = await criar();
      backend.segurarPlayLoop = true;
      final f = s.playMenuMusic();
      final g = s.setMusicOn(false);
      backend.portoes[0].complete();
      await Future.wait([f, g]);
      expect(backend.calls.last, 'stop');
    });

    test('parar durante o playLoop não deixa música tocando', () async {
      final s = await criar();
      backend.segurarPlayLoop = true;
      final f = s.playMenuMusic();
      final g = s.stopMusic();
      backend.portoes[0].complete();
      await Future.wait([f, g]);
      expect(backend.calls.last, 'stop');
    });

    test('menu terminando depois da partida não deixa o menu tocando',
        () async {
      final s = await criar();
      backend.segurarPlayLoop = true;
      final f = s.playMenuMusic();
      final g = s.playMatchMusic('a');
      backend.portoes[0].complete();
      await Future.delayed(Duration.zero);
      backend.portoes.last.complete();
      await Future.wait([f, g]);
      final loops = backend.calls.where((c) => c.startsWith('loop')).toList();
      expect(loops.last, _loop(AudioService.matchTracks[0]));
      expect(s.currentTrack, AudioService.matchTracks[0]);
      backend.segurarPlayLoop = false;
      backend.calls.clear();
      await s.unlock();
      expect(backend.calls, isEmpty);
    });

    test('falha da faixa antiga não deixa pendente a nova', () async {
      final s = await criar();
      backend.segurarPlayLoop = true;
      final f = s.playMenuMusic();
      final g = s.playMatchMusic('a');
      backend.portoes[0].completeError(StateError('falha'));
      await Future.delayed(Duration.zero);
      backend.portoes.last.complete();
      await Future.wait([f, g]);
      backend.segurarPlayLoop = false;
      backend.calls.clear();
      await s.unlock();
      expect(backend.calls, isEmpty);
    });

    test('chamada antiga de outra faixa não impede pausar com a aba escondida',
        () async {
      final s = await criar();
      backend.segurarPlayLoop = true;
      final f = s.playMenuMusic();
      final g = s.playMatchMusic('a');
      final h = s.pauseForBackground();
      backend.portoes[0].complete();
      await Future.wait([f, g, h]);
      expect(backend.calls, [_loop(AudioService.menuTrack), 'pause']);
      backend.segurarPlayLoop = false;
      await s.resumeFromBackground();
      expect(backend.calls.last, _loop(AudioService.matchTracks[0]));
    });

    test('playLoop que nunca termina não trava o desbloqueio', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AudioService(
        backend: backend,
        random: _RandomFixo(0),
        limitePlayLoop: const Duration(milliseconds: 20),
      );
      backend.segurarPlayLoop = true;
      await s.playMenuMusic(); // vence pelo limite e vira pendente
      backend.segurarPlayLoop = false;
      await s.unlock();
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
    });

    test('toques rápidos seguidos chamam playLoop uma vez só', () async {
      final s = await criar();
      backend.falhaNoPlayLoop = true;
      await s.playMenuMusic();
      backend.falhaNoPlayLoop = false;
      backend.segurarPlayLoop = true;
      final f = [s.unlock(), s.unlock(), s.unlock()];
      expect(backend.portoes, hasLength(1));
      backend.portoes[0].complete();
      await Future.wait(f);
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
    });

    test('trocar de faixa com a aba escondida não toca até voltar', () async {
      final s = await criar();
      await s.playMenuMusic();
      await s.pauseForBackground();
      backend.calls.clear();
      await s.playMatchMusic('a');
      expect(backend.calls, isEmpty);
      await s.resumeFromBackground();
      expect(backend.calls, [_loop(AudioService.matchTracks[0])]);
    });

    test('religar a música com a aba escondida só toca ao voltar', () async {
      final s = await criar();
      await s.playMenuMusic();
      await s.setMusicOn(false);
      await s.pauseForBackground();
      backend.calls.clear();
      await s.setMusicOn(true);
      expect(backend.calls, isEmpty);
      await s.resumeFromBackground();
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
    });

    test('mesma partida depois do menu volta para a mesma faixa', () async {
      final s = await criar(sorteio: 1);
      final t = AudioService.matchTracks;
      await s.playMatchMusic('a');
      await s.playMenuMusic();
      await s.playMatchMusic('a');
      await s.stopMusic();
      await s.playMatchMusic('a');
      await s.playMatchMusic('b');
      expect(
        backend.calls.where((c) => c.startsWith('loop')).toList(),
        [_loop(t[1]), _loop(AudioService.menuTrack), _loop(t[1]), _loop(t[1]),
         _loop(t[2])],
      );
    });
  });

  group('toque inicial exigido (web)', () {
    test('com toque inicial exigido, música não toca antes do primeiro unlock',
        () async {
      final s = await criar(exigeToque: true);
      await s.playMenuMusic();
      expect(backend.calls, isEmpty);
      expect(s.currentTrack, AudioService.menuTrack);
    });

    test('primeiro unlock toca a faixa desejada', () async {
      final s = await criar(exigeToque: true);
      await s.playMenuMusic();
      await s.unlock();
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
      await s.unlock();
      expect(backend.calls, hasLength(1));
    });

    test('música desligada antes do toque não toca no unlock', () async {
      final s = await criar(exigeToque: true, prefs: {'rn_music_on': false});
      await s.playMenuMusic();
      await s.unlock();
      expect(backend.calls, isEmpty);
    });

    test('troca de cena antes do toque toca só a última no unlock', () async {
      final s = await criar(exigeToque: true);
      await s.playMenuMusic();
      await s.playMatchMusic('a');
      await s.unlock();
      expect(backend.calls, [_loop(AudioService.matchTracks[0])]);
    });

    test('sem a exigência, toca na hora como antes', () async {
      final s = await criar();
      await s.playMenuMusic();
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
    });

    // O iPhone só libera o som dentro do próprio toque: nada pode esperar
    // entre o unlock e o motor.
    test('cada unlock desbloqueia o motor na hora, sem espera', () async {
      final s = await criar(exigeToque: true);
      final primeiro = s.unlock();
      expect(backend.desbloqueios, 1);
      final segundo = s.unlock();
      expect(backend.desbloqueios, 2);
      await Future.wait([primeiro, segundo]);
      expect(backend.calls, isEmpty);
    });

    test('o toque já chama o playLoop da faixa pendente, sem espera',
        () async {
      final s = await criar(exigeToque: true);
      await s.playMenuMusic();
      final primeiro = s.unlock();
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
      await primeiro;

      // Faixa recusada fica pendente; o próximo toque tenta na hora.
      await s.playMatchMusic('a');
      backend.falhaNoPlayLoop = true;
      await s.playMenuMusic();
      backend.falhaNoPlayLoop = false;
      final segundo = s.unlock();
      expect(backend.calls.last, _loop(AudioService.menuTrack));
      await segundo;
    });

    test('falha ao desbloquear o motor não escapa e a música toca', () async {
      final s = await criar(exigeToque: true);
      backend.falhaNoDesbloquear = true;
      await s.playMenuMusic();
      await s.unlock();
      expect(backend.desbloqueios, 1);
      expect(backend.calls, [_loop(AudioService.menuTrack)]);
    });
  });
}
