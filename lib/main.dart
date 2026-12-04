import 'package:flutter/material.dart';

import 'core/network/api_client.dart';
import 'core/network/ws_client.dart';
import 'core/state/game_controller.dart';
import 'core/storage/local_storage.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_fonts.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/game/game_screen.dart';
import 'features/home/home_splash_screen.dart';
import 'features/lobby/lobby_screen.dart';
import 'features/onboarding/profile_setup_screen.dart';
import 'models/game_models.dart';

/// Observa as rotas do app (o painel usa para reabrir sala/partida pendente
/// quando volta a ficar visível).
final appRouteObserver = RouteObserver<ModalRoute<void>>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = await LocalStorage.init();
  final apiClient = ApiClient(host: storage.serverHost);
  final wsClient = WsClient();
  final controller = GameController(
    storage: storage,
    apiClient: apiClient,
    wsClient: wsClient,
  );
  await controller.initialize();

  runApp(GuessTheNumberApp(controller: controller));
}

class GuessTheNumberApp extends StatelessWidget {
  final GameController controller;

  const GuessTheNumberApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Guess the number',
      debugShowCheckedModeBanner: false,
      theme: AppFonts.applyTo(
        ThemeData.dark().copyWith(
          scaffoldBackgroundColor: AppColors.background,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Brightness.dark,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.background,
            elevation: 0,
          ),
        ),
      ),
      navigatorObservers: [appRouteObserver],
      home: _RootNavigator(controller: controller),
    );
  }
}

class _RootNavigator extends StatefulWidget {
  final GameController controller;

  const _RootNavigator({required this.controller});

  @override
  State<_RootNavigator> createState() => _RootNavigatorState();
}

class _RootNavigatorState extends State<_RootNavigator> {
  @override
  Widget build(BuildContext context) {
    return HomeSplashScreen(
      controller: widget.controller,
      onContinue: () {
        if (widget.controller.profile != null) {
          _openDashboard(context);
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProfileSetupScreen(
                controller: widget.controller,
                onSaved: () => _openDashboard(context, replace: true),
              ),
            ),
          );
        }
      },
    );
  }

  void _openDashboard(BuildContext context, {bool replace = false}) {
    final route = MaterialPageRoute(
      builder: (dashContext) => DashboardScreen(
        controller: widget.controller,
        routeObserver: appRouteObserver,
        onEditProfile: () {
          Navigator.of(dashContext).push(
            MaterialPageRoute(
              builder: (_) => ProfileSetupScreen(
                controller: widget.controller,
                isEditing: true,
                onSaved: () => Navigator.of(dashContext).pop(),
              ),
            ),
          );
        },
        onStartSinglePlayer: () =>
            _openLobby(dashContext, GameType.singlePlayer),
        onStartMultiplayer: () =>
            _openLobby(dashContext, GameType.multiplayer),
        onOpenLobby: () => _openLobby(dashContext, GameType.multiplayer),
        onOpenGame: () => _openGame(dashContext),
      ),
    );

    if (replace) {
      Navigator.of(context).pushReplacement(route);
    } else {
      Navigator.of(context).push(route);
    }
  }

  void _openLobby(BuildContext context, GameType mode) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (lobbyContext) => LobbyScreen(
          controller: widget.controller,
          mode: mode,
          onMatchStarted: () {
            Navigator.of(lobbyContext).pushReplacement(
              MaterialPageRoute(
                builder: (gameContext) => GameScreen(
                  controller: widget.controller,
                  onExitToDashboard: () => Navigator.of(gameContext).pop(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openGame(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (gameContext) => GameScreen(
          controller: widget.controller,
          onExitToDashboard: () => Navigator.of(gameContext).pop(),
        ),
      ),
    );
  }
}
