import 'package:flutter/material.dart';

import '../../models/game_models.dart';

/// Paleta principal do jogo e mapeamento visual das 6 cores de personagem.
class AppColors {
  static const Color background = Color(0xFF0F1322);
  static const Color surface = Color(0xFF1A2038);
  static const Color surfaceLight = Color(0xFF242C4C);
  static const Color accent = Color(0xFF4CC9F0);
  static const Color gold = Color(0xFFFFC857);
  static const Color success = Color(0xFF2EC4B6);
  static const Color danger = Color(0xFFE63946);
  static const Color textPrimary = Color(0xFFF8F9FA);
  static const Color textSecondary = Color(0xFFA9B2D0);

  static Color fromPlayerColor(PlayerColor color) {
    switch (color) {
      case PlayerColor.blue:
        return const Color(0xFF3A86FF);
      case PlayerColor.red:
        return const Color(0xFFE63946);
      case PlayerColor.pink:
        return const Color(0xFFFF4D8D);
      case PlayerColor.yellow:
        return const Color(0xFFFFBE0B);
      case PlayerColor.green:
        return const Color(0xFF2EC4B6);
      case PlayerColor.purple:
        return const Color(0xFF8338EC);
    }
  }

  static Color foregroundFor(PlayerColor color) {
    return color == PlayerColor.yellow ? const Color(0xFF1A1A1A) : Colors.white;
  }
}
