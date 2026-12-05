import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/theme/app_palette.dart';
import 'package:guess_the_number/core/theme/app_theme.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/dashboard/dashboard_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_ws_server.dart';

const _profileJson =
    '{"id":"ana","nick":"Ana","color":"red","wins":1,"losses":2,"totalXp":10,"isOnline":false}';

void main() {
  setUp(() => SafeRiveAsset.useFallbackInTests = true);
  tearDown(() => SafeRiveAsset.useFallbackInTests = false);

  late GameController controller;

  /// Monta o app já logado e abre o painel.
  Future<void> openDashboard(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    Size size = const Size(800, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    final server = (await tester.runAsync(FakeWsServer.start))!;
    addTearDown(() async => tester.runAsync(server.close));
    SharedPreferences.setMockInitialValues({
      'rn_server_host': server.host,
      ...prefs,
    });
    final auth = FakeAuthService()..signedInAs('ana');
    controller = GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(
        host: server.host,
        idToken: auth.idToken,
        httpClient: MockClient((request) async {
          if (request.url.path == '/me') return http.Response(_profileJson, 200);
          return http.Response('{"status":"ok"}', 200);
        }),
      ),
      wsClient: WsClient(idToken: auth.idToken),
      auth: auth,
    );
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(GuessTheNumberApp(controller: controller));
    await tester.pump();
    await tester.tap(find.text('ENTRAR NO JOGO'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
  }

  Brightness dashboardBrightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(DashboardScreen))).brightness;

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(const Key('dashboard-theme')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<ThemeMode>, label),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('botão de tema do painel abre menu com Sistema, Claro e Escuro',
      (tester) async {
    await openDashboard(tester);

    await tester.tap(find.byKey(const Key('dashboard-theme')));
    await tester.pumpAndSettle();

    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Escuro'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('escolher Claro deixa o app claro e grava light',
      (tester) async {
    await openDashboard(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(dashboardBrightness(tester), Brightness.dark);

    await choose(tester, 'Claro');

    expect(dashboardBrightness(tester), Brightness.light);
    expect(controller.themeMode, ThemeMode.light);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('rn_theme_mode'), 'light');
    controller.dispose();
  });

  testWidgets('app aberto com dark salvo começa escuro mesmo com aparelho claro',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await openDashboard(tester, prefs: {'rn_theme_mode': 'dark'});

    expect(dashboardBrightness(tester), Brightness.dark);
    controller.dispose();
  });

  testWidgets('modo Sistema segue o aparelho e muda junto', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await openDashboard(tester);
    expect(controller.themeMode, ThemeMode.system);
    expect(dashboardBrightness(tester), Brightness.light);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    expect(dashboardBrightness(tester), Brightness.dark);
    controller.dispose();
  });

  testWidgets('trocar o tema não derruba a rota aberta', (tester) async {
    await openDashboard(tester);
    Navigator.of(tester.element(find.byType(DashboardScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(key: Key('rota-teste')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rota-teste')), findsOneWidget);

    await tester.runAsync(() => controller.setThemeMode(ThemeMode.light));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rota-teste')), findsOneWidget);
    controller.dispose();
  });

  testWidgets('painel com 360 px de largura não estoura com o botão de tema',
      (tester) async {
    await openDashboard(
      tester,
      size: const Size(360, 640),
      prefs: {'rn_theme_mode': 'dark'},
    );
    expect(tester.takeException(), isNull);

    await choose(tester, 'Claro');
    expect(dashboardBrightness(tester), Brightness.light);
    expect(tester.takeException(), isNull);
    controller.dispose();
  });

  test('tema escuro do app usa as cores de hoje', () {
    final dark = buildAppTheme(AppPalette.dark, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0F1322));
    expect(dark.appBarTheme.titleTextStyle!.color, const Color(0xFFF8F9FA));

    final light = buildAppTheme(AppPalette.light, Brightness.light);
    expect(light.appBarTheme.titleTextStyle!.color, const Color(0xFF141A2E));
  });

  test('barra do tema escuro igual à de antes (sem foregroundColor)', () {
    final dark = buildAppTheme(AppPalette.dark, Brightness.dark);
    expect(dark.appBarTheme.foregroundColor, isNull);
    expect(dark.appBarTheme.backgroundColor, const Color(0xFF0F1322));
    expect(dark.appBarTheme.elevation, 0);
  });
}
