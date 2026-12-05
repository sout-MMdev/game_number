import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/game_models.dart';

/// Bandeja com os 3 espaços de carta do jogador.
///
/// Cartas reativas (Escudo, Bola de fogo) aparecem sem toque; as ativas só
/// são tocáveis quando [canUseActive] é verdadeiro. Tocar numa reativa só
/// pede a descrição ([onInfo]); ela nunca é usada por toque.
class CardTray extends StatelessWidget {
  static const int slots = 3;

  final List<CardType> cards;
  final bool canUseActive;
  final ValueChanged<CardType> onUse;
  final ValueChanged<CardType>? onInfo;

  const CardTray({
    super.key,
    required this.cards,
    required this.canUseActive,
    required this.onUse,
    this.onInfo,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < slots; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: i < cards.length
                ? _CardSlot(
                    card: cards[i],
                    enabled: cards[i].isActive && canUseActive,
                    onTap: cards[i].isActive
                        ? () => onUse(cards[i])
                        : (onInfo == null ? null : () => onInfo!(cards[i])),
                  )
                : const _EmptySlot(),
          ),
        ],
      ],
    );
  }
}

class _CardSlot extends StatelessWidget {
  final CardType card;
  final bool enabled;
  final VoidCallback? onTap;

  const _CardSlot({
    required this.card,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Reativas ficam em destaque normal (não há o que tocar); ativas só
    // escurecem quando não podem ser usadas agora.
    final dimmed = card.isActive && !enabled;
    final borderColor = enabled ? context.palette.accent : context.palette.surfaceLight;
    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Material(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: const ValueKey('card-slot'),
          borderRadius: BorderRadius.circular(12),
          onTap: card.isActive && !enabled ? null : onTap,
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: enabled ? 1.6 : 1),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(card.emoji, style: const TextStyle(fontSize: 18)),
                Text(
                  card.labelPt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: const ValueKey('card-slot-empty'),
      painter: _DashedBorderPainter(color: context.palette.surfaceLight),
      child: const SizedBox(height: 54),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;

  const _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      );
    for (final PathMetric metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
        distance += 9;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
