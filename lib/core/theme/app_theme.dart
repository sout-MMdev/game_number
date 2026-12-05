import 'package:flutter/material.dart';

import 'app_fonts.dart';
import 'app_palette.dart';

/// Tema do app para uma paleta. O escuro mantém as cores de antes do tema
/// claro; a paleta também vai como extensão para `context.palette`.
ThemeData buildAppTheme(AppPalette palette, Brightness brightness) {
  final base = brightness == Brightness.dark
      ? ThemeData.dark()
      : ThemeData.light();
  return AppFonts.applyTo(
    base.copyWith(
      scaffoldBackgroundColor: palette.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: palette.accent,
        brightness: brightness,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        elevation: 0,
      ),
      extensions: [palette],
    ),
  );
}
