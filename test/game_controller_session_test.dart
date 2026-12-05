// Testes com I/O real (WebSocket local): usam `test()` e não `testWidgets()`,
// porque o binding de testes do Flutter bloqueia requisições HTTP reais.
import 'dart:async';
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

String _profileJson(String id, String nick) =>
    '{"id":"$id","nick":"$nick","color":"red","wins":1,"losses":2,"totalXp":10,"isOnline":false}';

const _lobbyJson =
    '{"matchId":"L1","hostId":"ana","secretMode":"random","maxRange":100,"players":[{"playerId":"ana","nick":"ana","color":"blue","isHost":true}]}';

const _inviteJson =
    '{"inviteId":"i1","matchId":"L9","fromPlayerId":"ze","fromNick":"Zé","secretMode":"random","maxRange":100,"usedColors":[]}';

String _matchJson(String uid) =>
    '{"matchId":"m-$uid","hostId":"$uid","gameType":"singlePlayer","secretMode":"random","maxRange":100,"status":"inProgress","currentTurnPlayerId":"$uid","winnerId":null,"players":[{"playerId":"$uid","nick":"$uid","color":"red","isBot":false,"isHost":true,"hasChosenSecret":true,"isEliminated":false,"secretNumber":42},{"playerId":"bot1","nick":"Bot Random","color":"red","isBot":true,"isHost":false,"hasChosenSecret":true,"isEliminated":false}],"history":[],"xpGainedByPlayer":{}}';

void main() {
  late Map<String, String> served;

  /// Enquanto definido, toda requisição da conta `ana` espera por ele.
  Completer<void>? gate;
  /// Igual a [gate], para a conta `bia`.
  Completer<void>? biaGate;

  /// Faz as requisições presas de `ana` falharem (500) ao serem liberadas.
  bool anaFails = false;

  /// Status de falha do `GET /me` (null = responde normalmente).
  int? meFails;

  /// O `GET /me` não chega ao servidor (rede caiu, prazo esgotado).
  bool meThrows = false;

  /// Status de falha do `/me/migrate` (null = responde normalmente).
  int? migrateFails;

  /// Json devolvido por /me/migrate (null = 404 "Nenhum perfil antigo...").
  String? migrateJson;

  /// Status de falha do `POST /me` (null = responde normalmente).
  int? saveFails;
  late FakeWsServer server;
  late FakeAuthService auth;
  late GameController controller;
  late List<http.Request> requests;

  /// [profiles]: uid -> json do perfil (ausente = 404).
  /// [migrate]: json devolvido por /me/migrate (null = 404).
  Future<void> setUp0({
    Map<String, Object> prefs = const {},
    Map<String, String> profiles = const {},
    String? migrate,
    String? signedUid,
    int? meFailStatus,
    String? redirectError,
  }) async {
    server = await FakeWsServer.start();
    SharedPreferences.setMockInitialValues({
      'rn_server_host': server.host,
      ...prefs,
    });
    auth = FakeAuthService()..redirectError = redirectError;
    if (signedUid != null) auth.signedInAs(signedUid);
    requests = [];
    served = {...profiles};
    gate = null;
    biaGate = null;
    anaFails = false;
    meFails = meFailStatus;
    meThrows = false;
    migrateFails = null;
    migrateJson = migrate;
    saveFails = null;
    final mockHttp = MockClient((request) async {
      requests.add(request);
      final uid = (request.headers['authorization'] ?? '').replaceFirst(
        'Bearer tok:',
        '',
      );
      if (uid == 'ana' && gate != null) await gate!.future;
      if (uid == 'bia' && biaGate != null) await biaGate!.future;
      if (uid == 'ana' && anaFails) {
        return http.Response('{"error":"Falha da conta antiga."}', 500);
      }
      if (request.url.path == '/matches/single') {
        return http.Response(_matchJson(uid), 200);
      }
      if (request.url.path == '/me' && request.method == 'GET') {
        if (meThrows) throw http.ClientException('sem rede');
        if (meFails != null) {
          return http.Response(
            '{"error":"Servidor indisponível. Tente de novo."}',
            meFails!,
          );
        }
        final p = served[uid];
        return p == null
            ? http.Response('{"error":"Perfil não encontrado."}', 404)
            : http.Response(p, 200);
      }
      if (request.url.path == '/me' && request.method == 'POST') {
        if (saveFails != null) {
          return http.Response('{"error":"Faça login."}', saveFails!);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final p = _profileJson(uid, body['nick'] as String);
        served[uid] = p;
        return http.Response(p, 200);
      }
      if (request.url.path == '/me/migrate') {
        if (migrateFails != null) {
          return http.Response(
            '{"error":"Não foi possível salvar agora. Tente de novo."}',
            migrateFails!,
          );
        }
        return migrateJson == null
            ? http.Response(
                '{"error":"Nenhum perfil antigo para recuperar."}',
                404,
              )
            : http.Response(migrateJson!, 200);
      }
      return http.Response('{"error":"x"}', 404);
    });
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
  }

  tearDown(() async {
    controller.dispose();
    await server.close();
  });

  test('entrar carrega o perfil e conecta o jogo com o token', () async {
    await setUp0(profiles: {'ana': _profileJson('ana', 'ana')});
    expect(controller.isSignedIn, isFalse);
    expect(controller.playerId, '');

    expect(await controller.signInWithEmail('ana@x.com', 'segredo'), isTrue);

    expect(controller.isSignedIn, isTrue);
    expect(controller.playerId, 'ana');
    expect(controller.profile!.nick, 'ana');
    expect(controller.savedNick, 'ana');
    await waitFor(() => server.authTokens.isNotEmpty);
    expect(server.authTokens, ['tok:ana']);
    await waitFor(() => controller.isConnected);
  });

  test('sessão já existente ao iniciar carrega o perfil', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    expect(controller.profile!.nick, 'ana');
    await waitFor(() => controller.isConnected);
  });

  test('primeiro login sem perfil migra o id antigo, limpa o id e pula a '
      'tela de nick', () async {
    await setUp0(
      prefs: {'rn_player_id': 'velho-1'},
      migrate: _profileJson('ana', 'Antiga'),
    );

    await controller.signInWithEmail('ana@x.com', 'segredo');

    expect(controller.profile, isNotNull);
    expect(controller.profile!.nick, 'Antiga');
    expect(controller.profile!.id, 'ana');
    expect(controller.savedNick, 'Antiga');
    expect(
      requests.any((r) => r.url.path == '/me/migrate' && r.body.contains('velho-1')),
      isTrue,
    );
    final storage = await LocalStorage.init();
    expect(storage.legacyPlayerId, isNull);
  });

  test('primeiro login sem perfil e sem id antigo fica sem perfil', () async {
    await setUp0();

    expect(await controller.signInWithEmail('ana@x.com', 'segredo'), isTrue);

    expect(controller.profile, isNull);
    expect(controller.isSignedIn, isTrue);
    expect(requests.any((r) => r.url.path == '/me/migrate'), isFalse);
    expect(controller.errorMessage, isNull);
  });

  test('sair limpa perfil, sala, partida e convite e desconecta', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    await waitFor(() => controller.isConnected);
    server.sockets.first.add('{"event":"lobby_updated","payload":$_lobbyJson}');
    server.sockets.first.add(
      '{"event":"invite_received","payload":$_inviteJson}',
    );
    await waitFor(
      () => controller.currentLobby != null && controller.pendingInvite != null,
    );

    await controller.signOut();

    expect(controller.isSignedIn, isFalse);
    expect(controller.playerId, '');
    expect(controller.profile, isNull);
    expect(controller.currentLobby, isNull);
    expect(controller.currentMatch, isNull);
    expect(controller.pendingInvite, isNull);
    expect(controller.isConnected, isFalse);
    await waitFor(() => server.sockets.first.closeCode != null);
  });

  test('sair e entrar com outra conta não herda estado e reconecta com o '
      'novo token', () async {
    await setUp0(
      profiles: {
        'ana': _profileJson('ana', 'ana'),
        'bia': _profileJson('bia', 'bia'),
      },
      signedUid: 'ana',
    );
    await waitFor(() => controller.isConnected);
    server.sockets.first.add('{"event":"lobby_updated","payload":$_lobbyJson}');
    server.sockets.first.add(
      '{"event":"invite_received","payload":$_inviteJson}',
    );
    await waitFor(
      () => controller.currentLobby != null && controller.pendingInvite != null,
    );

    await controller.signOut();
    await controller.signInWithEmail('bia@x.com', 'segredo');

    expect(controller.profile!.id, 'bia');
    expect(controller.currentLobby, isNull);
    expect(controller.currentMatch, isNull);
    expect(controller.pendingInvite, isNull);
    await waitFor(() => server.authTokens.length == 2);
    expect(server.authTokens.last, 'tok:bia');
  });

  test('sair e entrar com outra conta sem perfil não traz o nick nem a cor da '
      'anterior', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    expect(controller.savedNick, 'ana');
    expect(controller.savedColor, PlayerColor.red);

    await controller.signOut();
    expect(
      await controller.signInWithEmail('bia@example.com', 'segredo'),
      isTrue,
    );

    expect(controller.sessionState, SessionState.noProfile);
    expect(controller.savedNick, isNull);
    expect(controller.savedColor, isNull);
  });

  test('conexão recusada por login encerra a sessão com a mensagem', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    await waitFor(() => controller.isConnected);

    await server.sockets.first.close(4001, 'unauthorized');
    await waitFor(() => !controller.isSignedIn);
    await waitFor(() => controller.errorMessage != null);

    expect(controller.errorMessage, 'Sua sessão expirou. Entre de novo.');
    expect(controller.profile, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.sockets.length, 1);
  });

  test('campos vazios e senhas diferentes mostram a mensagem sem chamar o '
      'Firebase', () async {
    await setUp0();
    auth.nextFailure = 'wrong-password';

    expect(await controller.signInWithEmail('', 'x'), isFalse);
    expect(controller.errorMessage, 'Preencha o e-mail e a senha.');
    controller.consumeMessages();
    expect(await controller.signInWithEmail('a@x.com', ''), isFalse);
    expect(controller.errorMessage, 'Preencha o e-mail e a senha.');
    controller.consumeMessages();
    expect(await controller.createAccount('', 'x', 'x'), isFalse);
    expect(controller.errorMessage, 'Preencha o e-mail e a senha.');
    controller.consumeMessages();
    expect(await controller.createAccount('a@x.com', 'abc123', 'abc124'), isFalse);
    expect(controller.errorMessage, 'As senhas não conferem.');

    // O Firebase não foi chamado: a falha agendada continua pendente.
    expect(auth.nextFailure, 'wrong-password');
    expect(controller.isSignedIn, isFalse);
  });

  test('falha de login mostra a mensagem e continua sem sessão', () async {
    await setUp0();
    auth.nextFailure = 'wrong-password';

    expect(await controller.signInWithEmail('a@x.com', 'errada'), isFalse);

    expect(controller.errorMessage, 'E-mail ou senha incorretos.');
    expect(controller.isSignedIn, isFalse);
    expect(controller.isLoading, isFalse);
  });

  test('esqueci minha senha sempre mostra a mesma mensagem', () async {
    await setUp0();
    const text =
        'Se existir uma conta com esse e-mail, enviamos um link para redefinir a senha.';

    await controller.sendPasswordReset('existe@x.com');
    expect(controller.infoMessage, text);
    controller.consumeMessages();
    await controller.sendPasswordReset('naoexiste@x.com');
    expect(controller.infoMessage, text);
    expect(controller.errorMessage, isNull);

    controller.consumeMessages();
    await controller.sendPasswordReset('  ');
    expect(controller.infoMessage, isNull);
    expect(controller.errorMessage, 'Preencha o e-mail e a senha.');
  });

  test('erro do login por redirecionamento aparece ao iniciar', () async {
    await setUp0(redirectError: 'Erro X');

    expect(controller.errorMessage, 'Erro X');
  });

  test('cancelar o Google não mostra erro', () async {
    await setUp0();
    auth.nextFailure = 'popup-closed-by-user';

    expect(await controller.signInWithGoogle(), isFalse);

    expect(controller.errorMessage, isNull);
    expect(controller.isSignedIn, isFalse);
    expect(controller.isLoading, isFalse);
  });

  test('trocar para um servidor sem perfil da conta limpa o perfil', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    expect(controller.profile, isNotNull);

    served.clear();
    await controller.updateServerHost(server.host);

    expect(controller.profile, isNull);
    expect(controller.isSignedIn, isTrue);
  });

  test('requisição lenta da conta anterior não vaza perfil nem partida para '
      'a conta seguinte', () async {
    await setUp0(profiles: {'ana': _profileJson('ana', 'ana')});
    auth.signedInAs('ana');
    gate = Completer<void>();

    final refresh = controller.refreshProfile();
    final single = controller.startSinglePlayer(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );
    await controller.signOut();
    // Conta nova, sem perfil.
    expect(await controller.signInWithEmail('bia@x.com', 'segredo'), isTrue);
    expect(controller.profile, isNull);

    gate!.complete();
    await refresh;
    await single;

    expect(controller.isSignedIn, isTrue);
    expect(controller.playerId, 'bia');
    expect(controller.profile, isNull);
    expect(controller.currentMatch, isNull);
  });

  test('carga de sessão lenta da conta anterior não vaza perfil', () async {
    await setUp0(profiles: {'ana': _profileJson('ana', 'ana')});
    gate = Completer<void>();

    // O login de ana fica preso na busca do perfil.
    final load = controller.signInWithEmail('ana@x.com', 'segredo');
    await waitFor(() => requests.isNotEmpty);
    await controller.signOut();
    expect(await controller.signInWithEmail('bia@x.com', 'segredo'), isTrue);

    gate!.complete();
    await load;

    expect(controller.profile, isNull);
    expect(controller.playerId, 'bia');
  });

  test('falha atrasada da conta anterior não mostra erro nem mexe no loading '
      'da conta nova', () async {
    await setUp0(profiles: {'bia': _profileJson('bia', 'bia')});
    auth.signedInAs('ana');
    gate = Completer<void>();
    anaFails = true;
    final single = controller.startSinglePlayer(
      secretMode: SecretMode.random,
      range: NumberRange.r100,
    );
    final sync = controller.syncProfile(nick: 'ana', color: PlayerColor.red);
    await controller.signOut();

    biaGate = Completer<void>();
    final bia = controller.signInWithEmail('bia@x.com', 'segredo');
    await waitFor(() => controller.isLoading);

    gate!.complete();
    expect(await single, isFalse);
    expect(await sync, isFalse);

    expect(controller.errorMessage, isNull);
    expect(controller.isLoading, isTrue);

    biaGate!.complete();
    expect(await bia, isTrue);
    expect(controller.isLoading, isFalse);
    expect(controller.errorMessage, isNull);
  });

  test('login atrasado da conta anterior devolve false e não mexe no loading '
      'da conta nova', () async {
    await setUp0(
      profiles: {
        'ana': _profileJson('ana', 'ana'),
        'bia': _profileJson('bia', 'bia'),
      },
    );
    gate = Completer<void>();
    final ana = controller.signInWithEmail('ana@x.com', 'segredo');
    await waitFor(() => requests.isNotEmpty);
    await controller.signOut();

    biaGate = Completer<void>();
    final bia = controller.signInWithEmail('bia@x.com', 'segredo');
    await waitFor(() => requests.length >= 2);

    gate!.complete();
    expect(await ana, isFalse);
    expect(controller.isLoading, isTrue);

    biaGate!.complete();
    expect(await bia, isTrue);
    expect(controller.isLoading, isFalse);
    expect(controller.profile!.id, 'bia');
  });

  group('sessão não carregada não é "sem perfil"', () {
    test('/me fora do ar (503) no login devolve false, mostra o erro e entrar '
        'de novo tenta outra vez', () async {
      await setUp0(profiles: {'ana': _profileJson('ana', 'ana')});
      meFails = 503;

      expect(
        await controller.signInWithEmail('ana@example.com', 'segredo'),
        isFalse,
      );

      expect(controller.isSignedIn, isTrue);
      expect(controller.sessionState, SessionState.notLoaded);
      expect(controller.profile, isNull);
      expect(controller.errorMessage, 'Servidor indisponível. Tente de novo.');
      expect(controller.isLoading, isFalse);

      meFails = null;
      expect(
        await controller.signInWithEmail('ana@example.com', 'segredo'),
        isTrue,
      );
      expect(controller.sessionState, SessionState.ready);
      expect(controller.profile!.nick, 'ana');
    });

    test('/me sem resposta (rede, prazo) também não conta como sem perfil',
        () async {
      await setUp0();
      meThrows = true;

      expect(
        await controller.signInWithEmail('ana@example.com', 'segredo'),
        isFalse,
      );

      expect(controller.sessionState, SessionState.notLoaded);
      expect(controller.errorMessage, isNotNull);
      expect(controller.isLoading, isFalse);
    });

    for (final status in [400, 500, 503]) {
      test('/me 404 com id antigo e /me/migrate com $status não conta como '
          'sem perfil e guarda o id', () async {
        await setUp0(prefs: {'rn_player_id': 'velho-1'});
        migrateFails = status;

        expect(
          await controller.signInWithEmail('ana@example.com', 'segredo'),
          isFalse,
        );

        expect(controller.sessionState, SessionState.notLoaded);
        expect(
          controller.errorMessage,
          'Não foi possível salvar agora. Tente de novo.',
        );
        expect((await LocalStorage.init()).legacyPlayerId, 'velho-1');

        // O servidor volta: o perfil antigo é recuperado.
        migrateFails = null;
        migrateJson = _profileJson('ana', 'Antiga');
        expect(
          await controller.signInWithEmail('ana@example.com', 'segredo'),
          isTrue,
        );
        expect(controller.sessionState, SessionState.ready);
        expect(controller.profile!.nick, 'Antiga');
        expect((await LocalStorage.init()).legacyPlayerId, isNull);
      });
    }

    test('/me/migrate 404 sem perfil antigo confirma que não há perfil',
        () async {
      await setUp0(prefs: {'rn_player_id': 'velho-1'});

      expect(
        await controller.signInWithEmail('ana@example.com', 'segredo'),
        isTrue,
      );

      expect(controller.sessionState, SessionState.noProfile);
      expect(controller.errorMessage, isNull);
    });

    test('404 do /me/migrate com outro texto não confirma nada', () async {
      await setUp0(prefs: {'rn_player_id': 'velho-1'});
      migrateFails = 404;

      expect(
        await controller.signInWithEmail('ana@example.com', 'segredo'),
        isFalse,
      );

      expect(controller.sessionState, SessionState.notLoaded);
    });

    test('sessão guardada com o servidor fora do ar: tentar de novo carrega '
        'quando ele volta', () async {
      await setUp0(
        profiles: {'ana': _profileJson('ana', 'ana')},
        signedUid: 'ana',
        meFailStatus: 503,
      );
      expect(controller.sessionState, SessionState.notLoaded);

      controller.consumeMessages();
      expect(await controller.reloadSession(), isFalse);
      expect(controller.sessionState, SessionState.notLoaded);
      expect(controller.errorMessage, 'Servidor indisponível. Tente de novo.');
      expect(controller.isLoading, isFalse);

      meFails = null;
      expect(await controller.reloadSession(), isTrue);
      expect(controller.sessionState, SessionState.ready);
      expect(controller.profile!.nick, 'ana');
      expect(controller.isLoading, isFalse);
    });

    test('syncProfile tenta recuperar o perfil antigo antes de criar outro',
        () async {
      await setUp0(prefs: {'rn_player_id': 'velho-1'});
      await controller.signInWithEmail('ana@example.com', 'segredo');
      expect(controller.sessionState, SessionState.noProfile);

      // O perfil antigo ficou disponível depois (ex.: importado agora).
      migrateJson = _profileJson('ana', 'Antiga');
      expect(
        await controller.syncProfile(nick: 'Outro', color: PlayerColor.blue),
        isTrue,
      );

      expect(controller.profile!.nick, 'Antiga');
      expect(controller.sessionState, SessionState.ready);
      expect(
        requests.where((r) => r.url.path == '/me' && r.method == 'POST'),
        isEmpty,
      );
      expect((await LocalStorage.init()).legacyPlayerId, isNull);
    });

    test('syncProfile com /me/migrate falhando não cria outro perfil',
        () async {
      await setUp0(prefs: {'rn_player_id': 'velho-1'});
      await controller.signInWithEmail('ana@example.com', 'segredo');
      migrateFails = 503;

      expect(
        await controller.syncProfile(nick: 'Outro', color: PlayerColor.blue),
        isFalse,
      );

      expect(controller.profile, isNull);
      expect(
        controller.errorMessage,
        'Não foi possível salvar agora. Tente de novo.',
      );
      expect(
        requests.where((r) => r.url.path == '/me' && r.method == 'POST'),
        isEmpty,
      );
      expect((await LocalStorage.init()).legacyPlayerId, 'velho-1');
      expect(controller.isLoading, isFalse);
    });

    test('syncProfile com 404 confirmado do /me/migrate cria o perfil',
        () async {
      await setUp0(prefs: {'rn_player_id': 'velho-1'});
      await controller.signInWithEmail('ana@example.com', 'segredo');

      expect(
        await controller.syncProfile(nick: 'Nova', color: PlayerColor.blue),
        isTrue,
      );

      expect(controller.profile!.nick, 'Nova');
      expect(
        requests.where((r) => r.url.path == '/me' && r.method == 'POST'),
        hasLength(1),
      );
    });
  });

  test('salvar o nick com o login vencido (401) encerra a sessão com a '
      'mensagem de sessão expirada', () async {
    await setUp0();
    await controller.signInWithEmail('ana@example.com', 'segredo');
    expect(controller.sessionState, SessionState.noProfile);
    saveFails = 401;

    expect(
      await controller.syncProfile(nick: 'Ana', color: PlayerColor.blue),
      isFalse,
    );

    expect(controller.isSignedIn, isFalse);
    expect(auth.currentUser, isNull);
    expect(controller.errorMessage, GameController.sessionExpiredMessage);
    expect(controller.isLoading, isFalse);
  });

  test('erro inesperado no login ou no "Esqueci minha senha" não deixa o '
      'loading preso', () async {
    await setUp0();
    auth.nextError = StateError('erro inesperado');

    expect(
      await controller.signInWithEmail('ana@example.com', 'segredo'),
      isFalse,
    );
    expect(controller.isLoading, isFalse);
    expect(
      controller.errorMessage,
      'Não foi possível entrar agora. Tente de novo.',
    );

    auth.nextError = StateError('erro inesperado');
    await controller.sendPasswordReset('ana@example.com');
    expect(controller.isLoading, isFalse);
    expect(controller.infoMessage, isNull);
  });

  test('conexão fechada com 4002 (conferência indisponível) reconecta sem '
      'encerrar a sessão', () async {
    await setUp0(
      profiles: {'ana': _profileJson('ana', 'ana')},
      signedUid: 'ana',
    );
    await waitFor(() => controller.isConnected);

    await server.sockets.first.close(4002, 'unavailable');

    await waitFor(
      () => server.sockets.length == 2 && server.authTokens.length == 2,
      timeout: const Duration(seconds: 5),
    );
    expect(controller.isSignedIn, isTrue);
    expect(controller.profile, isNotNull);
    expect(controller.errorMessage, isNull);
    expect(server.authTokens.last, 'tok:ana');
  });
}
