import 'package:flutter/material.dart';

import 'core/audio/audio_scope.dart';
import 'core/audio/audio_service.dart';
import 'core/platform/navegador.dart';
import 'core/state/game_controller.dart';
import 'core/theme/app_palette.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/game/game_screen.dart';
import 'features/home/home_splash_screen.dart';
import 'features/home/server_wake_screen.dart';
import 'features/lobby/lobby_screen.dart';
import 'features/onboarding/profile_setup_screen.dart';
import 'models/game_models.dart';

/// Observa as rotas do app (o painel usa para reabrir sala/partida pendente
/// quando volta a ficar visível).
final appRouteObserver = RouteObserver<ModalRoute<void>>();

class GuessTheNumberApp extends StatelessWidget {
  final GameController controller;

  /// Sem serviço de áudio informado o app fica silencioso.
  final AudioService? audio;

  /// Sem navegador informado o app age como num computador (sem dica).
  final Navegador navegador;

  GuessTheNumberApp({
    super.key,
    required this.controller,
    this.audio,
    Navegador? navegador,
  }) : navegador = navegador ?? NavegadorFixo();

  @override
  Widget build(BuildContext context) {
    final servico = audio ?? _audioMudo;
    return AudioScope(
      audio: servico,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: controller.themeModeListenable,
        builder: (context, mode, _) => _buildApp(mode, servico),
      ),
    );
  }

  static final AudioService _audioMudo = AudioService.silent();

  Widget _buildApp(ThemeMode mode, AudioService audio) {
    return MaterialApp(
      title: 'Guess the number',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(AppPalette.light, Brightness.light),
      darkTheme: buildAppTheme(AppPalette.dark, Brightness.dark),
      themeMode: mode,
      navigatorObservers: [appRouteObserver],
      // A tela de acordar o servidor fica acima do Navigator, portanto cobre
      // qualquer rota empurrada.
      builder: (context, child) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final waking = controller.showServerWake;
          // O primeiro toque (ao soltar: no celular só o pointerup conta como gesto
          // do usuário para o áudio) em qualquer lugar libera o áudio.
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerUp: (_) => audio.unlock(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ExcludeFocus(
                    excluding: waking,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
                if (waking)
                  Positioned.fill(
                    child: ServerWakeScreen(controller: controller),
                  ),
              ],
            ),
          );
        },
      ),
      home: _RootNavigator(controller: controller, navegador: navegador),
    );
  }
}

class _RootNavigator extends StatefulWidget {
  final GameController controller;
  final Navegador navegador;

  const _RootNavigator({required this.controller, required this.navegador});

  @override
  State<_RootNavigator> createState() => _RootNavigatorState();
}

class _RootNavigatorState extends State<_RootNavigator> {
  bool _wasSignedIn = false;

  /// Verdadeiro enquanto o botão "Sair" cuida da navegação (evita abrir a
  /// tela de login duas vezes).
  bool _signingOut = false;

  /// Verdadeiro enquanto "ENTRAR NO JOGO" tenta carregar a sessão de novo.
  bool _reloading = false;

  @override
  void initState() {
    super.initState();
    _wasSignedIn = widget.controller.isSignedIn;
    widget.controller.addListener(_onControllerUpdate);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdate);
    super.dispose();
  }

  /// A sessão caiu sem o jogador pedir (ex.: servidor recusou o login do
  /// WebSocket): faz o mesmo que "Sair". A tela de login mostra o motivo.
  void _onControllerUpdate() {
    final signedIn = widget.controller.isSignedIn;
    final dropped = _wasSignedIn && !signedIn;
    _wasSignedIn = signedIn;
    if (dropped && !_signingOut && mounted) _openLoginFromStart();
  }

  @override
  Widget build(BuildContext context) {
    return HomeSplashScreen(
      controller: widget.controller,
      navegador: widget.navegador,
      onContinue: _continue,
    );
  }

  /// "ENTRAR NO JOGO". A tela de nick só abre quando o servidor confirmou que
  /// a conta não tem perfil; sessão não carregada (servidor fora do ar, rede)
  /// tenta de novo e, se falhar, mostra o erro e fica aqui.
  Future<void> _continue() async {
    final controller = widget.controller;
    if (controller.sessionState == SessionState.notLoaded) {
      if (_reloading) return;
      _reloading = true;
      try {
        await controller.reloadSession();
      } finally {
        _reloading = false;
      }
      if (!mounted) return;
      if (controller.sessionState == SessionState.notLoaded) {
        final error = controller.errorMessage;
        if (error != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(error)));
          controller.consumeMessages();
        }
        return;
      }
      // A sessão caiu enquanto carregava (ex.: 401): o login já foi aberto
      // por _onControllerUpdate.
      if (controller.sessionState == SessionState.signedOut) return;
    }
    switch (controller.sessionState) {
      case SessionState.signedOut:
        _openLogin(context);
      case SessionState.ready:
        _openDashboard(context);
      case SessionState.noProfile:
        _openProfileSetup(context);
      case SessionState.notLoaded:
        break;
    }
  }

  void _openLogin(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (loginContext) => LoginScreen(
          controller: widget.controller,
          // Só é chamado com a sessão carregada (com perfil ou sem).
          onSignedIn: () {
            if (widget.controller.sessionState == SessionState.ready) {
              _openDashboard(loginContext, replace: true);
            } else {
              _openProfileSetup(loginContext, replace: true);
            }
          },
        ),
      ),
    );
  }

  /// Volta à tela inicial e abre o login (usado por "Sair" e pela sessão
  /// expirada).
  void _openLoginFromStart() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _openLogin(context);
  }

  Future<void> _signOut() async {
    _signingOut = true;
    try {
      await widget.controller.signOut();
    } finally {
      _signingOut = false;
    }
    if (mounted) _openLoginFromStart();
  }

  void _openProfileSetup(BuildContext context, {bool replace = false}) {
    final route = MaterialPageRoute(
      builder: (setupContext) => ProfileSetupScreen(
        controller: widget.controller,
        onSaved: () => _openDashboard(setupContext, replace: true),
        onSignOut: _signOut,
      ),
    );
    if (replace) {
      Navigator.of(context).pushReplacement(route);
    } else {
      Navigator.of(context).push(route);
    }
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
        onSignOut: _signOut,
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
