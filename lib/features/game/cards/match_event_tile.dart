import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/game_models.dart';

/// Linha da linha do tempo para um evento de carta. Eventos sem aviso na
/// interface (ex.: troca de número causada pelo Change) não desenham nada.
class MatchEventTile extends StatelessWidget {
  final MatchEvent event;
  final String Function(String playerId) nickOf;
  final String myId;

  /// Faixa revelada que já não vale (o número do alvo mudou).
  final bool stale;

  const MatchEventTile({
    super.key,
    required this.event,
    required this.nickOf,
    required this.myId,
    this.stale = false,
  });

  /// Texto do evento, ou null quando ele não deve aparecer.
  static String? describe(
    MatchEvent e,
    String Function(String playerId) nickOf,
    String myId,
  ) {
    String actor() => e.actorId == myId ? 'Você' : nickOf(e.actorId);
    String target() {
      final id = e.targetId;
      if (id == null) return '';
      return id == myId ? 'você' : nickOf(id);
    }

    final card = e.card;
    switch (e.kind) {
      case MatchEventKind.cardGained:
        if (card == null) return null;
        return 'Você ganhou ${card.emoji} ${card.labelPt}!';
      case MatchEventKind.cardUsed:
        if (card == null) return null;
        final suffix = card == CardType.change
            ? ' — os dois têm números novos'
            : '';
        return '${actor()} usou ${card.emoji} ${card.labelPt} em ${target()}$suffix';
      case MatchEventKind.rangeRevealed:
        if (e.rangeMin == null || e.rangeMax == null) return null;
        return '🔍 O número de ${target()} está entre ${e.rangeMin} e ${e.rangeMax}';
      case MatchEventKind.numberChanged:
        return switch (card) {
          CardType.swapNumber => '🃏 ${actor()} trocou de número',
          CardType.shield => '🛡️ ${actor()} trocou de número',
          _ => null,
        };
      case MatchEventKind.frozenSkipped:
        return e.actorId == myId
            ? '❄️ Gelo: você perdeu a vez'
            : '❄️ Gelo: ${nickOf(e.actorId)} perdeu a vez';
      case MatchEventKind.fireballUsed:
        return '☄️ ${actor()} usou Bola de fogo e quebrou o gelo';
      case MatchEventKind.shieldActivated:
        return '🛡️ ${actor()} ativou o Escudo contra ${target()}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = describe(event, nickOf, myId);
    if (text == null) return const SizedBox.shrink();

    final color = stale ? context.palette.textSecondary : context.palette.gold;
    return Card(
      color: context.palette.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        title: Text(
          stale ? '$text (antiga)' : text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w600,
            fontStyle: stale ? FontStyle.italic : null,
          ),
        ),
      ),
    );
  }
}
