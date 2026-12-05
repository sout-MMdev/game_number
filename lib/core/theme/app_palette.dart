import 'package:flutter/material.dart';

import '../../models/game_models.dart';
import 'app_colors.dart';

/// Cores do jogo por tema (claro ou escuro), entregues pelo `ThemeData`.
///
/// As telas leem por `context.palette`. O preenchimento do personagem e o
/// texto sobre ele são iguais nos dois temas; só a "tinta" (cor usada como
/// texto ou traço sobre o fundo) muda, para manter o contraste no claro.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color background;
  final Color surface;
  final Color surfaceLight;
  final Color accent;
  final Color gold;
  final Color success;
  final Color danger;
  final Color textPrimary;
  final Color textSecondary;
  final Map<PlayerColor, Color> playerInks;

  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceLight,
    required this.accent,
    required this.gold,
    required this.success,
    required this.danger,
    required this.textPrimary,
    required this.textSecondary,
    required this.playerInks,
  });

  /// Valores de sempre do jogo (iguais aos de [AppColors]).
  static const AppPalette dark = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    surfaceLight: AppColors.surfaceLight,
    accent: AppColors.accent,
    gold: AppColors.gold,
    success: AppColors.success,
    danger: AppColors.danger,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    // No escuro a tinta é a própria cor de preenchimento.
    playerInks: {
      PlayerColor.blue: Color(0xFF3A86FF),
      PlayerColor.red: Color(0xFFE63946),
      PlayerColor.pink: Color(0xFFFF4D8D),
      PlayerColor.yellow: Color(0xFFFFBE0B),
      PlayerColor.green: Color(0xFF2EC4B6),
      PlayerColor.purple: Color(0xFF8338EC),
    },
  );

  static const AppPalette light = AppPalette(
    background: Color(0xFFF2F4FA),
    surface: Color(0xFFFFFFFF),
    surfaceLight: Color(0xFFE3E8F4),
    accent: Color(0xFF0B6E99),
    gold: Color(0xFF8A5A00),
    success: Color(0xFF0B6B61),
    danger: Color(0xFFC0262F),
    textPrimary: Color(0xFF141A2E),
    textSecondary: Color(0xFF4D5672),
    playerInks: {
      PlayerColor.blue: Color(0xFF1F5FCC),
      PlayerColor.red: Color(0xFFB3202B),
      PlayerColor.pink: Color(0xFFB8195A),
      PlayerColor.yellow: Color(0xFF7A5600),
      PlayerColor.green: Color(0xFF0B6B61),
      PlayerColor.purple: Color(0xFF6A22D6),
    },
  );

  /// Cor de preenchimento do personagem (igual nos dois temas).
  Color playerFill(PlayerColor c) => AppColors.fromPlayerColor(c);

  /// Cor do personagem para usar como texto ou traço sobre o fundo do tema.
  Color playerInk(PlayerColor c) => playerInks[c]!;

  /// Cor do texto sobre o preenchimento do personagem (igual nos dois temas).
  Color onPlayerFill(PlayerColor c) => AppColors.foregroundFor(c);

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceLight,
    Color? accent,
    Color? gold,
    Color? success,
    Color? danger,
    Color? textPrimary,
    Color? textSecondary,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceLight: surfaceLight ?? this.surfaceLight,
      accent: accent ?? this.accent,
      gold: gold ?? this.gold,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      playerInks: playerInks,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceLight: Color.lerp(surfaceLight, other.surfaceLight, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      playerInks: t < 0.5 ? playerInks : other.playerInks,
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// Paleta do tema atual. Se a tela estiver fora do `MaterialApp` do jogo
  /// (sem a extensão), segue o `brightness` do tema.
  AppPalette get palette {
    final theme = Theme.of(this);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.light
            ? AppPalette.light
            : AppPalette.dark);
  }
}
