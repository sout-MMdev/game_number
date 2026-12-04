import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Fontes do jogo. A Lilita One (Google Fonts) vai nos títulos e botões; os
/// textos comuns continuam na fonte padrão, que é mais fácil de ler.
class AppFonts {
  /// Família declarada no pubspec.yaml (arquivo em src/fonts/).
  static const String display = 'LilitaOne';

  /// A Lilita One só tem o peso normal: pedir negrito faria o aparelho
  /// "engrossar" a letra artificialmente.
  static const TextStyle displayStyle = TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
  );

  /// Aplica a fonte dos títulos e botões ao tema do app.
  static ThemeData applyTo(ThemeData theme) {
    final buttonText = WidgetStatePropertyAll(
      displayStyle.copyWith(fontSize: 16),
    );
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: displayStyle.copyWith(
          fontSize: 22,
          color: AppColors.textPrimary,
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        titleTextStyle: displayStyle.copyWith(
          fontSize: 22,
          color: AppColors.textPrimary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(textStyle: buttonText),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(textStyle: buttonText),
      ),
    );
  }
}
