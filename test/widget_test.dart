import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/config/app_config.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/theme/app_palette.dart';
import 'package:guess_the_number/core/widgets/reconnecting_banner.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/dashboard/dashboard_screen.dart';
import 'package:guess_the_number/features/game/game_screen.dart';
import 'package:guess_the_number/features/lobby/lobby_screen.dart';
import 'package:guess_the_number/features/onboarding/profile_setup_screen.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';

void main() {
  setUp(() {
    SafeRiveAsset.useFallbackInTests = true;
  });

  tearDown(() {
    SafeRiveAsset.useFallbackInTests = false;
  });

  test('LevelProgress no app reflete Lvl 1..29 (100 XP) e Lvl 30 (400 XP)', () {
    expect(LevelProgress.fromTotalXp(0).level, 1);
    expect(LevelProgress.fromTotalXp(2800).level, 29);
    expect(LevelProgress.fromTotalXp(2800).xpRequiredForNextLevel, 400);
    expect(LevelProgress.fromTotalXp(3199).level, 29);
    expect(LevelProgress.fromTotalXp(3200).level, 30);
    expect(LevelProgress.fromTotalXp(3200).isMaxLevel, isTrue);
  });

  testWidgets('ReconnectingBanner aparece só quando visível', (tester) async {
    Widget screen({required bool visible}) => MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Partida'),
              bottom: ReconnectingBanner(visible: visible),
            ),
          ),
        );

    await tester.pumpWidget(screen(visible: true));
    expect(find.text('Reconectando ao servidor…'), findsOneWidget);

    await tester.pumpWidget(screen(visible: false));
    expect(find.text('Reconectando ao servidor…'), findsNothing);
  });

  testWidgets('LobbyScreen volta ao painel quando a sala some sem o jogador pedir',
      (tester) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final controller = _LobbyTestController(await LocalStorage.init());
    await controller.initialize();
    controller.lobby = const LobbyRoom(
      matchId: 'L1',
      hostId: 'p1',
      secretMode: SecretMode.random,
      maxRange: 100,
      players: [
        MatchPlayer(
          playerId: 'p1',
          nick: 'Maxuel',
          color: PlayerColor.blue,
          isHost: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => LobbyScreen(
                  controller: controller,
                  mode: GameType.multiplayer,
                  onMatchStarted: () {},
                ),
              ),
            ),
            child: const Text('PAINEL'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('PAINEL'));
    await tester.pumpAndSettle();
    expect(find.text('Sala Multiplayer'), findsOneWidget);

    controller.setLobby(null);
    await tester.pumpAndSettle();

    expect(find.text('Sala Multiplayer'), findsNothing);
    expect(find.text('PAINEL'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('voltar manualmente da sala não fecha também o painel',
      (tester) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final controller = _LobbyTestController(await LocalStorage.init());
    await controller.initialize();
    controller.lobby = const LobbyRoom(
      matchId: 'L1',
      hostId: 'p1',
      secretMode: SecretMode.random,
      maxRange: 100,
      players: [
        MatchPlayer(
          playerId: 'p1',
          nick: 'Maxuel',
          color: PlayerColor.blue,
          isHost: true,
        ),
      ],
    );

    Widget pushButton(String label, WidgetBuilder next) => Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: next)),
              child: Text(label),
            ),
          ),
        );

    await tester.pumpWidget(
      MaterialApp(
        home: pushButton(
          'INICIO',
          (_) => pushButton(
            'PAINEL',
            (_) => LobbyScreen(
              controller: controller,
              mode: GameType.multiplayer,
              onMatchStarted: () {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('INICIO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAINEL'));
    await tester.pumpAndSettle();
    expect(find.text('Sala Multiplayer'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('PAINEL'), findsOneWidget);
    controller.dispose();
  });

  group('painel não empilha telas a cada atualização', () {
    const match = MatchState(
      matchId: 'm1',
      hostId: 'p1',
      gameType: GameType.multiplayer,
      secretMode: SecretMode.random,
      maxRange: 100,
      status: MatchStatus.inProgress,
      players: [
        MatchPlayer(playerId: 'p1', nick: 'Maxuel', color: PlayerColor.blue),
        MatchPlayer(playerId: 'p2', nick: 'Bia', color: PlayerColor.red),
      ],
    );
    const finishedMatch = MatchState(
      matchId: 'm0',
      hostId: 'p1',
      gameType: GameType.multiplayer,
      secretMode: SecretMode.random,
      maxRange: 100,
      status: MatchStatus.finished,
      players: [
        MatchPlayer(playerId: 'p1', nick: 'Maxuel', color: PlayerColor.blue),
        MatchPlayer(playerId: 'p2', nick: 'Bia', color: PlayerColor.red),
      ],
    );
    const lobby = LobbyRoom(
      matchId: 'L1',
      hostId: 'p2',
      secretMode: SecretMode.random,
      maxRange: 100,
      players: [
        MatchPlayer(playerId: 'p2', nick: 'Bia', color: PlayerColor.red),
        MatchPlayer(playerId: 'p1', nick: 'Maxuel', color: PlayerColor.blue),
      ],
    );

    Future<_DashboardTestController> pumpDashboard(
      WidgetTester tester, {
      required VoidCallback Function(BuildContext) onOpenGame,
      required VoidCallback Function(BuildContext) onOpenLobby,
    }) async {
      SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
      final controller = _DashboardTestController(await LocalStorage.init());
      await controller.initialize();
      final observer = RouteObserver<ModalRoute<void>>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: Builder(
            builder: (context) => DashboardScreen(
              controller: controller,
              routeObserver: observer,
              onEditProfile: () {},
              onStartSinglePlayer: () {},
              onStartMultiplayer: () {},
              onOpenLobby: onOpenLobby(context),
              onOpenGame: onOpenGame(context),
              onSignOut: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      return controller;
    }

    VoidCallback Function(BuildContext) pushPage(String label) =>
        (context) => () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(body: Text(label)),
              ),
            );

    testWidgets('partida em andamento abre UMA tela de jogo', (tester) async {
      final controller = await pumpDashboard(
        tester,
        onOpenGame: pushPage('TELA DE JOGO'),
        onOpenLobby: pushPage('TELA DE SALA'),
      );

      controller.match = match;
      for (var i = 0; i < 4; i++) {
        controller.notifyListeners(); // ex.: palpites, troca de turno...
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.text('TELA DE JOGO', skipOffstage: false), findsOneWidget);
      controller.dispose();
    });

    testWidgets('sala aberta por convite abre UMA tela de sala', (tester) async {
      final controller = await pumpDashboard(
        tester,
        onOpenGame: pushPage('TELA DE JOGO'),
        onOpenLobby: pushPage('TELA DE SALA'),
      );

      controller.lobby = lobby;
      for (var i = 0; i < 4; i++) {
        controller.notifyListeners(); // ex.: alguém entra na sala
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.text('TELA DE SALA', skipOffstage: false), findsOneWidget);
      controller.dispose();
    });

    testWidgets('partida terminada não reabre o resultado; a sala nova abre',
        (tester) async {
      final controller = await pumpDashboard(
        tester,
        onOpenGame: pushPage('TELA DE JOGO'),
        onOpenLobby: pushPage('TELA DE SALA'),
      );

      // Saiu do resultado pelo "voltar" do sistema (partida ficou guardada)
      // e depois aceitou um convite para uma sala nova.
      controller.match = finishedMatch;
      controller.lobby = lobby;
      controller.notifyListeners();
      await tester.pumpAndSettle();

      expect(find.text('TELA DE SALA', skipOffstage: false), findsOneWidget);
      expect(find.text('TELA DE JOGO', skipOffstage: false), findsNothing);
      controller.dispose();
    });

    testWidgets('ao voltar ao painel abre a sala que chegou em outra tela',
        (tester) async {
      final controller = await pumpDashboard(
        tester,
        onOpenGame: pushPage('TELA DE JOGO'),
        onOpenLobby: pushPage('TELA DE SALA'),
      );
      // Jogador está em outra tela (ex.: editando o perfil).
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('PERFIL'))),
      );
      await tester.pumpAndSettle();

      controller.lobby = lobby; // convite aceito enquanto estava no perfil
      controller.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('TELA DE SALA', skipOffstage: false), findsNothing);

      navigator.pop(); // volta ao painel
      await tester.pumpAndSettle();

      expect(find.text('TELA DE SALA', skipOffstage: false), findsOneWidget);
      controller.dispose();
    });

    testWidgets('sala e partida no mesmo instante abrem só a partida',
        (tester) async {
      final controller = await pumpDashboard(
        tester,
        onOpenGame: pushPage('TELA DE JOGO'),
        onOpenLobby: pushPage('TELA DE SALA'),
      );

      controller.lobby = lobby; // lobby_updated
      controller.notifyListeners();
      controller.lobby = null; // match_state logo em seguida (mesmo quadro)
      controller.match = match;
      controller.notifyListeners();
      await tester.pumpAndSettle();

      expect(find.text('TELA DE JOGO', skipOffstage: false), findsOneWidget);
      expect(find.text('TELA DE SALA', skipOffstage: false), findsNothing);
      controller.dispose();
    });
  });

  test('a paleta mapeia todas as 6 cores do jogo', () {
    expect(PlayerColor.values.length, 6);
    for (final color in PlayerColor.values) {
      expect(AppPalette.dark.playerFill(color), isA<Color>());
    }
  });

  Future<GameController> homeController({AppConfig config = const AppConfig()}) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    return GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(
        host: config.serverUrl ?? '127.0.0.1:8080',
        idToken: () async => 'tok:p1',
        httpClient: MockClient((_) async => http.Response('{"status":"ok"}', 200)),
      ),
      wsClient: WsClient(idToken: () async => 'tok:p1'),
      auth: FakeAuthService()..signedInAs('p1'),
      config: config,
    );
  }

  testWidgets('publicado, a tela inicial não mostra campo, texto nem indicador de servidor',
      (tester) async {
    final controller = await homeController(
      config: const AppConfig(serverUrl: 'https://x.onrender.com'),
    );
    await controller.initialize();
    expect(controller.isPublished, isTrue);

    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();

    expect(find.text('ENTRAR NO JOGO'), findsOneWidget);
    expect(find.textContaining('Servidor'), findsNothing);
    expect(find.byIcon(Icons.settings_rounded), findsNothing);
    expect(find.byIcon(Icons.circle), findsNothing);
    controller.dispose();
  });

  test('publicado, o endereço salvo é ignorado e a troca não tem efeito', () async {
    final controller = await homeController(
      config: const AppConfig(serverUrl: 'https://x.onrender.com'),
    );
    await controller.updateServerHost('192.168.1.15:8080');
    expect(controller.serverHost, 'https://x.onrender.com');
    controller.dispose();
  });

  testWidgets('sem SERVER_URL, a tela inicial continua mostrando o servidor local',
      (tester) async {
    final controller = await homeController();
    await controller.initialize();
    expect(controller.isPublished, isFalse);

    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();

    expect(find.textContaining('Servidor: '), findsOneWidget);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Servidor Local (Wi-Fi)'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('Tela inicial: título numa linha e botão com a fonte do jogo',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final storage = await LocalStorage.init();
    final controller = GameController(
      storage: storage,
      apiClient: ApiClient(
        host: '127.0.0.1:8080', idToken: () async => 'tok:p1',
        httpClient: MockClient((_) async => http.Response('{}', 404)),
      ),
      wsClient: WsClient(idToken: () async => 'tok:p1'),
      auth: FakeAuthService()..signedInAs('p1'),
    );
    await controller.initialize();

    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();

    final title = find.text('GUESS THE NUMBER');
    final titleWidget = tester.widget<Text>(title);
    expect(titleWidget.maxLines, 1);
    expect(titleWidget.style?.fontFamily, 'LilitaOne');
    expect(
      find.ancestor(of: title, matching: find.byType(FittedBox)),
      findsOneWidget,
    );

    final buttonLabel = tester.widget<RichText>(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'ENTRAR NO JOGO'),
        matching: find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == 'ENTRAR NO JOGO',
        ),
      ),
    );
    expect(buttonLabel.text.style?.fontFamily, 'LilitaOne');
    expect(buttonLabel.text.style?.fontWeight, isNot(FontWeight.bold));
    expect(tester.takeException(), isNull);
    controller.dispose();
  });

  testWidgets('Fluxo de telas principais compila e renderiza sem erros',
      (tester) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final storage = await LocalStorage.init();
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/me') {
        return http.Response(
          '{"id":"p1","nick":"Maxuel","color":"blue","wins":3,"losses":1,"matchesPlayed":4,"totalXp":30,"levelProgress":{"level":1,"xpInCurrentLevel":30,"xpRequiredForNextLevel":100,"isMaxLevel":false},"isOnline":true}',
          200,
        );
      }
      if (request.url.path == '/health') {
        return http.Response('{"status":"ok"}', 200);
      }
      if (request.url.path == '/matches/single') {
        return http.Response(
          '{"matchId":"m1","hostId":"p1","gameType":"singlePlayer","secretMode":"random","maxRange":150,"status":"inProgress","currentTurnPlayerId":"p1","winnerId":null,"players":[{"playerId":"p1","nick":"Maxuel","color":"blue","isBot":false,"isHost":true,"hasChosenSecret":true,"isEliminated":false,"secretNumber":42},{"playerId":"bot1","nick":"Bot Random","color":"red","isBot":true,"isHost":false,"hasChosenSecret":true,"isEliminated":false}],"history":[],"xpGainedByPlayer":{}}',
          200,
        );
      }
      return http.Response('{"error":"not found"}', 404);
    });

    final controller = GameController(
      storage: storage,
      apiClient: ApiClient(host: '127.0.0.1:8080', idToken: () async => 'tok:p1', httpClient: mockHttp),
      wsClient: WsClient(idToken: () async => 'tok:p1'),
      auth: FakeAuthService()..signedInAs('p1'),
    );
    await controller.initialize();

    // 1. App raiz (HomeSplashScreen com dotLottie)
    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();
    expect(find.text('GUESS THE NUMBER'), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Guess the number',
    );
    expect(find.text('ENTRAR NO JOGO'), findsOneWidget);

    // 2. ProfileSetupScreen
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupScreen(
          controller: controller,
          onSaved: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Crie seu Jogador'), findsOneWidget);
    for (final color in PlayerColor.values) {
      expect(find.text(color.labelPt), findsOneWidget);
    }

    // 3. DashboardScreen
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          onEditProfile: () {},
          onStartSinglePlayer: () {},
          onStartMultiplayer: () {},
          onOpenLobby: () {},
          onOpenGame: () {},
          onSignOut: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Meu Painel'), findsOneWidget);
    expect(find.text('Maxuel'), findsOneWidget);
    expect(find.text('Nível 1 / 30'), findsOneWidget);

    // 4. LobbyScreen (Single Player) -> inicia partida e testa GameScreen
    var started = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LobbyScreen(
          controller: controller,
          mode: GameType.singlePlayer,
          onMatchStarted: () => started = true,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Configurar Single Player'), findsOneWidget);
    expect(find.text('1 - 150'), findsOneWidget);
    expect(find.text('1 - 300'), findsOneWidget);

    await tester.tap(find.text('JOGAR CONTRA O BOT'));
    await tester.pumpAndSettle();
    expect(started, isTrue);

    // 5. GameScreen com partida ativa
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          controller: controller,
          onExitToDashboard: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('SUA VEZ DE CHUTAR!'), findsOneWidget);
    expect(find.text('Seu Nº: 42'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('Single Player: desligar cartas envia cardsEnabled false',
      (tester) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final controller = _RecordingController(await LocalStorage.init());
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: LobbyScreen(
          controller: controller,
          mode: GameType.singlePlayer,
          onMatchStarted: () {},
        ),
      ),
    );
    expect(find.text('Cartas especiais'), findsOneWidget);

    await tester.tap(find.text('Desligadas'));
    await tester.pump();
    await tester.tap(find.text('JOGAR CONTRA O BOT'));
    await tester.pump();

    expect(controller.singleCardsEnabled, [false]);
    controller.dispose();
  });

  testWidgets('Sala: host desliga cartas e envia updateLobbyConfig',
      (tester) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final controller = _RecordingController(await LocalStorage.init());
    await controller.initialize();
    controller.lobby = const LobbyRoom(
      matchId: 'L1',
      hostId: 'p1',
      secretMode: SecretMode.random,
      maxRange: 100,
      players: [
        MatchPlayer(
          playerId: 'p1',
          nick: 'Maxuel',
          color: PlayerColor.blue,
          isHost: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LobbyScreen(
          controller: controller,
          mode: GameType.multiplayer,
          onMatchStarted: () {},
        ),
      ),
    );

    await tester.tap(find.text('Desligadas'));
    await tester.pump();

    expect(controller.configCardsEnabled, [false]);
    controller.dispose();
  });
}

class _RecordingController extends _LobbyTestController {
  _RecordingController(super.storage);

  final singleCardsEnabled = <bool>[];
  final configCardsEnabled = <bool?>[];

  @override
  Future<bool> startSinglePlayer({
    required SecretMode secretMode,
    required NumberRange range,
    bool cardsEnabled = true,
  }) async {
    singleCardsEnabled.add(cardsEnabled);
    return false;
  }

  @override
  void updateLobbyConfig({
    SecretMode? secretMode,
    NumberRange? range,
    bool? cardsEnabled,
  }) {
    configCardsEnabled.add(cardsEnabled);
  }
}

/// Controller real com a sala controlada pelo teste (sem servidor).
class _LobbyTestController extends GameController {
  _LobbyTestController(LocalStorage storage)
      : super(
          storage: storage,
          apiClient: ApiClient(
            host: '127.0.0.1:1', idToken: () async => 'tok:p1',
            httpClient: MockClient((_) async => http.Response('{}', 404)),
          ),
          wsClient: WsClient(idToken: () async => 'tok:p1'),
          auth: FakeAuthService()..signedInAs('p1'),
        );

  @override
  String get playerId => 'p1';

  LobbyRoom? lobby;

  @override
  LobbyRoom? get currentLobby => lobby;

  @override
  void leaveLobby() {
    lobby = null; // como o real: limpa a sala antes de notificar
    super.leaveLobby();
  }

  void setLobby(LobbyRoom? value) {
    lobby = value;
    notifyListeners();
  }
}

/// Controller real com perfil, sala e partida controlados pelo teste.
class _DashboardTestController extends _LobbyTestController {
  _DashboardTestController(super.storage);

  MatchState? match;

  @override
  PlayerProfile? get profile => const PlayerProfile(
        id: 'p1',
        nick: 'Maxuel',
        color: PlayerColor.blue,
      );

  @override
  MatchState? get currentMatch => match;

  // Torna público para simular atualizações vindas do servidor.
  @override
  void notifyListeners() => super.notifyListeners();
}
