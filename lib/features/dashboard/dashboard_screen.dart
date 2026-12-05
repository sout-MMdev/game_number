import 'package:flutter/material.dart';

import '../../core/widgets/sound_menu_button.dart';
import '../../core/audio/audio_scope.dart';
import '../../core/constants/game_assets.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/widgets/safe_rive_asset.dart';
import '../../models/game_models.dart';

class DashboardScreen extends StatefulWidget {
  final GameController controller;
  final VoidCallback onEditProfile;
  final VoidCallback onStartSinglePlayer;
  final VoidCallback onStartMultiplayer;
  final VoidCallback onOpenLobby;
  final VoidCallback onOpenGame;
  final VoidCallback onSignOut;

  /// Observador de rotas do app: permite reabrir a sala/partida pendente
  /// quando o painel volta a ficar visível.
  final RouteObserver<ModalRoute<void>>? routeObserver;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onEditProfile,
    required this.onStartSinglePlayer,
    required this.onStartMultiplayer,
    required this.onOpenLobby,
    required this.onOpenGame,
    required this.onSignOut,
    this.routeObserver,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with RouteAware {
  String? _shownInviteId;
  bool _openScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdate);
    widget.controller.refreshProfile();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) widget.routeObserver?.subscribe(this, route);
  }

  @override
  void dispose() {
    widget.routeObserver?.unsubscribe(this);
    widget.controller.removeListener(_onControllerUpdate);
    super.dispose();
  }

  /// O painel voltou a ficar visível (ex.: saiu da edição de perfil): abre a
  /// sala/partida que pode ter chegado enquanto ele estava coberto.
  @override
  void didPopNext() => _scheduleOpenActive();

  void _onControllerUpdate() {
    if (!mounted) return;

    // Sessão encerrada: a mensagem (ex.: "sessão expirou") é da tela de login.
    final error =
        widget.controller.isSignedIn ? widget.controller.errorMessage : null;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      widget.controller.consumeMessages();
    }

    final invite = widget.controller.pendingInvite;
    if (invite != null && invite.inviteId != _shownInviteId) {
      _shownInviteId = invite.inviteId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showInviteDialog(invite);
      });
    }

    _scheduleOpenActive();
  }

  /// Agenda (no máximo uma vez por quadro) a abertura da sala/partida ativa.
  void _scheduleOpenActive() {
    if (_openScheduled) return;
    _openScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openScheduled = false;
      _openActiveIfVisible();
    });
  }

  /// Abre a sala ou a partida em andamento (ex.: convite aceito aqui) só
  /// quando o painel é a tela visível — sem isso, cada atualização do jogo
  /// empilhava mais uma tela e "Voltar ao Painel" só fechava a de cima.
  /// Decide com o estado atual: a sala vem antes (é sempre mais nova, pois
  /// `match_state` a limpa) e partida terminada não é reaberta.
  void _openActiveIfVisible() {
    if (!_isVisibleRoute) return;
    final match = widget.controller.currentMatch;
    if (widget.controller.currentLobby != null) {
      widget.onOpenLobby();
    } else if (match != null && match.status != MatchStatus.finished) {
      widget.onOpenGame();
    }
  }

  bool get _isVisibleRoute =>
      mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  Future<void> _showInviteDialog(InvitePayload invite) async {
    final profile = widget.controller.profile;
    if (profile == null) return;

    final availableColors = PlayerColor.values
        .where((c) => !invite.usedColors.contains(c))
        .toList();
    final needDifferentColor = invite.usedColors.contains(profile.color);
    var selectedColor = needDifferentColor && availableColors.isNotEmpty
        ? availableColors.first
        : profile.color;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: context.palette.surface,
          title: Text('Convite de ${invite.fromNick}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Modo: ${invite.secretMode.labelPt}\nFaixa: 1 até ${invite.maxRange}',
                style: TextStyle(color: context.palette.textSecondary),
              ),
              if (needDifferentColor) ...[
                const SizedBox(height: 12),
                Text(
                  'Sua cor (${profile.color.labelPt}) já está em uso nesta sala. Escolha outra cor para entrar:',
                  style: TextStyle(
                    color: context.palette.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: availableColors.map((color) {
                    final active = color == selectedColor;
                    final c = context.palette.playerFill(color);
                    return ChoiceChip(
                      selected: active,
                      selectedColor: c,
                      label: Text(
                        color.labelPt,
                        style: TextStyle(
                          color: active
                              ? context.palette.onPlayerFill(color)
                              : context.palette.textPrimary,
                        ),
                      ),
                      onSelected: (_) {
                        setDialogState(() => selectedColor = color);
                      },
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                widget.controller.respondToPendingInvite(accepted: false);
              },
              child: const Text('Recusar'),
            ),
            FilledButton(
              onPressed: availableColors.isEmpty
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.controller.respondToPendingInvite(
                        accepted: true,
                        chosenColor:
                            needDifferentColor ? selectedColor : null,
                      );
                    },
              child: const Text('Aceitar e Entrar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final profile = widget.controller.profile;
        if (profile == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final palette = context.palette;
        // Preenchimento (avatar, bolinha, barra) e tinta (contorno sobre o
        // fundo do tema): no claro a tinta é mais escura para dar contraste.
        final playerColor = palette.playerFill(profile.color);
        final playerInk = palette.playerInk(profile.color);
        final progress = profile.levelProgress;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Meu Painel'),
            automaticallyImplyLeading: false,
            actions: [
              PopupMenuButton<ThemeMode>(
                key: const Key('dashboard-theme'),
                tooltip: 'Tema',
                icon: const Icon(Icons.brightness_6_rounded),
                onSelected: widget.controller.setThemeMode,
                itemBuilder: (_) => [
                  for (final (mode, label) in const [
                    (ThemeMode.system, 'Sistema'),
                    (ThemeMode.light, 'Claro'),
                    (ThemeMode.dark, 'Escuro'),
                  ])
                    CheckedPopupMenuItem<ThemeMode>(
                      value: mode,
                      checked: widget.controller.themeMode == mode,
                      child: Text(label),
                    ),
                ],
              ),
              const SoundMenuButton(key: Key('dashboard-sound')),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.wifi_rounded,
                      size: 18,
                      color: widget.controller.isConnected
                          ? context.palette.success
                          : context.palette.danger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.controller.isConnected ? 'Online' : 'Offline',
                      style: TextStyle(
                        fontSize: 12,
                        color: widget.controller.isConnected
                            ? context.palette.success
                            : context.palette.danger,
                      ),
                    ),
                  ],
                ),
              ),
              // Abaixo de 400 px o título "Meu Painel" não cabe com o texto.
              if (MediaQuery.sizeOf(context).width < 400)
                IconButton(
                  key: const Key('dashboard-sign-out'),
                  onPressed: widget.onSignOut,
                  tooltip: 'Sair',
                  icon: const Icon(Icons.logout_rounded, size: 18),
                )
              else
                TextButton.icon(
                  key: const Key('dashboard-sign-out'),
                  onPressed: widget.onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sair'),
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Card de Perfil
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: context.palette.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: playerInk.withValues(alpha: 0.7),
                            width: 2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: playerColor.withValues(alpha: 0.22),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: playerInk, width: 3),
                              ),
                              child: const SafeRiveAsset(
                                assetPath: GameAssets.followEyes,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.nick,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: playerColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Cor ${profile.color.labelPt}',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: context.palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              onPressed: widget.onEditProfile,
                              tooltip: 'Trocar Nick ou Cor',
                              icon: const Icon(Icons.edit_rounded),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Estatísticas de Vitórias
                      Row(
                        children: [
                          _StatBox(
                            label: 'Vitórias',
                            value: '${profile.wins}',
                            icon: Icons.emoji_events_rounded,
                            color: context.palette.gold,
                          ),
                          const SizedBox(width: 10),
                          _StatBox(
                            label: 'Derrotas',
                            value: '${profile.losses}',
                            icon: Icons.close_rounded,
                            color: context.palette.danger,
                          ),
                          const SizedBox(width: 10),
                          _StatBox(
                            label: 'Partidas',
                            value: '${profile.matchesPlayed}',
                            icon: Icons.sports_esports_rounded,
                            color: context.palette.accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Card da Barra de Nível (1 até 30)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: context.palette.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: SafeRiveAsset(
                                    assetPath: GameAssets.coin,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Nível ${progress.level} / 30',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    progress.isMaxLevel
                                        ? 'NÍVEL MÁXIMO'
                                        : '${progress.xpInCurrentLevel} / ${progress.xpRequiredForNextLevel} XP',
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: context.palette.gold,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: progress.fraction,
                                minHeight: 14,
                                backgroundColor: context.palette.surfaceLight,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  playerColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const SizedBox(
                                  width: 48,
                                  height: 22,
                                  child: SafeRiveAsset(
                                    assetPath: GameAssets.candyProgress,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Total acumulado: ${profile.totalXp} XP • Vitória +10 XP | Derrota +2 XP',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      const Text(
                        'Escolha o Modo de Jogo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),

                      _ModeCard(
                        title: 'Single Player',
                        subtitle: 'Enfrente o Bot Random e treine sua estratégia.',
                        riveAsset: GameAssets.duoButton,
                        accentColor: context.palette.accent,
                        onTap: comClique(context, widget.onStartSinglePlayer)!,
                      ),
                      const SizedBox(height: 12),
                      _ModeCard(
                        title: 'Multiplayer (2 a 5 Jogadores)',
                        subtitle:
                            'Convide seus amigos pelo nick na mesma rede Wi-Fi.',
                        riveAsset: GameAssets.shineButton,
                        accentColor: context.palette.gold,
                        onTap: comClique(context, widget.onStartMultiplayer)!,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: context.palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String riveAsset;
  final Color accentColor;
  final VoidCallback onTap;

  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.riveAsset,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accentColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 60,
                height: 48,
                child: SafeRiveAsset(assetPath: riveAsset),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }
}
