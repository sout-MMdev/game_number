import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _profileJson =
    '{"id":"u1","nick":"Maxuel","color":"blue","wins":0,"losses":0,"totalXp":0,"isOnline":true}';
const _matchJson =
    '{"matchId":"m1","hostId":"u1","gameType":"singlePlayer","secretMode":"random","maxRange":100,"status":"inProgress","currentTurnPlayerId":"u1","winnerId":null,"players":[{"playerId":"u1","nick":"Maxuel","color":"blue","isBot":false,"isHost":true,"hasChosenSecret":true,"isEliminated":false,"secretNumber":42},{"playerId":"bot1","nick":"Bot Random","color":"red","isBot":true,"isHost":false,"hasChosenSecret":true,"isEliminated":false}],"history":[],"xpGainedByPlayer":{}}';

ApiClient _client(MockClient mock) => ApiClient(
  host: '127.0.0.1:8080',
  idToken: () async => 'tok:u1',
  httpClient: mock,
);

void main() {
  test('publicado, ApiClient chama https no endereço configurado', () async {
    final urls = <Uri>[];
    final api = ApiClient(
      host: 'https://guess-the-number-server-ba0m.onrender.com',
      idToken: () async => 'tok:u1',
      httpClient: MockClient((request) async {
        urls.add(request.url);
        return http.Response('{"status":"ok"}', 200);
      }),
    );
    expect(await api.checkHealth(), isTrue);
    expect(urls.single.toString(),
        'https://guess-the-number-server-ba0m.onrender.com/health');
  });

  test('chamadas levam o token no cabeçalho Authorization', () async {
    final requests = <http.Request>[];
    final api = _client(
      MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/matches/single') {
          return http.Response(_matchJson, 200);
        }
        if (request.url.path == '/players/online/search') {
          return http.Response('{"players":[]}', 200);
        }
        return http.Response(_profileJson, 200);
      }),
    );

    await api.getMyProfile();
    await api.saveMyProfile(nick: 'Maxuel', color: PlayerColor.blue);
    await api.migrateLegacyProfile('old-1');
    await api.getPlayer('u2');
    await api.searchOnline(query: 'ma');
    await api.createSinglePlayerMatch(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );

    expect(requests, hasLength(6));
    for (final r in requests) {
      expect(r.headers['authorization'], 'Bearer tok:u1', reason: r.url.path);
    }
    expect(requests.map((r) => '${r.method} ${r.url.path}'), [
      'GET /me',
      'POST /me',
      'POST /me/migrate',
      'GET /players/u2',
      'GET /players/online/search',
      'POST /matches/single',
    ]);
    expect(jsonDecode(requests[1].body), {'nick': 'Maxuel', 'color': 'blue'});
    expect(jsonDecode(requests[2].body), {'legacyId': 'old-1'});
    expect(requests[4].url.queryParameters, {'nick': 'ma'});
  });

  test('health não leva token', () async {
    http.Request? seen;
    final api = _client(
      MockClient((request) async {
        seen = request;
        return http.Response('{"status":"ok"}', 200);
      }),
    );

    expect(await api.checkHealth(), isTrue);
    expect(seen!.headers.containsKey('authorization'), isFalse);
  });

  test('401 vira UnauthorizedException', () async {
    final api = _client(
      MockClient(
        (_) async =>
            http.Response('{"error":"Faça login para continuar."}', 401),
      ),
    );

    await expectLater(
      api.getMyProfile(),
      throwsA(
        isA<UnauthorizedException>().having(
          (e) => e.message,
          'message',
          'Faça login para continuar.',
        ),
      ),
    );
    await expectLater(
      api.saveMyProfile(nick: 'Maxuel', color: PlayerColor.blue),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(const UnauthorizedException(), isA<ApiException>());
  });

  test('partida single não envia playerId', () async {
    Map<String, dynamic>? body;
    final api = _client(
      MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(_matchJson, 200);
      }),
    );

    await api.createSinglePlayerMatch(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
      cardsEnabled: false,
    );

    expect(body, {
      'secretMode': 'random',
      'maxRange': 100,
      'cardsEnabled': false,
    });
  });

  test('getMyProfile devolve null no 404', () async {
    final api = _client(
      MockClient(
        (_) async => http.Response('{"error":"Perfil não encontrado."}', 404),
      ),
    );

    expect(await api.getMyProfile(), isNull);
  });

  test('migrateLegacyProfile devolve null só no 404 que confirma que não há '
      'perfil antigo', () async {
    final api = _client(
      MockClient(
        (_) async => http.Response(
          '{"error":"Nenhum perfil antigo para recuperar."}',
          404,
        ),
      ),
    );
    expect(await api.migrateLegacyProfile('x'), isNull);

    for (final (body, status) in [
      ('{"error":"Rota não encontrada."}', 404),
      ('Route not found', 404),
      ('{"error":"Não foi possível salvar agora. Tente de novo."}', 503),
      ('{"error":"Pedido inválido."}', 400),
    ]) {
      final failing = _client(
        MockClient((_) async => http.Response(body, status)),
      );
      await expectLater(
        failing.migrateLegacyProfile('x'),
        throwsA(anything),
        reason: '$status $body',
      );
    }
  });

  test('503 do /me (conferência indisponível) lança ApiException com a '
      'mensagem do servidor', () async {
    final api = _client(
      MockClient(
        (_) async => http.Response(
          '{"error":"Servidor indisponível. Tente de novo."}',
          503,
        ),
      ),
    );

    await expectLater(
      api.getMyProfile(),
      throwsA(
        isA<ApiException>()
            .having((e) => e is UnauthorizedException, 'é 401', isFalse)
            .having(
              (e) => e.message,
              'message',
              'Servidor indisponível. Tente de novo.',
            ),
      ),
    );
  });
}
