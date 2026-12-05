import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/theme/app_palette.dart';
import 'package:guess_the_number/core/theme/app_theme.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/auth/login_screen.dart';
import 'package:guess_the_number/features/dashboard/dashboard_screen.dart';
import 'package:guess_the_number/features/game/game_screen.dart';
import 'package:guess_the_number/features/home/server_wake_screen.dart';
import 'package:guess_the_number/features/lobby/lobby_screen.dart';
import 'package:guess_the_number/features/onboarding/profile_setup_screen.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';

/// Controller real com perfil, sala e partida controlados pelo teste.
class _TestController extends GameController {
  _TestController(LocalStorage storage, {this.color = PlayerColor.blue})
      : super(
          storage: storage,
          apiClient: ApiClient(
            host: '127.0.0.1:1',
            idToken: () async => 'tok:p1',
            httpClient: MockClient((_) async => http.Response('{}', 404)),
          ),
          wsClient: WsClient(idToken: () async => 'tok:p1'),
          auth: FakeAuthService()..signedInAs('p1'),
        );

  final PlayerColor color;
  LobbyRoom? lobby;
  MatchState? match;

  @override
  String get playerId => 'p1';

  @override
  PlayerProfile? get profile => PlayerProfile(
        id: 'p1',
        nick: 'Maxuel',
        color: color,
        wins: 3,
        losses: 1,
        totalXp: 30,
      );

  @override
  LobbyRoom? get currentLobby => lobby;

  @override
  MatchState? get currentMatch => match;
}

MatchState _match(MatchStatus status, {String? winnerId}) => MatchState(
      matchId: 'm1',
      hostId: 'p1',
      gameType: GameType.multiplayer,
      secretMode: SecretMode.random,
      maxRange: 100,
      status: status,
      currentTurnPlayerId: 'p1',
      winnerId: winnerId,
      players: const [
        MatchPlayer(
          playerId: 'p1',
          nick: 'Maxuel',
          color: PlayerColor.blue,
          hasChosenSecret: true,
          secretNumber: 42,
        ),
        MatchPlayer(
          playerId: 'p2',
          nick: 'Bia',
          color: PlayerColor.yellow,
          hasChosenSecret: true,
        ),
      ],
    );

void main() {
  setUp(() => SafeRiveAsset.useFallbackInTests = true);
  tearDown(() => SafeRiveAsset.useFallbackInTests = false);

  final themes = <String, ThemeData>{
    'claro': buildAppTheme(AppPalette.light, Brightness.light),
    'escuro': buildAppTheme(AppPalette.dark, Brightness.dark),
  };

  Future<_TestController> controller({
    PlayerColor color = PlayerColor.blue,
  }) async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    return _TestController(await LocalStorage.init(), color: color);
  }

  Future<void> mount(WidgetTester tester, ThemeData theme, Widget home) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: theme, home: home));
    await tester.pump();
  }

  for (final entry in themes.entries) {
    final name = entry.key;
    final theme = entry.value;

    group('telas no tema $name', () {
      testWidgets('login', (tester) async {
        final c = await controller();
        await mount(tester, theme,
            LoginScreen(controller: c, onSignedIn: () {}));
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('configuração de perfil', (tester) async {
        final c = await controller();
        await mount(tester, theme,
            ProfileSetupScreen(controller: c, onSaved: () {}));
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('painel', (tester) async {
        final c = await controller();
        await mount(
          tester,
          theme,
          DashboardScreen(
            controller: c,
            onEditProfile: () {},
            onStartSinglePlayer: () {},
            onStartMultiplayer: () {},
            onOpenLobby: () {},
            onOpenGame: () {},
            onSignOut: () {},
          ),
        );
        expect(find.text('Meu Painel'), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('sala', (tester) async {
        final c = await controller();
        c.lobby = const LobbyRoom(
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
            MatchPlayer(
              playerId: 'p2',
              nick: 'Bia',
              color: PlayerColor.yellow,
            ),
          ],
        );
        await mount(
          tester,
          theme,
          LobbyScreen(
            controller: c,
            mode: GameType.multiplayer,
            onMatchStarted: () {},
          ),
        );
        expect(find.text('Sala Multiplayer'), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('partida em andamento', (tester) async {
        final c = await controller();
        c.match = _match(MatchStatus.inProgress);
        await mount(tester, theme,
            GameScreen(controller: c, onExitToDashboard: () {}));
        expect(find.text('SUA VEZ DE CHUTAR!'), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('fim de partida com vitória', (tester) async {
        final c = await controller();
        c.match = _match(MatchStatus.finished, winnerId: 'p1');
        await mount(tester, theme,
            GameScreen(controller: c, onExitToDashboard: () {}));
        expect(find.text('VITÓRIA!'), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.dispose();
      });

      testWidgets('tela de acordar o servidor', (tester) async {
        final c = await controller();
        await mount(tester, theme, ServerWakeScreen(controller: c));
        expect(find.text('Acordando o servidor…'), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.dispose();
      });
    });
  }

  testWidgets('nick do jogador amarelo no painel claro usa a tinta escura',
      (tester) async {
    final c = await controller(color: PlayerColor.yellow);
    await mount(
      tester,
      themes['claro']!,
      DashboardScreen(
        controller: c,
        onEditProfile: () {},
        onStartSinglePlayer: () {},
        onStartMultiplayer: () {},
        onOpenLobby: () {},
        onOpenGame: () {},
        onSignOut: () {},
      ),
    );
    // O cartão do perfil e o avatar contornam com a cor do jogador; no claro
    // o contorno (opaco no avatar) usa a tinta escura do amarelo.
    final borders = tester
        .widgetList<Container>(find.byType(Container))
        .map((w) => w.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.border)
        .whereType<Border>()
        .map((b) => b.top.color)
        .toList();
    expect(
      borders.any((c) => c.withValues(alpha: 1) == const Color(0xFF7A5600)),
      isTrue,
    );
    expect(
      borders.any((c) => c.withValues(alpha: 1) == const Color(0xFFFFBE0B)),
      isFalse,
    );
    c.dispose();
  });
}
