import 'package:dotlottie_loader/dotlottie_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../core/widgets/sound_menu_button.dart';
import '../../core/audio/audio_scope.dart';
import '../../core/audio/audio_service.dart';
import '../../core/constants/game_assets.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/widgets/reconnecting_banner.dart';
import '../../core/widgets/safe_rive_asset.dart';
import '../../models/game_models.dart';
import 'cards/card_dialogs.dart';
import 'cards/card_prompt_panel.dart';
import 'cards/card_tray.dart';
import 'cards/match_event_tile.dart';

class GameScreen extends StatefulWidget {
  final GameController controller;
  final VoidCallback onExitToDashboard;

  const GameScreen({
    super.key,
    required this.controller,
    required this.onExitToDashboard,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final _secretController = TextEditingController();
  final _guessController = TextEditingController();
  String? _selectedTargetId;

  // Controle dos avisos de carta nova: só o que chega depois de já estarmos
  // na tela vira SnackBar. O `seq` é do servidor e se mantém no resync, então
  // reenvios do mesmo estado não repetem avisos.
  String? _seenMatchId;
  int _seenSeq = -1;

  @override
  void initState() {
    super.initState();
    _recordSeenEvents(widget.controller.currentMatch);
    widget.controller.addListener(_onUpdate);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onUpdate);
    _secretController.dispose();
    _guessController.dispose();
    super.dispose();
  }

  void _onUpdate() {
    if (!mounted) return;
    // Sessão encerrada: as mensagens são da tela de login.
    if (!widget.controller.isSignedIn) return;
    final err = widget.controller.errorMessage;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      widget.controller.consumeMessages();
    }
    _announceNewCards();
  }

  void _recordSeenEvents(MatchState? match) {
    if (match == null) return;
    _seenMatchId = match.matchId;
    _seenSeq = match.events.fold<int>(
      -1,
      (max, e) => e.seq > max ? e.seq : max,
    );
  }

  void _announceNewCards() {
    final match = widget.controller.currentMatch;
    if (match == null) return;

    if (match.matchId != _seenMatchId) {
      _recordSeenEvents(match);
      return;
    }
    final fresh = match.events.where(
      (e) => e.kind == MatchEventKind.cardGained && e.seq > _seenSeq,
    );
    for (final e in fresh) {
      final text = MatchEventTile.describe(e, _nickOf(match), '');
      if (text != null) _showSnack(text);
    }
    _recordSeenEvents(match);
  }

  String Function(String) _nickOf(MatchState match) =>
      (id) => match.players
          .firstWhere(
            (p) => p.playerId == id,
            orElse: () => match.players.first,
          )
          .nick;

  void _submitSecret(MatchState match) {
    final value = int.tryParse(_secretController.text.trim());
    if (value == null || value < 1 || value > match.maxRange) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Digite um número válido entre 1 e ${match.maxRange}.'),
        ),
      );
      return;
    }
    widget.controller.submitSecretNumber(value);
    _secretController.clear();
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _onCardInfo(CardType card) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${card.emoji} ${card.labelPt}: ${card.descriptionPt}'),
        ),
      );
  }

  Future<void> _onUseCard(
    MatchState match,
    MatchPlayer me,
    List<MatchPlayer> aliveOpponents,
    CardType card,
  ) async {
    if (card == CardType.swapNumber) {
      final value = await showSwapNumberDialog(
        context,
        maxRange: match.maxRange,
        current: me.secretNumber,
      );
      if (value != null && mounted) {
        widget.controller.useCard(card, newSecret: value);
      }
      return;
    }
    if (!card.needsTarget) {
      widget.controller.useCard(card);
      return;
    }

    // Congelar não vale em quem já está congelado.
    final targets = card == CardType.freeze
        ? aliveOpponents.where((p) => !p.isFrozen).toList()
        : aliveOpponents;
    if (targets.isEmpty) {
      _showSnack(
        card == CardType.freeze
            ? 'Todos os adversários já estão congelados.'
            : 'Não há adversário disponível para essa carta.',
      );
      return;
    }
    final String? targetId;
    if (targets.length == 1) {
      // Sempre confirma: usar a carta não tem volta.
      final ok = await showCardConfirmDialog(
        context,
        card: card,
        target: targets.first,
      );
      targetId = ok ? targets.first.playerId : null;
    } else {
      targetId = await showCardTargetDialog(
        context,
        card: card,
        targets: targets,
      );
    }
    if (targetId != null && mounted) {
      widget.controller.useCard(card, targetPlayerId: targetId);
    }
  }

  void _submitGuess(
    MatchState match,
    List<MatchPlayer> aliveOpponents, {
    bool lightning = false,
  }) {
    if (aliveOpponents.isEmpty) return;

    final targetId = aliveOpponents.length == 1
        ? aliveOpponents.first.playerId
        : _selectedTargetId;
    if (targetId == null ||
        !aliveOpponents.any((p) => p.playerId == targetId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione qual jogador você quer tentar acertar.'),
        ),
      );
      return;
    }

    // Com Raio o número é sorteado pelo servidor: não enviamos palpite.
    if (lightning) {
      widget.controller.submitGuess(targetPlayerId: targetId);
      _guessController.clear();
      return;
    }

    final guess = int.tryParse(_guessController.text.trim());
    if (guess == null || guess < 1 || guess > match.maxRange) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Digite um palpite entre 1 e ${match.maxRange}.'),
        ),
      );
      return;
    }

    widget.controller.submitGuess(targetPlayerId: targetId, guessValue: guess);
    _guessController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final match = widget.controller.currentMatch;
        if (match == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Partida')),
            body: Center(
              child: FilledButton(
                onPressed: widget.onExitToDashboard,
                child: const Text('Voltar ao Painel'),
              ),
            ),
          );
        }

        switch (match.status) {
          case MatchStatus.lobby:
          case MatchStatus.choosingNumbers:
            return _buildChoosingPhase(match);
          case MatchStatus.inProgress:
            return _buildPlayingPhase(match);
          case MatchStatus.finished:
            return _buildFinishedPhase(match);
        }
      },
    );
  }

  Widget _buildChoosingPhase(MatchState match) {
    final me = match.players.firstWhere(
      (p) => p.playerId == widget.controller.playerId,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Faixa: 1 - ${match.maxRange}'),
        automaticallyImplyLeading: false,
        bottom: ReconnectingBanner(visible: widget.controller.showReconnecting),
        actions: const [SoundMenuButton(key: Key('game-sound'))],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 110,
                    child: SafeRiveAsset(
                      assetPath: me.hasChosenSecret
                          ? GameAssets.sparkSpinner
                          : GameAssets.followEyes,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    me.hasChosenSecret
                        ? 'Número secreto definido (${me.secretNumber})!'
                        : 'Escolha seu Número Secreto',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    me.hasChosenSecret
                        ? 'Aguardando os demais jogadores definirem os seus números...'
                        : 'Escolha um número entre 1 e ${match.maxRange}. Os outros jogadores vão tentar descobrir!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.palette.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  if (!me.hasChosenSecret) ...[
                    TextField(
                      controller: _secretController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        hintText: '1 a ${match.maxRange}',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: comClique(context, () => _submitSecret(match)),
                        child: const Text('CONFIRMAR NÚMERO SECRETO'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  ...match.players.map((p) {
                    final c = context.palette.playerFill(p.color);
                    return ListTile(
                      leading: CircleAvatar(backgroundColor: c, radius: 12),
                      title: Text(p.nick),
                      trailing: Icon(
                        p.hasChosenSecret
                            ? Icons.check_circle_rounded
                            : Icons.hourglass_top_rounded,
                        color: p.hasChosenSecret
                            ? context.palette.success
                            : context.palette.gold,
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayingPhase(MatchState match) {
    final myId = widget.controller.playerId;
    final me = match.players.firstWhere((p) => p.playerId == myId);
    final isMyTurn = match.currentTurnPlayerId == myId && !me.isEliminated;
    final currentPlayer = match.players.firstWhere(
      (p) => p.playerId == match.currentTurnPlayerId,
      orElse: () => match.players.first,
    );

    final aliveOpponents = match.players
        .where((p) => p.playerId != myId && !p.isEliminated)
        .toList();

    final duel = match.shieldDuel;
    final duelTargetId =
        duel != null &&
            duel.attackerId == myId &&
            aliveOpponents.any((p) => p.playerId == duel.targetId)
        ? duel.targetId
        : null;

    if (duelTargetId != null) {
      _selectedTargetId = duelTargetId;
    } else if (aliveOpponents.length == 1) {
      _selectedTargetId = aliveOpponents.first.playerId;
    } else if (_selectedTargetId != null &&
        !aliveOpponents.any((p) => p.playerId == _selectedTargetId)) {
      _selectedTargetId = null;
    }

    // Dica privada mais recente do jogador atual para destacar na tela.
    final lastMineIndex = match.history.lastIndexWhere(
      (g) => g.fromPlayerId == myId,
    );
    final nickOf = _nickOf(match);
    final timeline = _buildTimeline(match, myId, nickOf);

    return Scaffold(
      appBar: AppBar(
        title: Text('Faixa: 1 - ${match.maxRange}'),
        automaticallyImplyLeading: false,
        bottom: ReconnectingBanner(visible: widget.controller.showReconnecting),
        actions: [
          const SoundMenuButton(key: Key('game-sound')),
          if (me.secretNumber != null)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.surfaceLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Seu Nº: ${me.secretNumber}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.palette.gold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                // Lista de jogadores vivos/eliminados
                SizedBox(
                  // Com cartas há uma linha a mais (contagem e ícones).
                  height: match.cardsEnabled ? 100 : 86,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    itemCount: match.players.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final p = match.players[index];
                      final c = context.palette.playerFill(p.color);
                      final ink = context.palette.playerInk(p.color);
                      final isTurn = p.playerId == match.currentTurnPlayerId;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.isEliminated
                              ? context.palette.surface.withValues(alpha: 0.45)
                              : context.palette.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isTurn ? context.palette.gold : ink,
                            width: isTurn ? 2.4 : 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              backgroundColor: p.isEliminated
                                  ? Colors.grey // tema: cinza de eliminado, igual nos dois temas
                                  : c,
                              radius: 10,
                              child: p.isBot
                                  ? const Icon(
                                      Icons.smart_toy_rounded,
                                      size: 12,
                                      color: Colors.white, // tema: sobre preenchimento
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.nick,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    decoration: p.isEliminated
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: p.isEliminated
                                        ? context.palette.textSecondary
                                        : context.palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  p.isEliminated
                                      ? 'Eliminado (${p.secretNumber ?? "?"})'
                                      : (isTurn ? 'Jogando...' : 'Vivo'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: p.isEliminated
                                        ? context.palette.danger
                                        : (isTurn
                                              ? context.palette.gold
                                              : context.palette.success),
                                  ),
                                ),
                                if (match.cardsEnabled && !p.isEliminated)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Ícone no lugar de 🂠: o navegador não
                                      // tem fonte para esse caractere.
                                      Icon(
                                        Icons.style,
                                        size: 12,
                                        color: context.palette.textSecondary,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${p.cards.isNotEmpty ? p.cards.length : p.cardCount}'
                                        '${p.isFrozen ? ' ❄️' : ''}'
                                        '${p.hasLightning ? ' ⚡' : ''}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: context.palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Bandeja de cartas (só com cartas especiais ligadas)
                if (match.cardsEnabled && !me.isEliminated)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: CardTray(
                      cards: me.cards,
                      canUseActive:
                          isMyTurn &&
                          !match.cardUsedThisTurn &&
                          match.pendingPrompt == null &&
                          match.shieldDuel == null,
                      onUse: (card) {
                        AudioScope.of(context).playSfx(Sfx.clique);
                        _onUseCard(match, me, aliveOpponents, card);
                      },
                      onInfo: _onCardInfo,
                    ),
                  ),

                // Área da jogada atual
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.palette.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isMyTurn
                            ? context.palette.accent
                            : context.palette.surfaceLight,
                      ),
                    ),
                    child: me.isEliminated
                        ? Text(
                            'Você foi eliminado desta partida, mas pode acompanhar até o final (você receberá +2 XP).',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: context.palette.danger),
                          )
                        : (match.pendingPrompt != null
                              ? CardPromptPanel(
                                  prompt: match.pendingPrompt!,
                                  nickOf: nickOf,
                                  maxRange: match.maxRange,
                                  currentNumber: me.secretNumber,
                                  onShield: widget.controller.respondShield,
                                  onFireball: widget.controller.respondFireball,
                                  onNewSecret:
                                      widget.controller.chooseNewSecret,
                                )
                              : isMyTurn
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'SUA VEZ DE CHUTAR!',
                                      style: TextStyle(
                                        color: context.palette.accent,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    if (duelTargetId != null) ...[
                                      _DuelNotice(
                                        targetNick: nickOf(duelTargetId),
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    if (aliveOpponents.length > 1) ...[
                                      Text(
                                        'Escolha o oponente:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.palette.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: aliveOpponents.map((opp) {
                                          final selected =
                                              _selectedTargetId == opp.playerId;
                                          final c = context.palette.playerFill(
                                            opp.color,
                                          );
                                          return ChoiceChip(
                                            selected: selected,
                                            selectedColor: c,
                                            label: Text(
                                              opp.nick,
                                              style: TextStyle(
                                                color: selected
                                                    ? context.palette.onPlayerFill(
                                                        opp.color,
                                                      )
                                                    : context.palette.textPrimary,
                                              ),
                                            ),
                                            onSelected:
                                                duelTargetId != null &&
                                                    duelTargetId != opp.playerId
                                                ? null
                                                : (_) {
                                                    setState(
                                                      () => _selectedTargetId =
                                                          opp.playerId,
                                                    );
                                                  },
                                          );
                                        }).toList(),
                                      ),
                                      const SizedBox(height: 12),
                                    ] else if (aliveOpponents.length == 1) ...[
                                      Text(
                                        'Alvo: ${aliveOpponents.first.nick}',
                                        style: TextStyle(
                                          color: context.palette.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    if (match.cardsEnabled &&
                                        me.hasLightning) ...[
                                      _LightningNotice(),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 48,
                                        child: FilledButton(
                                          onPressed: comClique(
                                            context,
                                            () => _submitGuess(
                                              match,
                                              aliveOpponents,
                                              lightning: true,
                                            ),
                                          ),
                                          child: const Text('CHUTAR ⚡'),
                                        ),
                                      ),
                                    ] else ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              controller: _guessController,
                                              keyboardType:
                                                  TextInputType.number,
                                              inputFormatters: [
                                                FilteringTextInputFormatter
                                                    .digitsOnly,
                                              ],
                                              decoration: InputDecoration(
                                                labelText:
                                                    'Palpite (1-${match.maxRange})',
                                                border:
                                                    const OutlineInputBorder(),
                                                isDense: true,
                                              ),
                                              onSubmitted: (_) => _submitGuess(
                                                match,
                                                aliveOpponents,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          SizedBox(
                                            height: 48,
                                            child: FilledButton(
                                              onPressed: comClique(
                                                context,
                                                () => _submitGuess(
                                                  match,
                                                  aliveOpponents,
                                                ),
                                              ),
                                              child: const Text('CHUTAR'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                )
                              : Row(
                                  children: [
                                    const SizedBox(
                                      width: 44,
                                      height: 44,
                                      child: SafeRiveAsset(
                                        assetPath: GameAssets.sparkSpinner,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'Aguardando jogada de ${currentPlayer.nick}...',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                )),
                  ),
                ),

                if (lastMineIndex >= 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _PrivateHintBanner(
                      lastGuess: match.history[lastMineIndex],
                      stale: match.isHistoryEntryStale(lastMineIndex),
                    ),
                  ),

                // Histórico da partida
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: timeline.length,
                    itemBuilder: (context, index) =>
                        timeline[timeline.length - 1 - index],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Palpites e eventos de carta do mais antigo ao mais novo: o evento com
  /// `afterGuess = k` vem depois dos k primeiros palpites, por `seq`.
  List<Widget> _buildTimeline(
    MatchState match,
    String myId,
    String Function(String) nickOf,
  ) {
    final events = [...match.events]..sort((a, b) => a.seq.compareTo(b.seq));
    final items = <Widget>[];
    var next = 0;

    void addEventsUpTo(int guessCount) {
      while (next < events.length && events[next].afterGuess <= guessCount) {
        final e = events[next++];
        if (MatchEventTile.describe(e, nickOf, myId) == null) continue;
        items.add(
          MatchEventTile(
            key: ValueKey('event-${e.seq}'),
            event: e,
            nickOf: nickOf,
            myId: myId,
            stale: match.isRangeStale(e),
          ),
        );
      }
    }

    for (var i = 0; i < match.history.length; i++) {
      addEventsUpTo(i);
      items.add(
        _HistoryTile(
          record: match.history[i],
          myId: myId,
          stale: match.isHistoryEntryStale(i),
        ),
      );
    }
    addEventsUpTo(1 << 30);
    return items;
  }

  Widget _buildFinishedPhase(MatchState match) {
    final myId = widget.controller.playerId;
    final iWon = match.winnerId == myId;
    final winner = match.players.firstWhere(
      (p) => p.playerId == match.winnerId,
      orElse: () => match.players.first,
    );
    final xpGained =
        widget.controller.lastXpGained ?? match.xpGainedByPlayer[myId] ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fim de Partida'),
        automaticallyImplyLeading: false,
      ),
      body: Stack(
        children: [
          if (iWon)
            const Positioned.fill(
              child: IgnorePointer(
                child: SafeRiveAsset(
                  assetPath: GameAssets.confettiRain,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.controller.didLevelUpLastMatch) ...[
                        const SizedBox(
                          height: 110,
                          child: SafeRiveAsset(
                            assetPath: GameAssets.treasureChest,
                          ),
                        ),
                        Text(
                          'VOCÊ SUBIU DE NÍVEL!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontSize: 20,
                            color: context.palette.gold,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ] else ...[
                        if (iWon)
                          const SizedBox(
                            height: 120,
                            key: Key('fim-trofeu'),
                            child: _Trofeu(),
                          )
                        else
                          const SizedBox(
                            height: 86,
                            child: SafeRiveAsset(assetPath: GameAssets.coin),
                          ),
                      ],
                      Text(
                        iWon ? 'VITÓRIA!' : '${winner.nick} Venceu!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 30,
                          color: iWon ? context.palette.gold : context.palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: context.palette.surface,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 26,
                                height: 26,
                                child: SafeRiveAsset(
                                  assetPath: GameAssets.coin,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '+$xpGained XP ganhos',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: context.palette.gold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: context.palette.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Números Revelados',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ...match.players.map((p) {
                              final c = context.palette.playerFill(p.color);
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  backgroundColor: c,
                                  radius: 12,
                                ),
                                title: Text(p.nick),
                                subtitle: Text(
                                  p.playerId == match.winnerId
                                      ? 'Sobrevivente Vencedor'
                                      : 'Eliminado',
                                  style: TextStyle(
                                    color: context.palette.textSecondary,
                                  ),
                                ),
                                trailing: Text(
                                  'Nº ${p.secretNumber ?? "?"}',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: context.palette.accent,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: comClique(context, () {
                            widget.controller.exitFinishedMatch();
                            widget.onExitToDashboard();
                          }),
                          child: const Text(
                            'VOLTAR AO PAINEL',
                            style: TextStyle(fontSize: 15),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LightningNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.gold.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.gold),
      ),
      child: Text(
        '⚡ Você foi atingido pelo Raio: o número desta vez será sorteado.',
        style: TextStyle(color: context.palette.gold, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DuelNotice extends StatelessWidget {
  final String targetNick;

  const _DuelNotice({required this.targetNick});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.accent),
      ),
      child: Text(
        '🛡️ $targetNick ativou o Escudo! Você tem 1 chute extra.',
        style: TextStyle(
          color: context.palette.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PrivateHintBanner extends StatelessWidget {
  final GuessRecord lastGuess;
  final bool stale;

  const _PrivateHintBanner({required this.lastGuess, this.stale = false});

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color color;
    switch (lastGuess.hint) {
      case GuessHint.higher:
        text =
            'Dica privada: o número de ${lastGuess.targetNick} é MAIOR que ${lastGuess.guessValue}.';
        color = context.palette.accent;
      case GuessHint.lower:
        text =
            'Dica privada: o número de ${lastGuess.targetNick} é MENOR que ${lastGuess.guessValue}.';
        color = context.palette.gold;
      case GuessHint.exact:
        text =
            'Você acertou o número de ${lastGuess.targetNick} (${lastGuess.guessValue})!';
        color = context.palette.success;
      case GuessHint.hidden:
        text = '';
        color = context.palette.textSecondary;
    }

    if (text.isEmpty) return const SizedBox.shrink();

    final shown = stale ? context.palette.textSecondary : color;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: shown.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: shown),
      ),
      child: Text(
        stale ? '$text (antiga)' : text,
        style: TextStyle(
          color: shown,
          fontWeight: FontWeight.w700,
          fontStyle: stale ? FontStyle.italic : null,
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final GuessRecord record;
  final String myId;
  final bool stale;

  const _HistoryTile({
    required this.record,
    required this.myId,
    this.stale = false,
  });

  @override
  Widget build(BuildContext context) {
    final isMine = record.fromPlayerId == myId;
    final String subtitle;
    final Color badgeColor;

    switch (record.hint) {
      case GuessHint.higher:
        subtitle = 'MAIOR que ${record.guessValue} (dica privada)';
        badgeColor = context.palette.accent;
      case GuessHint.lower:
        subtitle = 'MENOR que ${record.guessValue} (dica privada)';
        badgeColor = context.palette.gold;
      case GuessHint.exact:
        subtitle =
            'ACERTOU (${record.guessValue}) e eliminou ${record.targetNick}!';
        badgeColor = context.palette.success;
      case GuessHint.hidden:
        subtitle = 'Errou o palpite ${record.guessValue} (dica privada)';
        badgeColor = context.palette.textSecondary;
    }

    final shown = stale ? context.palette.textSecondary : badgeColor;
    return Card(
      color: context.palette.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: shown.withValues(alpha: 0.2),
          child: Text(
            '#${record.turnNumber}',
            style: TextStyle(
              color: shown,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          '${isMine ? "Você" : record.fromNick} → ${record.targetNick}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          stale ? '$subtitle (antiga)' : subtitle,
          style: TextStyle(
            color: shown,
            fontStyle: stale ? FontStyle.italic : null,
          ),
        ),
      ),
    );
  }
}

/// Troféu da vitória (dotLottie); se falhar ao carregar, cai na moeda.
class _Trofeu extends StatelessWidget {
  const _Trofeu();

  @override
  Widget build(BuildContext context) {
    const moeda = SafeRiveAsset(assetPath: GameAssets.coin);
    return DotLottieLoader.fromAsset(
      GameAssets.trophyLottie,
      frameBuilder: (context, dotlottie) {
        if (dotlottie != null && dotlottie.animations.isNotEmpty) {
          return Lottie.memory(
            dotlottie.animations.values.first,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => moeda,
          );
        }
        return moeda;
      },
      errorBuilder: (context, error, stack) => moeda,
    );
  }
}
