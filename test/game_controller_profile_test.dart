// Testes com I/O real (WebSocket local): usam `test()` e não `testWidgets()`,
// porque o binding de testes do Flutter bloqueia requisições HTTP reais.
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
    '{"id":"uid-1","nick":"mariana","color":"red","wins":3,"losses":4,"totalXp":38,"isOnline":false}';

void main() {
  late FakeWsServer server;
  late GameController controller;

  tearDown(() async {
    controller.dispose();
    await server.close();
  });

  test('salvar o perfil por /me devolve o perfil e conecta o WebSocket '
      'com o token', () async {
    server = await FakeWsServer.start();
    SharedPreferences.setMockInitialValues({'rn_server_host': server.host});
    final requests = <http.Request>[];
    final mockHttp = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/me' && request.method == 'POST') {
        return http.Response(_profileJson, 200);
      }
      return http.Response('{"error":"Perfil não encontrado."}', 404);
    });
    final auth = FakeAuthService()..signedInAs('uid-1');
    controller = GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(
        host: server.host,
        idToken: auth.idToken,
        httpClient: mockHttp,
      ),
      wsClient: WsClient(idToken: auth.idToken),
      auth: auth,
    );
    await controller.initialize();
    expect(controller.profile, isNull);
    expect(controller.playerId, 'uid-1');

    expect(
      await controller.syncProfile(nick: 'mariana', color: PlayerColor.red),
      isTrue,
    );

    expect(controller.playerId, 'uid-1');
    expect(controller.profile!.wins, 3);
    expect(
      requests.last.headers['authorization'],
      'Bearer tok:uid-1',
    );
    await waitFor(() => server.authTokens.isNotEmpty);
    expect(server.authTokens, ['tok:uid-1']);
    expect(server.connectionUris.single.query, isEmpty);
  });
}
