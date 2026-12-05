// Testes com I/O real (WebSocket local): usam `test()` e não `testWidgets()`,
// porque o binding de testes do Flutter bloqueia requisições HTTP reais.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_ws_server.dart';

const _profileJson =
    '{"id":"p1","nick":"Maxuel","color":"blue","wins":0,"losses":0,"totalXp":0,"isOnline":true}';
const _matchJson =
    '{"matchId":"m1","hostId":"p1","gameType":"singlePlayer","secretMode":"random","maxRange":100,"status":"inProgress","currentTurnPlayerId":"p1","winnerId":null,"players":[{"playerId":"p1","nick":"Maxuel","color":"blue","isBot":false,"isHost":true,"hasChosenSecret":true,"isEliminated":false,"secretNumber":42},{"playerId":"bot1","nick":"Bot Random","color":"red","isBot":true,"isHost":false,"hasChosenSecret":true,"isEliminated":false}],"history":[],"xpGainedByPlayer":{}}';

const _lobbyJson =
    '{"matchId":"L1","hostId":"p1","secretMode":"random","maxRange":100,"players":[{"playerId":"p1","nick":"Maxuel","color":"blue","isHost":true}]}';

void main() {
  late FakeWsServer server;
  late GameController controller;

  Future<void> setUpController({
    Duration reconnectDelay = const Duration(milliseconds: 20),
    // O aviso tem atraso de 5 s no app; aqui os testes que não são sobre o
    // atraso o desligam para continuarem provando o que provavam.
    Duration reconnectBannerDelay = Duration.zero,
  }) async {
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
      apiClient: ApiClient(host: server.host, idToken: auth.idToken, httpClient: mockHttp),
      wsClient: WsClient(idToken: auth.idToken, reconnectDelay: (_) => reconnectDelay),
      auth: auth,
      reconnectBannerDelay: reconnectBannerDelay,
    );
    await controller.initialize();
    await waitFor(() => controller.isConnected);
  }

  Iterable<Map<String, dynamic>> resyncMessages() =>
      server.received.where((m) => m['action'] == 'resync');

  tearDown(() async {
    controller.dispose();
    await server.close();
  });

  test(
    'após reconectar com partida em andamento envia resync com o matchId',
    () async {
      await setUpController();
      expect(
        await controller.startSinglePlayer(
          secretMode: SecretMode.random,
          range: NumberRange.r100,
        ),
        isTrue,
      );

      await server.sockets.first.close();
      await waitFor(() => server.sockets.length == 2);
      await waitFor(() => resyncMessages().length >= 2);

      expect(resyncMessages().last, {
        'action': 'resync',
        'payload': {'matchId': 'm1', 'inLobby': false},
      });
    },
  );

  test('ao conectar sem nada em memória envia resync sem matchId e adota a '
      'partida devolvida com o aviso pendente', () async {
    await setUpController();
    await waitFor(() => resyncMessages().isNotEmpty);

    expect(resyncMessages().first, {
      'action': 'resync',
      'payload': {'inLobby': false},
    });
    expect(controller.currentMatch, isNull);

    final match = jsonDecode(_matchJson) as Map<String, dynamic>;
    match['pendingPrompt'] = {
      'id': 'pr1',
      'kind': 'shield',
      'playerId': 'p1',
      'attackerId': 'bot1',
      'deadline': DateTime.now()
          .add(const Duration(seconds: 20))
          .toUtc()
          .toIso8601String(),
    };
    server.sockets.first.add(
      jsonEncode({'event': 'match_state', 'payload': match}),
    );
    await waitFor(() => controller.currentMatch != null);

    expect(controller.currentMatch!.matchId, 'm1');
    expect(controller.currentMatch!.pendingPrompt?.kind, PromptKind.shield);
  });

  test(
    'após reconectar dentro de uma sala envia resync com o id da sala',
    () async {
      await setUpController();
      server.sockets.first.add(
        '{"event":"lobby_updated","payload":$_lobbyJson}',
      );
      await waitFor(() => controller.currentLobby != null);

      await server.sockets.first.close();
      await waitFor(() => resyncMessages().length >= 2);

      expect(resyncMessages().last, {
        'action': 'resync',
        'payload': {'matchId': 'L1', 'inLobby': true},
      });
    },
  );

  test('conexão substituída por outra aba não reconecta e avisa o jogador', () async {
    await setUpController();

    await server.sockets.first.close(4000, 'replaced');
    await waitFor(() => !controller.isConnected);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(server.sockets.length, 1);
    expect(
      controller.errorMessage,
      'Você abriu o jogo em outra aba ou aparelho. Esta tela foi desconectada.',
    );
    expect(controller.showReconnecting, isFalse);
  });

  test('aviso de reconexão só aparece depois do atraso e some ao reconectar',
      () async {
    await setUpController(
      reconnectDelay: const Duration(milliseconds: 500),
      reconnectBannerDelay: const Duration(milliseconds: 200),
    );
    expect(controller.showReconnecting, isFalse);

    await server.sockets.first.close();
    await waitFor(() => !controller.isConnected);
    // Queda recém-começada: ainda sem aviso.
    expect(controller.showReconnecting, isFalse);
    await waitFor(() => controller.showReconnecting);
    expect(controller.isConnected, isFalse);

    await waitFor(() => controller.isConnected);
    expect(controller.showReconnecting, isFalse);
  });

  test('sair da sala sem conexão envia leave_lobby ao reconectar', () async {
    await setUpController(reconnectDelay: const Duration(milliseconds: 300));
    server.sockets.first.add('{"event":"lobby_updated","payload":$_lobbyJson}');
    await waitFor(() => controller.currentLobby != null);

    await server.sockets.first.close();
    await waitFor(() => !controller.isConnected);
    controller.leaveLobby();
    expect(controller.currentLobby, isNull);

    await waitFor(() => server.sockets.length == 2);
    await waitFor(
      () => server.received.any((m) => m['action'] == 'leave_lobby'),
    );
    // Só o resync da primeira conexão: ao sair da sala não há o que recuperar.
    expect(resyncMessages(), hasLength(1));
  });

  test('removido da sala pelo servidor avisa o jogador', () async {
    await setUpController();
    server.sockets.first.add('{"event":"lobby_updated","payload":$_lobbyJson}');
    await waitFor(() => controller.currentLobby != null);

    server.sockets.first.add('{"event":"left_lobby","payload":{}}');
    await waitFor(() => controller.currentLobby == null);

    expect(
      controller.infoMessage,
      'Você saiu da sala porque ficou desconectado por muito tempo.',
    );
  });

  test('partida que não existe mais no servidor é descartada', () async {
    await setUpController();
    await controller.startSinglePlayer(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );
    expect(controller.currentMatch?.matchId, 'm1');

    server.sockets.first.add(
      '{"event":"match_not_found","payload":{"matchId":"m1"}}',
    );
    await waitFor(() => controller.currentMatch == null);

    expect(
      controller.errorMessage,
      'Esta partida não existe mais no servidor (ele pode ter sido reiniciado).',
    );
  });

  test('sala nova descarta a partida terminada e sair do resultado mantém a sala', () async {
    await setUpController();
    await controller.startSinglePlayer(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );
    final finished = _matchJson.replaceFirst('"inProgress"', '"finished"');
    server.sockets.first.add(
      '{"event":"match_finished","payload":{"matchId":"m1","winnerId":"bot1","xpGained":2,"match":$finished}}',
    );
    await waitFor(
      () => controller.currentMatch?.status == MatchStatus.finished,
    );

    // Jogador saiu do resultado pelo "voltar" do sistema e aceitou um convite.
    server.sockets.first.add('{"event":"lobby_updated","payload":$_lobbyJson}');
    await waitFor(() => controller.currentLobby != null);
    expect(controller.currentMatch, isNull);

    controller.exitFinishedMatch();
    expect(controller.currentLobby?.matchId, 'L1');
  });

  test('comando sem conexão define mensagem de erro', () async {
    await setUpController(reconnectDelay: const Duration(seconds: 5));
    await controller.startSinglePlayer(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );

    await server.sockets.first.close();
    await waitFor(() => !controller.isConnected);
    controller.submitGuess(targetPlayerId: 'bot1', guessValue: 10);

    expect(
      controller.errorMessage,
      'Sem conexão com o servidor. Tentando reconectar…',
    );
  });
}
