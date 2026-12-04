import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/models/game_models.dart';

import 'support/fake_ws_server.dart';

void main() {
  late FakeWsServer server;
  late WsClient client;
  late List<String> events;
  StreamSubscription<WsEvent>? sub;
  Future<void> Function()? cleanup;

  Future<void> setUpClient({
    int rejectFirst = 0,
    Duration delay = const Duration(milliseconds: 20),
  }) async {
    server = await FakeWsServer.start(rejectFirst: rejectFirst);
    client = WsClient(reconnectDelay: (_) => delay);
    events = [];
    sub = client.events.listen((e) => events.add(e.event));
    cleanup = () async {
      await sub?.cancel();
      client.dispose();
      await server.close();
    };
  }

  tearDown(() async {
    await cleanup?.call();
    cleanup = null;
  });

  test('defaultReconnectDelay segue 1, 2, 4, 8, 10, 10 s', () {
    final delays = [
      for (var attempt = 1; attempt <= 6; attempt++)
        WsClient.defaultReconnectDelay(attempt).inSeconds,
    ];
    expect(delays, [1, 2, 4, 8, 10, 10]);
  });

  test('reconecta sozinho quando o servidor fecha a conexão', () async {
    await setUpClient();
    server.onConnection = (socket, index) {
      if (index == 0) {
        Future<void>.delayed(const Duration(milliseconds: 50), socket.close);
      }
    };

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => server.sockets.length == 2);
    // Aguarda o cliente receber o `connected` da 2ª conexão.
    await waitFor(() => events.where((e) => e == 'connected').length == 2);

    expect(events, containsAllInOrder(['connected', 'disconnected', 'connected']));
    expect(client.isConnected, isTrue);
  });

  test('reconecta quando a tentativa falha no handshake', () async {
    await setUpClient(rejectFirst: 1);

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => server.sockets.length == 1);

    expect(server.requests, 2);
    await waitFor(() => events.contains('connected'));
  });

  test('não reconecta após disconnect() manual', () async {
    await setUpClient();

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('connected'));
    await client.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(server.sockets.length, 1);
    expect(client.isConnected, isFalse);
  });

  test('não reconecta quando a conexão é substituída (código 4000)', () async {
    await setUpClient();
    server.onConnection = (socket, index) {
      if (index == 0) {
        Future<void>.delayed(
          const Duration(milliseconds: 50),
          () => socket.close(4000, 'replaced'),
        );
      }
    };

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('replaced'));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(server.sockets.length, 1);
    expect(events, isNot(contains('disconnected')));
    expect(client.isConnected, isFalse);
  });

  test('disconnect() não trava com handshake pendente (host que não responde)',
      () async {
    // Aceita TCP mas nunca responde ao handshake: tentativa fica pendente.
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = <Socket>[];
    silent.listen(accepted.add);
    final pendingClient = WsClient();
    addTearDown(() async {
      pendingClient.dispose();
      for (final s in accepted) {
        s.destroy();
      }
      await silent.close();
    });

    await pendingClient.connect(
      host: '127.0.0.1:${silent.port}',
      playerId: 'p1',
    );
    await waitFor(() => accepted.isNotEmpty);

    await pendingClient.disconnect().timeout(const Duration(seconds: 1));
    expect(pendingClient.isConnected, isFalse);
  });

  test('envio sem conexão retorna false', () async {
    await setUpClient(delay: const Duration(seconds: 1));
    server.onConnection = (socket, index) {
      if (index == 0) {
        Future<void>.delayed(const Duration(milliseconds: 50), socket.close);
      }
    };

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('disconnected'));

    final sent = client.makeGuess(
      matchId: 'm1',
      targetPlayerId: 'bot',
      guessValue: 10,
    );
    expect(sent, isFalse);
  });

  test('resync envia matchId e inLobby', () async {
    await setUpClient();

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('connected'));
    expect(client.resync(matchId: 'm1', inLobby: false), isTrue);
    await waitFor(() => server.received.isNotEmpty);

    expect(server.received.single, {
      'action': 'resync',
      'payload': {'matchId': 'm1', 'inLobby': false},
    });
  });

  test('useCard envia use_card com alvo', () async {
    await setUpClient();

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('connected'));
    expect(
      client.useCard(
        matchId: 'm1',
        card: CardType.freeze,
        targetPlayerId: 'p2',
      ),
      isTrue,
    );
    await waitFor(() => server.received.isNotEmpty);

    expect(server.received.single, {
      'action': 'use_card',
      'payload': {'matchId': 'm1', 'card': 'freeze', 'targetPlayerId': 'p2'},
    });
  });

  test('makeGuess sem número omite guessValue', () async {
    await setUpClient();

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('connected'));
    expect(client.makeGuess(matchId: 'm1', targetPlayerId: 'p2'), isTrue);
    await waitFor(() => server.received.isNotEmpty);

    expect(server.received.single, {
      'action': 'make_guess',
      'payload': {'matchId': 'm1', 'targetPlayerId': 'p2'},
    });
  });

  test('respondShield envia respond_shield', () async {
    await setUpClient();

    await client.connect(host: server.host, playerId: 'p1');
    await waitFor(() => events.contains('connected'));
    expect(client.respondShield(matchId: 'm1', use: true), isTrue);
    await waitFor(() => server.received.isNotEmpty);

    expect(server.received.single, {
      'action': 'respond_shield',
      'payload': {'matchId': 'm1', 'use': true},
    });
  });
}
