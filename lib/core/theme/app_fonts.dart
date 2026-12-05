import 'package:flutter/material.dart';

import 'app_palette.dart';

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
    // Cor do texto vem da paleta do tema (com recuo pelo brightness).
    final textPrimary = (theme.extension<AppPalette>() ??
            (theme.brightness == Brightness.light
                ? AppPalette.light
                : AppPalette.dark))
        .textPrimary;
    final buttonText = WidgetStatePropertyAll(
      displayStyle.copyWith(fontSize: 16),
    );
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: displayStyle.copyWith(
          fontSize: 22,
          color: textPrimary,
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        titleTextStyle: displayStyle.copyWith(
          fontSize: 22,
          color: textPrimary,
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
