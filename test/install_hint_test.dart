import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/platform/navegador.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/home/install_hint.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';

Future<GameController> _controller([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  return GameController(
    storage: await LocalStorage.init(),
    apiClient: ApiClient(
      host: '127.0.0.1:1',
      idToken: () async => 'tok:p1',
      httpClient: MockClient((_) async => http.Response('{}', 404)),
    ),
    wsClient: WsClient(idToken: () async => 'tok:p1'),
    auth: FakeAuthService(),
  );
}

Widget _hint(
  Navegador n, {
  bool dispensada = false,
  Future<void> Function()? aoFechar,
}) => MaterialApp(
  home: Scaffold(
    body: InstallHint(
      navegador: n,
      dispensada: dispensada,
      aoFechar: aoFechar ?? () async {},
    ),
  ),
);

void main() {
  setUp(() => SafeRiveAsset.useFallbackInTests = true);
  tearDown(() => SafeRiveAsset.useFallbackInTests = false);

  group('deveMostrarDica', () {
    test('computador: não', () {
      expect(deveMostrarDica(NavegadorFixo(), dispensada: false), isFalse);
    });
    test('iPhone instalado: não', () {
      final n = NavegadorFixo(celular: true, iPhone: true, instalado: true);
      expect(deveMostrarDica(n, dispensada: false), isFalse);
    });
    test('iPhone dispensada: não', () {
      final n = NavegadorFixo(celular: true, iPhone: true);
      expect(deveMostrarDica(n, dispensada: true), isFalse);
    });
    test('iPhone: sim', () {
      final n = NavegadorFixo(celular: true, iPhone: true);
      expect(deveMostrarDica(n, dispensada: false), isTrue);
    });
    test('Android com instalação: sim', () {
      final n = NavegadorFixo(
        celular: true,
        android: true,
        podePedirInstalacao: true,
      );
      expect(deveMostrarDica(n, dispensada: false), isTrue);
    });
    test('Android sem instalação: não', () {
      final n = NavegadorFixo(celular: true, android: true);
      expect(deveMostrarDica(n, dispensada: false), isFalse);
    });
  });

  group('InstallHint', () {
    testWidgets('iPhone: ensina o caminho, sem botão', (tester) async {
      final n = NavegadorFixo(celular: true, iPhone: true);
      await tester.pumpWidget(_hint(n));
      expect(find.byKey(const Key('install-hint')), findsOneWidget);
      expect(find.textContaining('Adicionar à Tela de Início'), findsOneWidget);
      expect(find.byKey(const Key('install-hint-button')), findsNothing);
      expect(find.textContaining('"⋯" e depois Compartilhar'), findsOneWidget);
    });

    testWidgets('Android: a dica aparece quando o Chrome oferece e some ao instalar', (
      tester,
    ) async {
      final n = NavegadorFixo(celular: true, android: true);
      await tester.pumpWidget(_hint(n));
      expect(find.byKey(const Key('install-hint')), findsNothing);
      n.podePedirInstalacao = true;
      n.avisarMudanca();
      await tester.pump();
      expect(find.byKey(const Key('install-hint')), findsOneWidget);
      expect(find.byKey(const Key('install-hint-button')), findsOneWidget);
      n.instalado = true;
      n.podePedirInstalacao = false;
      n.avisarMudanca();
      await tester.pump();
      expect(find.byKey(const Key('install-hint')), findsNothing);
    });

    testWidgets('Android: recusar a instalação esconde a dica', (tester) async {
      final n = NavegadorFixo(
        celular: true,
        android: true,
        podePedirInstalacao: true,
        aceitarInstalacao: false,
      );
      await tester.pumpWidget(_hint(n));
      await tester.tap(find.byKey(const Key('install-hint-button')));
      await tester.pumpAndSettle();
      expect(n.pedidosDeInstalacao, 1);
      expect(find.byKey(const Key('install-hint')), findsNothing);
    });

    testWidgets('Android: botão pede a instalação e a dica some ao aceitar', (
      tester,
    ) async {
      final n = NavegadorFixo(
        celular: true,
        android: true,
        podePedirInstalacao: true,
        aceitarInstalacao: true,
      );
      await tester.pumpWidget(_hint(n));
      expect(find.text('Instalar o jogo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('install-hint-button')));
      await tester.pumpAndSettle();
      expect(n.pedidosDeInstalacao, 1);
      expect(find.byKey(const Key('install-hint')), findsNothing);
    });

    testWidgets('fechar chama aoFechar e esconde a dica', (tester) async {
      final n = NavegadorFixo(celular: true, iPhone: true);
      var fechou = 0;
      await tester.pumpWidget(_hint(n, aoFechar: () async => fechou++));
      await tester.tap(find.byKey(const Key('install-hint-close')));
      await tester.pumpAndSettle();
      expect(fechou, 1);
      expect(find.byKey(const Key('install-hint')), findsNothing);
    });
  });

  test('dismissInstallHint grava a chave', () async {
    final controller = await _controller();
    expect(controller.installHintDismissed, isFalse);
    await controller.dismissInstallHint();
    expect(controller.installHintDismissed, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('rn_install_hint_dismissed'), isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('tela inicial 360x740 com a dica, tema ${dark ? 'escuro' : 'claro'}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = await _controller({
        'rn_theme_mode': dark ? 'dark' : 'light',
      });
      await tester.pumpWidget(
        GuessTheNumberApp(
          controller: controller,
          navegador: NavegadorFixo(celular: true, iPhone: true),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('install-hint')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tela inicial 360x740 com botão (Android), tema ${dark ? 'escuro' : 'claro'}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = await _controller({
        'rn_theme_mode': dark ? 'dark' : 'light',
      });
      await tester.pumpWidget(
        GuessTheNumberApp(
          controller: controller,
          navegador: NavegadorFixo(
            celular: true,
            android: true,
            podePedirInstalacao: true,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('install-hint-button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
