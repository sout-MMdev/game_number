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

import 'support/fake_ws_server.dart';

/// Perfil que o servidor já tinha para o nick "mariana".
const _existingProfileJson =
    '{"id":"perfil-original","nick":"mariana","color":"red","wins":3,"losses":4,"totalXp":38,"isOnline":false}';

void main() {
  late FakeWsServer server;
  late GameController controller;

  tearDown(() async {
    controller.dispose();
    await server.close();
  });

  test('aparelho novo com nick existente passa a usar o perfil devolvido pelo '
      'servidor', () async {
    server = await FakeWsServer.start();
    SharedPreferences.setMockInitialValues({
      'rn_player_id': 'aparelho-novo',
      'rn_server_host': server.host,
    });
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/players/sync') {
        return http.Response(_existingProfileJson, 200);
      }
      return http.Response('{"error":"Jogador não encontrado."}', 404);
    });
    controller = GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(host: server.host, httpClient: mockHttp),
      wsClient: WsClient(),
    );
    await controller.initialize();
    expect(controller.profile, isNull);

    expect(
      await controller.syncProfile(nick: 'mariana', color: PlayerColor.red),
      isTrue,
    );

    expect(controller.playerId, 'perfil-original');
    expect(controller.profile!.wins, 3);
    // Guardado no aparelho: na próxima abertura o app entra direto no perfil.
    expect(
      await (await LocalStorage.init()).getOrCreatePlayerId(),
      'perfil-original',
    );
    await waitFor(() => server.connectionUris.isNotEmpty);
    expect(
      server.connectionUris.single.queryParameters['playerId'],
      'perfil-original',
    );
  });
}
