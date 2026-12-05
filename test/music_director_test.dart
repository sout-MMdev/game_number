// Cenas com E/S real (WebSocket local) usam `test()`; ciclo de vida e primeiro
// toque usam `testWidgets()` e um controlador sem rede.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/core/audio/audio_service.dart';
import 'package:guess_the_number/core/audio/music_director.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio_backend.dart';
import 'support/fake_auth_service.dart';
import 'support/fake_ws_server.dart';

const _profileJson =
    '{"id":"p1","nick":"Maxuel","color":"blue","wins":0,"losses":0,"totalXp":0,"isOnline":true}';
const _matchJson =
    '{"matchId":"m1","hostId":"p1","gameType":"singlePlayer","secretMode":"random","maxRange":100,"status":"inProgress","currentTurnPlayerId":"p1","winnerId":null,"players":[{"playerId":"p1","nick":"Maxuel","color":"blue","isBot":false,"isHost":true,"hasChosenSecret":true,"isEliminated":false,"secretNumber":42},{"playerId":"bot1","nick":"Bot Random","color":"red","isBot":true,"isHost":false,"hasChosenSecret":true,"isEliminated":false}],"history":[],"xpGainedByPlayer":{}}';

String _finalizada(String vencedor) => _matchJson
    .replaceFirst('"inProgress"', '"finished"')
    .replaceFirst('"winnerId":null', '"winnerId":"$vencedor"');

void main() {
  late FakeWsServer server;
  late GameController controller;
  late FakeAudioBackend backend;
  late AudioService audio;
  late MusicDirector director;

  const menu = 'loop:${AudioService.menuTrack}@0.35';
  String sfx(Sfx s) => 'sfx:${AudioService.sfxAsset(s)}@0.8';

  Future<void> preparar() async {
    server = await FakeWsServer.start();
    SharedPreferences.setMockInitialValues({
      'rn_player_id': 'p1',
      'rn_server_host': server.host,
    });
    final storage = await LocalStorage.init();
    final mockHttp = MockClient((request) async {
      switch (request.url.path) {
        case '/me':
          return http.Response(_profileJson, 200);
        case '/matches/single':
          return http.Response(_matchJson, 200);
      }
      return http.Response('{"error":"not found"}', 404);
    });
    final auth = FakeAuthService()..signedInAs('p1');
    controller = GameController(
      storage: storage,
      apiClient:
          ApiClient(host: server.host, idToken: auth.idToken, httpClient: mockHttp),
      wsClient: WsClient(
        idToken: auth.idToken,
        reconnectDelay: (_) => const Duration(milliseconds: 20),
      ),
      auth: auth,
      reconnectBannerDelay: Duration.zero,
    );
    await controller.initialize();
    await waitFor(() => controller.isConnected);
    backend = FakeAudioBackend();
    audio = AudioService(backend: backend);
    director = MusicDirector(
      controller: controller,
      audio: audio,
      observarCicloDeVida: false,
    )..start();
  }

  Future<void> entrarNaPartida() async {
    expect(
      await controller.startSinglePlayer(
        secretMode: SecretMode.random,
        range: NumberRange.r100,
      ),
      isTrue,
    );
  }

  Future<void> terminar(String vencedor) async {
    server.sockets.first.add(
      '{"event":"match_finished","payload":{"matchId":"m1","winnerId":"$vencedor","xpGained":2,"match":${_finalizada(vencedor)}}}',
    );
    await waitFor(
      () => controller.currentMatch?.status == MatchStatus.finished,
    );
    await Future<void>.delayed(Duration.zero);
  }

  List<String> trilhaDaPartida() =>
      backend.calls.where((c) => c.startsWith('loop:') && c != menu).toList();

  Future<void> encerrar() async {
    director.dispose();
    controller.dispose();
    await server.close();
  }

  group('cenas', () {
    test('sem partida toca o menu', () async {
      await preparar();
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, [menu]);
      await encerrar();
    });

    test('entrar na partida toca a faixa da partida', () async {
      await preparar();
      await entrarNaPartida();
      await Future<void>.delayed(Duration.zero);
      expect(trilhaDaPartida(), hasLength(1));
      expect(
        AudioService.matchTracks.any(
          (t) => backend.calls.contains('loop:$t@0.35'),
        ),
        isTrue,
      );
      await encerrar();
    });

    test('notificações repetidas na mesma cena não chamam o áudio de novo',
        () async {
      await preparar();
      await entrarNaPartida();
      await Future<void>.delayed(Duration.zero);
      final antes = List<String>.of(backend.calls);
      for (var i = 0; i < 5; i++) {
        await controller.setThemeMode(
          i.isEven ? ThemeMode.dark : ThemeMode.light,
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, antes);
      await encerrar();
    });

    test('partida em andamento toca o início uma vez', () async {
      await preparar();
      await entrarNaPartida();
      server.sockets.first.add('{"event":"match_state","payload":$_matchJson}');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(backend.calls.where((c) => c == sfx(Sfx.inicio)), hasLength(1));
      await encerrar();
    });

    test('reconectar na mesma partida não troca faixa nem repete o início',
        () async {
      await preparar();
      await entrarNaPartida();
      await Future<void>.delayed(Duration.zero);
      final antes = List<String>.of(backend.calls);

      await server.sockets.first.close();
      await waitFor(() => server.sockets.length == 2);
      await waitFor(
        () => server.received.where((m) => m['action'] == 'resync').length >= 2,
      );
      server.sockets.last.add('{"event":"match_state","payload":$_matchJson}');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(backend.calls, antes);
      await encerrar();
    });

    test('fim com vitória para a música e toca vitória', () async {
      await preparar();
      await entrarNaPartida();
      await terminar('p1');
      expect(backend.calls, containsAllInOrder(['stop', sfx(Sfx.vitoria)]));
      expect(backend.calls, isNot(contains(sfx(Sfx.derrota))));
      // Notificação extra no resultado não repete o efeito.
      await controller.setThemeMode(ThemeMode.dark);
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls.where((c) => c == sfx(Sfx.vitoria)), hasLength(1));
      await encerrar();
    });

    test('fim com derrota toca derrota', () async {
      await preparar();
      await entrarNaPartida();
      await terminar('bot1');
      expect(backend.calls, contains(sfx(Sfx.derrota)));
      expect(backend.calls, isNot(contains(sfx(Sfx.vitoria))));
      await encerrar();
    });

    test('voltar ao painel retoma o menu', () async {
      await preparar();
      await entrarNaPartida();
      await terminar('p1');
      backend.calls.clear();
      controller.exitFinishedMatch();
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, [menu]);
      await encerrar();
    });
  });

  group('app', () {
    setUp(() => SafeRiveAsset.useFallbackInTests = true);
    tearDown(() => SafeRiveAsset.useFallbackInTests = false);

    Future<GameController> controladorSemRede() async {
      SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
      final storage = await LocalStorage.init();
      return GameController(
        storage: storage,
        apiClient: ApiClient(
          host: '127.0.0.1:1',
          idToken: FakeAuthService().idToken,
          httpClient: MockClient((_) async => http.Response('{}', 404)),
        ),
        wsClient: WsClient(idToken: FakeAuthService().idToken),
        auth: FakeAuthService()..signedInAs('p1'),
      );
    }

    testWidgets('aba escondida pausa e reaberta retoma', (tester) async {
      final c = await controladorSemRede();
      final b = FakeAudioBackend();
      final a = AudioService(backend: b);
      final d = MusicDirector(controller: c, audio: a)..start();
      await tester.pump();
      expect(b.calls, [menu]);

      // Transições reais: resumed -> inactive -> hidden -> inactive -> resumed.
      for (final e in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(e);
      }
      await tester.pump();
      expect(b.calls.last, 'pause');

      for (final e in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(e);
      }
      await tester.pump();
      expect(b.calls.last, 'resume');

      d.dispose();
      for (final e in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(e);
      }
      await tester.pump();
      expect(b.calls.last, 'resume');
    });

    testWidgets('primeiro toque no app chama unlock', (tester) async {
      final c = await controladorSemRede();
      final b = FakeAudioBackend()..falhaNoPlayLoop = true;
      final a = AudioService(backend: b);
      await a.playMenuMusic();
      expect(b.calls, isEmpty);
      b.falhaNoPlayLoop = false;

      await tester.pumpWidget(GuessTheNumberApp(controller: c, audio: a));
      await tester.pump();
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(b.calls, [menu]);
    });

    testWidgets('na web, a música começa ao soltar o dedo e não ao encostar',
        (tester) async {
      final c = await controladorSemRede();
      final b = FakeAudioBackend();
      final a = AudioService(backend: b, exigeToqueInicial: true);
      await a.playMenuMusic();
      expect(b.calls, isEmpty);

      await tester.pumpWidget(GuessTheNumberApp(controller: c, audio: a));
      await tester.pump();
      final g = await tester.startGesture(const Offset(10, 10));
      await tester.pump();
      expect(b.calls.where((x) => x.startsWith('loop:')), isEmpty);

      await g.up();
      await tester.pump();
      expect(b.calls.where((x) => x.startsWith('loop:')), [menu]);
    });
  });
}
