import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/theme/app_colors.dart';
import 'package:guess_the_number/core/theme/app_palette.dart';
import 'package:guess_the_number/models/game_models.dart';

/// Contraste WCAG entre duas cores.
double contraste(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final maior = l1 > l2 ? l1 : l2;
  final menor = l1 > l2 ? l2 : l1;
  return (maior + 0.05) / (menor + 0.05);
}

List<Color> _fundos(AppPalette p) => [p.background, p.surface, p.surfaceLight];

void main() {
  test('paleta escura igual às cores de hoje', () {
    const p = AppPalette.dark;
    expect(p.background, const Color(0xFF0F1322));
    expect(p.surface, const Color(0xFF1A2038));
    expect(p.surfaceLight, const Color(0xFF242C4C));
    expect(p.accent, const Color(0xFF4CC9F0));
    expect(p.gold, const Color(0xFFFFC857));
    expect(p.success, const Color(0xFF2EC4B6));
    expect(p.danger, const Color(0xFFE63946));
    expect(p.textPrimary, const Color(0xFFF8F9FA));
    expect(p.textSecondary, const Color(0xFFA9B2D0));
  });

  test('paleta clara tem os valores do desenho', () {
    const p = AppPalette.light;
    expect(p.background, const Color(0xFFF2F4FA));
    expect(p.surface, const Color(0xFFFFFFFF));
    expect(p.surfaceLight, const Color(0xFFE3E8F4));
    expect(p.accent, const Color(0xFF0B6E99));
    expect(p.gold, const Color(0xFF8A5A00));
    expect(p.success, const Color(0xFF0B6B61));
    expect(p.danger, const Color(0xFFC0262F));
    expect(p.textPrimary, const Color(0xFF141A2E));
    expect(p.textSecondary, const Color(0xFF4D5672));
  });

  test('textos e destaques do claro têm contraste >= 4,5 nos três fundos', () {
    const p = AppPalette.light;
    final frente = {
      'textPrimary': p.textPrimary,
      'textSecondary': p.textSecondary,
      'accent': p.accent,
      'gold': p.gold,
      'success': p.success,
      'danger': p.danger,
    };
    for (final f in frente.entries) {
      for (final fundo in _fundos(p)) {
        expect(contraste(f.value, fundo), greaterThanOrEqualTo(4.5),
            reason: '${f.key} sobre $fundo');
      }
    }
  });

  test('tinta de personagem do claro tem contraste >= 4,5 nos três fundos', () {
    const p = AppPalette.light;
    for (final c in PlayerColor.values) {
      for (final fundo in _fundos(p)) {
        expect(contraste(p.playerInk(c), fundo), greaterThanOrEqualTo(4.5),
            reason: '${c.name} sobre $fundo');
      }
    }
  });

  test('playerInk no escuro devolve a cor de preenchimento', () {
    for (final c in PlayerColor.values) {
      expect(AppPalette.dark.playerInk(c), AppColors.fromPlayerColor(c));
    }
  });

  test('playerInk no claro devolve a variante escura', () {
    const p = AppPalette.light;
    expect(p.playerInk(PlayerColor.blue), const Color(0xFF1F5FCC));
    expect(p.playerInk(PlayerColor.red), const Color(0xFFB3202B));
    expect(p.playerInk(PlayerColor.pink), const Color(0xFFB8195A));
    expect(p.playerInk(PlayerColor.yellow), const Color(0xFF7A5600));
    expect(p.playerInk(PlayerColor.green), const Color(0xFF0B6B61));
    expect(p.playerInk(PlayerColor.purple), const Color(0xFF6A22D6));
  });

  test('playerFill e onPlayerFill iguais nos dois temas', () {
    for (final p in [AppPalette.dark, AppPalette.light]) {
      for (final c in PlayerColor.values) {
        expect(p.playerFill(c), AppColors.fromPlayerColor(c));
        expect(p.onPlayerFill(c), AppColors.foregroundFor(c));
      }
    }
  });

  test('lerp no meio mistura as cores e lerp(1) vira o outro', () {
    final meio = AppPalette.dark.lerp(AppPalette.light, 0.5);
    expect(meio.background,
        Color.lerp(AppPalette.dark.background, AppPalette.light.background, 0.5));
    expect(meio.textPrimary,
        Color.lerp(AppPalette.dark.textPrimary, AppPalette.light.textPrimary, 0.5));
    // No meio (t >= 0.5) as tintas vêm do outro.
    expect(meio.playerInk(PlayerColor.blue),
        AppPalette.light.playerInk(PlayerColor.blue));
    final antes = AppPalette.dark.lerp(AppPalette.light, 0.4);
    expect(antes.playerInk(PlayerColor.blue),
        AppPalette.dark.playerInk(PlayerColor.blue));

    final fim = AppPalette.dark.lerp(AppPalette.light, 1);
    expect(fim.background, AppPalette.light.background);
    expect(fim.danger, AppPalette.light.danger);
    expect(fim.playerInks, AppPalette.light.playerInks);
  });

  test('lerp com outro tipo devolve a própria paleta', () {
    expect(AppPalette.dark.lerp(null, 0.5), AppPalette.dark);
  });

  test('copyWith troca só o campo pedido', () {
    final p = AppPalette.dark.copyWith(accent: const Color(0xFF123456));
    expect(p.accent, const Color(0xFF123456));
    expect(p.background, AppPalette.dark.background);
    expect(p.surface, AppPalette.dark.surface);
    expect(p.surfaceLight, AppPalette.dark.surfaceLight);
    expect(p.gold, AppPalette.dark.gold);
    expect(p.success, AppPalette.dark.success);
    expect(p.danger, AppPalette.dark.danger);
    expect(p.textPrimary, AppPalette.dark.textPrimary);
    expect(p.textSecondary, AppPalette.dark.textSecondary);
    expect(p.playerInks, AppPalette.dark.playerInks);
  });

  group('context.palette sem extensão segue o brightness do tema', () {
    Future<AppPalette> ler(WidgetTester tester, ThemeData tema) async {
      late AppPalette lida;
      await tester.pumpWidget(MaterialApp(
        theme: tema,
        home: Builder(builder: (context) {
          lida = context.palette;
          return const SizedBox();
        }),
      ));
      return lida;
    }

    testWidgets('tema claro', (tester) async {
      expect(await ler(tester, ThemeData.light()), AppPalette.light);
    });

    testWidgets('tema escuro', (tester) async {
      expect(await ler(tester, ThemeData.dark()), AppPalette.dark);
    });

    testWidgets('com a extensão devolve a instância dela', (tester) async {
      final propria = AppPalette.dark.copyWith(accent: const Color(0xFF123456));
      final lida = await ler(
        tester,
        ThemeData.light().copyWith(extensions: [propria]),
      );
      expect(identical(lida, propria), isTrue);
    });
  });
}
