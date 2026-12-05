import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/audio/audio_scope.dart';
import 'package:guess_the_number/core/audio/audio_service.dart';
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
import 'package:guess_the_number/features/lobby/lobby_screen.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio_backend.dart';
import 'support/fake_auth_service.dart';

/// Controlador com perfil, sala e partida controlados pelo teste.
class _TestController extends GameController {
  _TestController(LocalStorage storage)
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

  LobbyRoom? lobby;
  MatchState? match;

  @override
  String get playerId => 'p1';

  @override
  PlayerProfile? get profile => const PlayerProfile(
        id: 'p1',
        nick: 'Maxuel',
        color: PlayerColor.blue,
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

  late FakeAudioBackend backend;
  late AudioService audio;

  Future<_TestController> preparar() async {
    SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
    final storage = await LocalStorage.init();
    backend = FakeAudioBackend();
    audio = AudioService(backend: backend, storage: storage);
    return _TestController(storage);
  }

  Future<void> montar(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AudioScope(
        audio: audio,
        child: MaterialApp(
          theme: buildAppTheme(AppPalette.dark, Brightness.dark),
          home: home,
        ),
      ),
    );
    await tester.pump();
  }

  Widget painel(GameController c) => DashboardScreen(
        controller: c,
        onEditProfile: () {},
        onStartSinglePlayer: () {},
        onStartMultiplayer: () {},
        onOpenLobby: () {},
        onOpenGame: () {},
        onSignOut: () {},
      );

  Future<void> abrirMenuSom(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('dashboard-sound')));
    await tester.pumpAndSettle();
  }

  testWidgets('botão de som do painel mostra Música e Efeitos marcados',
      (tester) async {
    final c = await preparar();
    await montar(tester, painel(c));
    await abrirMenuSom(tester);
    expect(find.text('Música'), findsOneWidget);
    expect(find.text('Efeitos'), findsOneWidget);
    expect(find.byIcon(Icons.done), findsNWidgets(2));
    c.dispose();
  });

  testWidgets(
      'desmarcar Música desliga e o ícone vira volume_off só com os dois desligados',
      (tester) async {
    final c = await preparar();
    await montar(tester, painel(c));
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

    await abrirMenuSom(tester);
    await tester.tap(find.text('Música'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(audio.musicOn, isFalse);
    expect(audio.sfxOn, isTrue);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

    await abrirMenuSom(tester);
    expect(find.byIcon(Icons.done), findsOneWidget);
    await tester.tap(find.text('Efeitos'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(audio.sfxOn, isFalse);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    c.dispose();
  });

  testWidgets('botão de som aparece na sala e na partida', (tester) async {
    final c = await preparar();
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
      ],
    );
    await montar(
      tester,
      LobbyScreen(
        controller: c,
        mode: GameType.multiplayer,
        onMatchStarted: () {},
      ),
    );
    expect(find.byKey(const Key('lobby-sound')), findsOneWidget);

    c.match = _match(MatchStatus.inProgress);
    await montar(tester, GameScreen(controller: c, onExitToDashboard: () {}));
    expect(find.byKey(const Key('game-sound')), findsOneWidget);
    c.dispose();
  });

  testWidgets('tocar ENTRAR toca o clique', (tester) async {
    final c = await preparar();
    await montar(tester, LoginScreen(controller: c, onSignedIn: () {}));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();
    expect(
      backend.calls,
      contains('sfx:${AudioService.sfxAsset(Sfx.clique)}@0.8'),
    );
    expect(AudioService.sfxAsset(Sfx.clique), contains('clique.wav'));
    c.dispose();
  });

  testWidgets('botão desabilitado continua desabilitado', (tester) async {
    final c = await preparar();
    late BuildContext ctx;
    await montar(
      tester,
      Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      }),
    );
    expect(comClique(ctx, null), isNull);
    expect(comClique(ctx, () {}), isNotNull);
    c.dispose();
  });

  testWidgets('vitória mostra o troféu e derrota mostra a moeda',
      (tester) async {
    final c = await preparar();
    c.match = _match(MatchStatus.finished, winnerId: 'p1');
    await montar(tester, GameScreen(controller: c, onExitToDashboard: () {}));
    expect(find.text('VITÓRIA!'), findsOneWidget);
    expect(find.byKey(const Key('fim-trofeu')), findsOneWidget);

    c.match = _match(MatchStatus.finished, winnerId: 'p2');
    await montar(tester, GameScreen(controller: c, onExitToDashboard: () {}));
    expect(find.byKey(const Key('fim-trofeu')), findsNothing);
    expect(find.byType(SafeRiveAsset), findsWidgets);
    c.dispose();
  });

  testWidgets('barra da partida com o botão de som cabe em 360 px',
      (tester) async {
    final c = await preparar();
    c.match = _match(MatchStatus.inProgress);
    await montar(tester, GameScreen(controller: c, onExitToDashboard: () {}));
    tester.view.physicalSize = const Size(360, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    c.dispose();
  });
}
