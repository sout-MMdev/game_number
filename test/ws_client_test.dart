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

  var tokenCalls = 0;
  Future<String> nextToken() async => 't${++tokenCalls}';

  Future<void> setUpClient({
    int rejectFirst = 0,
    Duration delay = const Duration(milliseconds: 20),
  }) async {
    tokenCalls = 0;
    server = await FakeWsServer.start(rejectFirst: rejectFirst);
    client = WsClient(idToken: nextToken, reconnectDelay: (_) => delay);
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

    await client.connect(host: server.host);
    await waitFor(() => server.sockets.length == 2);
    // Aguarda o cliente receber o `connected` da 2ª conexão.
    await waitFor(() => events.where((e) => e == 'connected').length == 2);

    expect(
      events,
      containsAllInOrder(['connected', 'disconnected', 'connected']),
    );
    expect(client.isConnected, isTrue);
  });

  test('reconecta quando a tentativa falha no handshake', () async {
    await setUpClient(rejectFirst: 1);

    await client.connect(host: server.host);
    await waitFor(() => server.sockets.length == 1);

    expect(server.requests, 2);
    await waitFor(() => events.contains('connected'));
  });

  test('não reconecta após disconnect() manual', () async {
    await setUpClient();

    await client.connect(host: server.host);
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

    await client.connect(host: server.host);
    await waitFor(() => events.contains('replaced'));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(server.sockets.length, 1);
    expect(events, isNot(contains('disconnected')));
    expect(client.isConnected, isFalse);
  });

  test(
    'disconnect() não trava com handshake pendente (host que não responde)',
    () async {
      // Aceita TCP mas nunca responde ao handshake: tentativa fica pendente.
      final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = <Socket>[];
      silent.listen(accepted.add);
      final pendingClient = WsClient(idToken: () async => 't1');
      addTearDown(() async {
        pendingClient.dispose();
        for (final s in accepted) {
          s.destroy();
        }
        await silent.close();
      });

      await pendingClient.connect(host: '127.0.0.1:${silent.port}');
      await waitFor(() => accepted.isNotEmpty);

      await pendingClient.disconnect().timeout(const Duration(seconds: 1));
      expect(pendingClient.isConnected, isFalse);
    },
  );

  test('a primeira mensagem é auth com o token', () async {
    await setUpClient();

    await client.connect(host: server.host);
    await waitFor(() => events.contains('connected'));

    expect(server.authTokens, ['t1']);
    expect(server.connectionUris.single.query, isEmpty);
    expect(server.received, isEmpty);
  });

  test('cada reconexão pede um token novo ao provedor', () async {
    await setUpClient();
    server.onConnection = (socket, index) {
      if (index == 0) {
        Future<void>.delayed(const Duration(milliseconds: 50), socket.close);
      }
    };

    await client.connect(host: server.host);
    await waitFor(() => server.authTokens.length == 2);

    expect(server.authTokens, ['t1', 't2']);
  });

  test('fechamento 4001 emite unauthorized e não reconecta', () async {
    await setUpClient();
    server.onConnection = (socket, index) {
      Future<void>.delayed(
        const Duration(milliseconds: 50),
        () => socket.close(WsClient.unauthorizedCloseCode, 'unauthorized'),
      );
    };

    await client.connect(host: server.host);
    await waitFor(() => events.contains('unauthorized'));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(server.sockets.length, 1);
    expect(events, isNot(contains('disconnected')));
    expect(client.isConnected, isFalse);
  });

  for (final code in [WsClient.unavailableCloseCode, 1011]) {
    test('fechamento $code (conferência indisponível) reconecta como queda '
        'comum, sem unauthorized', () async {
      await setUpClient();
      server.onConnection = (socket, index) {
        if (index == 0) {
          Future<void>.delayed(
            const Duration(milliseconds: 50),
            () => socket.close(code, 'unavailable'),
          );
        }
      };

      await client.connect(host: server.host);
      await waitFor(() => events.where((e) => e == 'connected').length == 2);

      expect(events, contains('disconnected'));
      expect(events, isNot(contains('unauthorized')));
      expect(events, isNot(contains('replaced')));
      expect(server.authTokens, ['t1', 't2']);
      expect(client.isConnected, isTrue);
    });
  }

  test('falha ao obter o token conta como queda e tenta de novo', () async {
    server = await FakeWsServer.start();
    var calls = 0;
    client = WsClient(
      idToken: () async {
        if (++calls == 1) throw Exception('sem token');
        return 'ok';
      },
      reconnectDelay: (_) => const Duration(milliseconds: 20),
    );
    events = [];
    sub = client.events.listen((e) => events.add(e.event));
    cleanup = () async {
      await sub?.cancel();
      client.dispose();
      await server.close();
    };

    await client.connect(host: server.host);
    await waitFor(() => events.contains('connected'));

    expect(events.first, 'disconnected');
    expect(server.authTokens, ['ok']);
  });

  test('envio logo após await connect() é entregue depois do auth, mesmo com token lento', () async {
    server = await FakeWsServer.start();
    var calls = 0;
    client = WsClient(
      idToken: () async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return 'slow';
      },
    );
    events = [];
    sub = client.events.listen((e) => events.add(e.event));
    cleanup = () async {
      await sub?.cancel();
      client.dispose();
      await server.close();
    };

    unawaited(client.connect(host: server.host));
    // Segunda chamada durante a abertura pendente não reinicia a abertura.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final second = client.connect(host: server.host);
    // Só o segundo chamador é aguardado: ele também deve esperar a abertura.
    await second;

    expect(
      client.createLobby(secretMode: SecretMode.random, range: NumberRange.r100),
      isTrue,
    );
    await waitFor(() => server.received.isNotEmpty);

    expect(calls, 1);
    expect(server.authTokens, ['slow']);
    expect(server.received.single['action'], 'create_lobby');
  });

  test('envio sem conexão retorna false', () async {
    await setUpClient(delay: const Duration(seconds: 1));
    server.onConnection = (socket, index) {
      if (index == 0) {
        Future<void>.delayed(const Duration(milliseconds: 50), socket.close);
      }
    };

    await client.connect(host: server.host);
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

    await client.connect(host: server.host);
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

    await client.connect(host: server.host);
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

    await client.connect(host: server.host);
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

    await client.connect(host: server.host);
    await waitFor(() => events.contains('connected'));
    expect(client.respondShield(matchId: 'm1', use: true), isTrue);
    await waitFor(() => server.received.isNotEmpty);

    expect(server.received.single, {
      'action': 'respond_shield',
      'payload': {'matchId': 'm1', 'use': true},
    });
  });
}
