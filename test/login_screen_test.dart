import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/auth/login_screen.dart';
import 'package:guess_the_number/features/dashboard/dashboard_screen.dart';
import 'package:guess_the_number/features/onboarding/profile_setup_screen.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_ws_server.dart';

const _profileJson =
    '{"id":"ana","nick":"Ana","color":"red","wins":1,"losses":2,"totalXp":10,"isOnline":false}';

void main() {
  setUp(() => SafeRiveAsset.useFallbackInTests = true);
  tearDown(() => SafeRiveAsset.useFallbackInTests = false);

  late FakeAuthService auth;
  late GameController controller;
  late FakeWsServer server;

  /// Status de falha do `GET /me` (null = responde normalmente).
  int? meFails;

  /// Contas que nunca têm perfil, mesmo com `withProfile`.
  final noProfile = <String>{};

  /// Status de falha do `POST /me` (null = responde normalmente).
  int? saveFails;

  /// [withProfile]: o servidor devolve perfil para `/me`; senão, 404.
  /// [meFailStatus]: o `GET /me` começa falhando com esse status.
  Future<void> build(
    WidgetTester tester, {
    bool withProfile = true,
    String? signedUid,
    int? meFailStatus,
    // O painel tem um estouro antigo em 360 px (fora desta tarefa): os testes
    // que chegam até ele usam uma tela maior.
    bool narrow = true,
  }) async {
    meFails = meFailStatus;
    noProfile.clear();
    saveFails = null;
    tester.view.physicalSize = narrow ? const Size(360, 800) : const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Servidor de WebSocket de verdade: conectar e desconectar fazem I/O real,
    // que o relógio falso do testWidgets não avança.
    server = (await tester.runAsync(FakeWsServer.start))!;
    addTearDown(() async => tester.runAsync(server.close));
    final host = server.host;
    SharedPreferences.setMockInitialValues({'rn_server_host': host});
    auth = FakeAuthService();
    if (signedUid != null) auth.signedInAs(signedUid);
    controller = GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(
        host: host,
        idToken: auth.idToken,
        httpClient: MockClient((request) async {
          if (request.url.path == '/me' && meFails != null) {
            return http.Response(
              '{"error":"Servidor indisponível. Tente de novo."}',
              meFails!,
            );
          }
          if (request.url.path == '/me' &&
              request.method == 'POST' &&
              saveFails != null) {
            return http.Response('{"error":"Faça login."}', saveFails!);
          }
          final uid = (request.headers['authorization'] ?? '')
              .replaceFirst('Bearer tok:', '');
          if (request.url.path == '/me' &&
              withProfile &&
              !noProfile.contains(uid)) {
            return http.Response(_profileJson, 200);
          }
          if (request.url.path == '/me') {
            return http.Response('{"error":"Perfil não encontrado."}', 404);
          }
          return http.Response('{"status":"ok"}', 200);
        }),
      ),
      wsClient: WsClient(idToken: auth.idToken),
      auth: auth,
    );
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();
  }

  Future<void> openLogin(WidgetTester tester) async {
    await tester.tap(find.text('ENTRAR NO JOGO'));
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSubmit(
    WidgetTester tester, {
    String email = 'ana@x.com',
    String password = 'segredo',
  }) async {
    await tester.enterText(find.byKey(const Key('login-email')), email);
    await tester.enterText(find.byKey(const Key('login-password')), password);
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('sem sessão, ENTRAR NO JOGO abre a tela de login',
      (tester) async {
    await build(tester);
    await openLogin(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byKey(const Key('login-email')), findsOneWidget);
    expect(find.byKey(const Key('login-password')), findsOneWidget);
    expect(find.byKey(const Key('login-password-confirm')), findsNothing);
    expect(find.text('ENTRAR'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget); // título
    expect(find.text('Criar conta'), findsOneWidget); // alternar
    expect(find.text('Esqueci minha senha'), findsOneWidget);
    expect(find.text('Entrar com Google'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('entrar com perfil vai ao painel', (tester) async {
    await build(tester, narrow: false);
    await openLogin(tester);
    await fillAndSubmit(tester);

    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Meu Painel'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('a 360 px o título do painel não é cortado e Sair é só ícone',
      (tester) async {
    await build(tester, signedUid: 'ana'); // narrow: 360 px
    await openLogin(tester);
    expect(find.byType(DashboardScreen), findsOneWidget);

    // A fonte dos testes (Ahem) é bem mais larga que a real, então não dá para
    // checar reticências; checa que o título ganhou espaço (antes: largura 0).
    final render = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Meu Painel'),
      ),
    );
    expect(render.size.width, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byKey(const Key('dashboard-sign-out'))),
        const Size(48, 48));
    expect(find.widgetWithIcon(IconButton, Icons.logout_rounded),
        findsOneWidget);
    expect(find.text('Sair'), findsNothing);

    await tester.tap(find.byKey(const Key('dashboard-sign-out')));
    await tester.runAsync(() => waitFor(() => !controller.isConnected));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    controller.dispose();
  });

  testWidgets('entrar sem perfil vai à escolha de nick e cor', (tester) async {
    await build(tester, withProfile: false);
    await openLogin(tester);
    await fillAndSubmit(tester);

    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Crie seu Jogador'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('servidor fora do ar no login: fica no login com o erro e '
      'entrar de novo tenta outra vez', (tester) async {
    await build(tester, withProfile: false, meFailStatus: 503);
    await openLogin(tester);
    await fillAndSubmit(tester, email: 'ana@example.com');

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('Servidor indisponível. Tente de novo.'), findsOneWidget);
    expect(controller.sessionState, SessionState.notLoaded);

    // O servidor volta: o mesmo botão tenta de novo.
    meFails = null;
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    controller.dispose();
  });

  testWidgets('sessão guardada com o servidor fora do ar: ENTRAR NO JOGO '
      'tenta de novo e não abre a tela de nick', (tester) async {
    await build(
      tester,
      withProfile: false,
      signedUid: 'ana',
      meFailStatus: 503,
    );
    expect(controller.sessionState, SessionState.notLoaded);

    await tester.tap(find.text('ENTRAR NO JOGO'));
    // A tela inicial anima sem parar: pumpAndSettle não termina.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Servidor indisponível. Tente de novo.'), findsOneWidget);
    expect(controller.isSignedIn, isTrue);

    meFails = null;
    await tester.tap(find.text('ENTRAR NO JOGO'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(controller.sessionState, SessionState.noProfile);
    controller.dispose();
  });

  testWidgets('trocar de conta: a tela de nick da conta nova vem vazia e com '
      'a cor padrão', (tester) async {
    await build(tester, signedUid: 'ana', narrow: false);
    noProfile.add('bia');
    expect(controller.savedNick, 'Ana');
    await openLogin(tester);
    expect(find.byType(DashboardScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('dashboard-sign-out')));
    await tester.runAsync(() => waitFor(() => !controller.isConnected));
    await tester.pumpAndSettle();
    await fillAndSubmit(tester, email: 'bia@example.com');

    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    final nick = tester.widget<TextField>(find.byType(TextField));
    expect(nick.controller!.text, isEmpty);
    final selected = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((chip) => chip.selected)
        .single;
    expect((selected.label as Text).data, PlayerColor.blue.labelPt);
    controller.dispose();
  });

  testWidgets('criar conta com senhas diferentes mostra As senhas não conferem.',
      (tester) async {
    await build(tester);
    await openLogin(tester);

    await tester.tap(find.byKey(const Key('login-toggle-mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-password-confirm')), findsOneWidget);
    expect(find.text('CRIAR CONTA'), findsOneWidget);
    expect(find.text('Já tenho conta'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-email')), 'ana@x.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'segredo');
    await tester.enterText(
      find.byKey(const Key('login-password-confirm')),
      'outra',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('As senhas não conferem.'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);

    // A mensagem não acompanha o usuário ao trocar de modo.
    await tester.tap(find.byKey(const Key('login-toggle-mode')));
    await tester.pumpAndSettle();
    expect(find.text('As senhas não conferem.'), findsNothing);
    controller.dispose();
  });

  testWidgets('Entrar com Google cancelado não mostra erro', (tester) async {
    await build(tester);
    await openLogin(tester);

    auth.nextFailure = 'popup-closed-by-user';
    await tester.tap(find.byKey(const Key('login-google')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(controller.errorMessage, isNull);
    expect(find.text('Não foi possível entrar agora. Tente de novo.'),
        findsNothing);
    controller.dispose();
  });

  testWidgets('Google em endereço não autorizado mostra a mensagem do endereço',
      (tester) async {
    await build(tester);
    await openLogin(tester);

    auth.nextFailure = 'unauthorized-domain';
    await tester.tap(find.byKey(const Key('login-google')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Entrar com Google ainda não funciona neste endereço. Use e-mail e senha.',
      ),
      findsOneWidget,
    );
    controller.dispose();
  });

  testWidgets('Sair volta à tela de login e encerra a sessão', (tester) async {
    await build(tester, signedUid: 'ana', narrow: false);
    await openLogin(tester);
    expect(find.byType(DashboardScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('dashboard-sign-out')));
    await tester.runAsync(() => waitFor(() => !controller.isConnected));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
    expect(auth.currentUser, isNull);
    expect(controller.isSignedIn, isFalse);
    expect(controller.profile, isNull);

    // Voltar da tela de login leva só à tela inicial (uma única tela de login).
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    // A tela inicial anima sem parar: pumpAndSettle não termina.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('ENTRAR NO JOGO'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('sessão expirada volta à tela de login com a mensagem',
      (tester) async {
    await build(tester, signedUid: 'ana', narrow: false);
    await openLogin(tester);
    expect(find.byType(DashboardScreen), findsOneWidget);

    // O servidor recusa o login do WebSocket (4001).
    await tester.runAsync(() async {
      await waitFor(() => controller.isConnected);
      await server.sockets.first.close(4001, 'unauthorized');
      await waitFor(() => !controller.isSignedIn);
      await waitFor(() => controller.errorMessage != null);
    });
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
    expect(find.text('Sua sessão expirou. Entre de novo.'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    // A tela inicial anima sem parar: pumpAndSettle não termina.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginScreen), findsNothing);
    controller.dispose();
  });

  /// Abre o painel (já com sessão), entra no modo [cardTitle] e deixa o
  /// servidor recusar o login do WebSocket (4001).
  Future<void> expireIn(WidgetTester tester, String cardTitle) async {
    await build(tester, signedUid: 'ana', narrow: false);
    await openLogin(tester);
    await tester.ensureVisible(find.text(cardTitle));
    await tester.tap(find.text(cardTitle));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await waitFor(() => controller.isConnected);
      await server.sockets.first.close(4001, 'unauthorized');
      await waitFor(() => !controller.isSignedIn);
    });
    await tester.pumpAndSettle();
  }

  void expectOnlyLoginWithExpiredMessage(WidgetTester tester) {
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Sua sessão expirou. Entre de novo.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('Sem conexão'), findsNothing);
  }

  testWidgets('sessão expirada na sala multiplayer mostra a mensagem no login',
      (tester) async {
    await expireIn(tester, 'Multiplayer (2 a 5 Jogadores)');

    expectOnlyLoginWithExpiredMessage(tester);
    // Nada ficou pendente para a próxima sessão e o servidor não recebeu
    // "sair da sala" (a conexão já estava fechada).
    expect(server.received.where((m) => m['action'] == 'leave_lobby'), isEmpty);
    expect(controller.errorMessage, 'Sua sessão expirou. Entre de novo.');
    controller.dispose();
  });

  testWidgets('sessão expirada no Single Player mostra a mensagem no login',
      (tester) async {
    await expireIn(tester, 'Single Player');

    expectOnlyLoginWithExpiredMessage(tester);
    controller.dispose();
  });

  testWidgets('sem perfil: Sair na tela de nick volta a uma única tela de '
      'login e encerra a sessão', (tester) async {
    await build(tester, withProfile: false, signedUid: 'ana');
    expect(controller.sessionState, SessionState.noProfile);
    await openLogin(tester);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile-sign-out')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(auth.currentUser, isNull);
    expect(controller.isSignedIn, isFalse);

    // Voltar da tela de login leva só à tela inicial (uma única tela de login).
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    // A tela inicial anima sem parar: pumpAndSettle não termina.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('ENTRAR NO JOGO'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('editar o perfil (pelo painel) não mostra Sair na tela de nick',
      (tester) async {
    await build(tester, signedUid: 'ana', narrow: false);
    await openLogin(tester);
    await tester.tap(find.byTooltip('Trocar Nick ou Cor'));
    await tester.pumpAndSettle();

    expect(find.text('Editar Perfil'), findsOneWidget);
    expect(find.byKey(const Key('profile-sign-out')), findsNothing);
    controller.dispose();
  });

  testWidgets('sessão expirada ao salvar o nick volta ao login com a '
      'mensagem (a tela de nick não a consome)', (tester) async {
    await build(tester, withProfile: false, signedUid: 'ana');
    await openLogin(tester);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);

    saveFails = 401;
    await tester.enterText(find.byType(TextField), 'Ana');
    await tester.ensureVisible(find.text('IR PARA O PAINEL'));
    await tester.tap(find.text('IR PARA O PAINEL'));
    await tester.pumpAndSettle();

    expect(controller.isSignedIn, isFalse);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expectOnlyLoginWithExpiredMessage(tester);
    controller.dispose();
  });

  testWidgets('tela de login cabe em 360 px sem estouro', (tester) async {
    await build(tester);
    await openLogin(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('login-toggle-mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-password-confirm')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Com uma mensagem visível também não estoura.
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Preencha o e-mail e a senha.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final title = tester.widget<Text>(
      find.descendant(
        of: find.byType(LoginScreen),
        matching: find.text('Criar conta').first,
      ),
    );
    expect(title.style?.fontFamily, 'LilitaOne');
    controller.dispose();
  });
}
