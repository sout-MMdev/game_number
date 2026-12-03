import 'package:flutter/material.dart';

import '../../core/constants/game_assets.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/reconnecting_banner.dart';
import '../../core/widgets/safe_rive_asset.dart';
import '../../models/game_models.dart';

class LobbyScreen extends StatefulWidget {
  final GameController controller;
  final GameType mode;
  final VoidCallback onMatchStarted;

  const LobbyScreen({
    super.key,
    required this.controller,
    required this.mode,
    required this.onMatchStarted,
  });

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  SecretMode _secretMode = SecretMode.random;
  NumberRange _range = NumberRange.r100;
  bool _cardsEnabled = true;
  final _inviteNickController = TextEditingController();
  List<PlayerProfile> _onlinePlayers = [];
  bool _navigatedToGame = false;
  bool _hadLobby = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onUpdate);
    _hadLobby = widget.controller.currentLobby != null;
    if (widget.mode == GameType.multiplayer &&
        widget.controller.currentLobby == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.controller.createMultiplayerLobby(
            secretMode: _secretMode,
            range: _range,
            cardsEnabled: _cardsEnabled,
          );
          _refreshOnlinePlayers();
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onUpdate);
    _inviteNickController.dispose();
    super.dispose();
  }

  void _onUpdate() {
    if (!mounted) return;

    final err = widget.controller.errorMessage;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      widget.controller.consumeMessages();
    }
    final info = widget.controller.infoMessage;
    if (info != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(info)));
      widget.controller.consumeMessages();
    }

    if (widget.controller.currentMatch != null && !_navigatedToGame) {
      _navigatedToGame = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onMatchStarted();
      });
    }

    // A sala sumiu sem virar partida (ex.: removido após a tolerância):
    // volta ao painel em vez de ficar preso em "Criando sala...".
    if (widget.controller.currentLobby != null) {
      _hadLobby = true;
    } else if (_hadLobby &&
        widget.controller.currentMatch == null &&
        !_navigatedToGame) {
      _hadLobby = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Se o jogador já está saindo (botão voltar), a rota não é mais a atual.
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  Future<void> _refreshOnlinePlayers() async {
    final list = await widget.controller.searchOnlinePlayers(
      _inviteNickController.text,
    );
    if (mounted) {
      setState(() => _onlinePlayers = list);
    }
  }

  Future<void> _startSingle() async {
    final ok = await widget.controller.startSinglePlayer(
      secretMode: _secretMode,
      range: _range,
      cardsEnabled: _cardsEnabled,
    );
    if (ok && mounted && !_navigatedToGame) {
      _navigatedToGame = true;
      widget.onMatchStarted();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final lobby = widget.controller.currentLobby;
        final isMultiplayer =
            widget.mode == GameType.multiplayer || lobby != null;
        final isHost =
            lobby == null || lobby.hostId == widget.controller.playerId;

        final activeSecretMode = lobby?.secretMode ?? _secretMode;
        final activeRange =
            lobby != null ? NumberRange.fromMaxValue(lobby.maxRange) : _range;
        final activeCardsEnabled = lobby?.cardsEnabled ?? _cardsEnabled;

        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop && isMultiplayer && widget.controller.currentMatch == null) {
              widget.controller.leaveLobby();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                isMultiplayer ? 'Sala Multiplayer' : 'Configurar Single Player',
              ),
              bottom: ReconnectingBanner(
                visible: widget.controller.showReconnecting,
              ),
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
                        _ConfigSection(
                          title: 'Como definir o número secreto?',
                          enabled: isHost,
                          child: Row(
                            children: SecretMode.values.map((mode) {
                              final selected = mode == activeSecretMode;
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: ChoiceChip(
                                    selected: selected,
                                    label: Center(
                                      child: Text(
                                        mode.labelPt,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    onSelected: isHost
                                        ? (_) {
                                            setState(() => _secretMode = mode);
                                            if (lobby != null) {
                                              widget.controller.updateLobbyConfig(
                                                secretMode: mode,
                                              );
                                            }
                                          }
                                        : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 16),

                        _ConfigSection(
                          title: 'Faixa numérica (1 até...)',
                          enabled: isHost,
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: NumberRange.values.map((range) {
                              final selected = range == activeRange;
                              return ChoiceChip(
                                selected: selected,
                                label: Text('1 - ${range.maxValue}'),
                                onSelected: isHost
                                    ? (_) {
                                        setState(() => _range = range);
                                        if (lobby != null) {
                                          widget.controller.updateLobbyConfig(
                                            range: range,
                                          );
                                        }
                                      }
                                    : null,
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 16),

                        _ConfigSection(
                          title: 'Cartas especiais',
                          enabled: isHost,
                          child: Row(
                            children: [true, false].map((value) {
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: ChoiceChip(
                                    selected: value == activeCardsEnabled,
                                    label: Center(
                                      child: Text(
                                        value ? 'Ligadas' : 'Desligadas',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    onSelected: isHost
                                        ? (_) {
                                            setState(() => _cardsEnabled = value);
                                            if (lobby != null) {
                                              widget.controller.updateLobbyConfig(
                                                cardsEnabled: value,
                                              );
                                            }
                                          }
                                        : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 20),

                        if (!isMultiplayer) ...[
                          SizedBox(
                            height: 54,
                            child: FilledButton.icon(
                              onPressed: widget.controller.isLoading
                                  ? null
                                  : _startSingle,
                              icon: const Icon(Icons.smart_toy_rounded),
                              label: const Text(
                                'JOGAR CONTRA O BOT',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ] else if (lobby == null) ...[
                          const Center(
                            child: SizedBox(
                              width: 72,
                              height: 72,
                              child: SafeRiveAsset(
                                assetPath: GameAssets.sparkSpinner,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Criando sala...',
                            textAlign: TextAlign.center,
                          ),
                        ] else ...[
                          // Lista de jogadores na sala (até 5)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Jogadores na Sala (${lobby.players.length}/5)',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (lobby.players.length < 5)
                                      const SizedBox(
                                        width: 28,
                                        height: 28,
                                        child: SafeRiveAsset(
                                          assetPath: GameAssets.sparkSpinner,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                ...lobby.players.map((p) {
                                  final c = AppColors.fromPlayerColor(p.color);
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      backgroundColor: c,
                                      child: Text(
                                        p.nick.substring(0, 1).toUpperCase(),
                                        style: TextStyle(
                                          color: AppColors.foregroundFor(p.color),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    title: Text(p.nick),
                                    subtitle: Text(
                                      'Cor ${p.color.labelPt}${p.isHost ? " • Líder" : ""}',
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (isHost && lobby.players.length < 5) ...[
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Text(
                                        'Convidar pelo Nick',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        onPressed: _refreshOnlinePlayers,
                                        tooltip: 'Atualizar lista online',
                                        icon: const Icon(Icons.refresh_rounded),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _inviteNickController,
                                          decoration: const InputDecoration(
                                            hintText: 'Digite o nick do amigo',
                                            border: OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                          onChanged: (_) =>
                                              _refreshOnlinePlayers(),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton(
                                        onPressed: () {
                                          final nick = _inviteNickController
                                              .text
                                              .trim();
                                          if (nick.isNotEmpty) {
                                            widget.controller
                                                .invitePlayerByNick(nick);
                                          }
                                        },
                                        child: const Text('Convidar'),
                                      ),
                                    ],
                                  ),
                                  if (_onlinePlayers.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Jogadores online agora:',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: _onlinePlayers.map((online) {
                                        final c = AppColors.fromPlayerColor(
                                          online.color,
                                        );
                                        return ActionChip(
                                          avatar: CircleAvatar(
                                            backgroundColor: c,
                                            radius: 8,
                                          ),
                                          label: Text(online.nick),
                                          onPressed: () {
                                            widget.controller
                                                .invitePlayerByNick(
                                              online.nick,
                                            );
                                          },
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],

                          if (isHost)
                            SizedBox(
                              height: 54,
                              child: FilledButton.icon(
                                onPressed: lobby.players.length >= 2
                                    ? widget.controller.startMultiplayerMatch
                                    : null,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  lobby.players.length >= 2
                                      ? 'INICIAR PARTIDA'
                                      : 'AGUARDANDO +1 JOGADOR',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            )
                          else
                            const Text(
                              'Aguardando o líder iniciar a partida...',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                        ],
                      ],
                    ),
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

class _ConfigSection extends StatelessWidget {
  final String title;
  final bool enabled;
  final Widget child;

  const _ConfigSection({
    required this.title,
    required this.enabled,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!enabled) ...[
                const Spacer(),
                const Text(
                  'Somente líder',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
