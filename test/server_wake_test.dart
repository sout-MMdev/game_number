import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/app.dart';
import 'package:guess_the_number/core/config/app_config.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/home/home_splash_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'support/fake_auth_service.dart';

const _published = AppConfig(serverUrl: 'https://x.onrender.com');
const _timings = ServerWakeTimings(
  quick: Duration(milliseconds: 200),
  retryEvery: Duration(milliseconds: 300),
  giveUpAfter: Duration(seconds: 2),
  heartbeat: Duration(seconds: 10),
);
const _profileJson =
    '{"id":"p1","nick":"Maxuel","color":"blue","wins":0,"losses":0,"totalXp":0,"isOnline":true}';

/// Canal WebSocket de mentira: o teste injeta mensagens do "servidor".
class _FakeChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  final incoming = StreamController<dynamic>();

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _FakeSink();

  @override
  Future<void> get ready => Future.value();

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;
}

class _FakeSink implements WebSocketSink {
  @override
  void add(dynamic data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) async {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  @override
  Future<void> get done => Future.value();
}

class _Harness {
  bool up = false;
  Duration healthDelay = Duration.zero;
  int healthCalls = 0;
  String? meBody; // null: 404 (conta sem perfil)
  final channels = <_FakeChannel>[];
  late final GameController controller;
  final FakeAuthService auth = FakeAuthService();

  static Future<_Harness> create({
    AppConfig config = _published,
    bool signedIn = true,
    Duration reconnectBannerDelay = const Duration(seconds: 5),
  }) async {
    final h = _Harness();
    SharedPreferences.setMockInitialValues({});
    if (signedIn) h.auth.signedInAs('p1');
    final mock = MockClient((request) async {
      if (request.url.path == '/health') {
        h.healthCalls++;
        if (h.healthDelay > Duration.zero) {
          await Future<void>.delayed(h.healthDelay);
        }
        return http.Response('{"status":"ok"}', h.up ? 200 : 503);
      }
      if (request.url.path == '/me') {
        final body = h.meBody;
        return body == null
            ? http.Response('{}', 404)
            : http.Response(body, 200);
      }
      return http.Response('{}', 404);
    });
    h.controller = GameController(
      storage: await LocalStorage.init(),
      apiClient: ApiClient(
        host: config.serverUrl ?? '127.0.0.1:8090',
        idToken: h.auth.idToken,
        httpClient: mock,
      ),
      wsClient: WsClient(
        idToken: h.auth.idToken,
        connector: (_) {
          final channel = _FakeChannel();
          h.channels.add(channel);
          return channel;
        },
        reconnectDelay: (_) => const Duration(minutes: 30),
      ),
      auth: h.auth,
      config: config,
      wakeTimings: _timings,
      reconnectBannerDelay: reconnectBannerDelay,
    );
    return h;
  }
}

void main() {
  setUp(() => SafeRiveAsset.useFallbackInTests = true);
  tearDown(() => SafeRiveAsset.useFallbackInTests = false);

  const wakingText = 'Acordando o servidor…';
  const failedText = 'O servidor não respondeu.';

  testWidgets('servidor rápido: não mostra a tela de acordar', (tester) async {
    final h = await _Harness.create();
    h.up = true;
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(wakingText), findsNothing);
    expect(h.controller.serverWakeStatus, ServerWakeStatus.awake);
    expect(h.controller.sessionState, SessionState.noProfile);
    h.controller.dispose();
  });

  testWidgets('servidor lento: mostra Acordando o servidor… e some quando responde',
      (tester) async {
    final h = await _Harness.create();
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();

    // Dentro do prazo curto ainda não mostra nada.
    expect(h.controller.serverWakeStatus, ServerWakeStatus.checking);
    expect(find.text(wakingText), findsNothing);

    // Uma rota empurrada por cima da tela inicial.
    Navigator.of(tester.element(find.byType(HomeSplashScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('ROTA EMPURRADA')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('ROTA EMPURRADA'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.waking);
    expect(find.byKey(const ValueKey('server-wake-screen')), findsOneWidget);
    expect(find.text(wakingText), findsOneWidget);
    expect(find.text('Isso pode levar até 1 min.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Por cima da rota empurrada: ela não recebe toques.
    expect(find.text('ROTA EMPURRADA').hitTestable(), findsNothing);

    h.up = true;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(wakingText), findsNothing);
    expect(find.text('ROTA EMPURRADA').hitTestable(), findsOneWidget);
    expect(h.controller.sessionState, SessionState.noProfile);
    h.controller.dispose();
  });

  testWidgets('desiste depois do prazo e Tentar de novo acorda e carrega a sessão',
      (tester) async {
    final h = await _Harness.create();
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(wakingText), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.failed);
    expect(find.text(failedText), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(h.controller.sessionState, SessionState.notLoaded);

    h.up = true;
    await tester.tap(find.byKey(const ValueKey('server-wake-retry')));
    // Volta já como "acordando" (a tela de fundo não aparece entre as duas).
    expect(h.controller.serverWakeStatus, ServerWakeStatus.waking);
    expect(h.controller.showServerWake, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('server-wake-screen')), findsNothing);
    expect(h.controller.serverWakeStatus, ServerWakeStatus.awake);
    expect(h.controller.sessionState, SessionState.noProfile);
    h.controller.dispose();
  });

  testWidgets(
      'tentativa lenta que responde 200 depois da desistência não muda o status',
      (tester) async {
    final h = await _Harness.create();
    h.up = true;
    h.healthDelay = const Duration(milliseconds: 2500); // passa dos 2 s
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 1800));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.failed);
    expect(find.text(failedText), findsOneWidget);

    // A resposta atrasada chega depois do `failed`.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.failed);
    expect(find.text(failedText), findsOneWidget);
    expect(h.controller.sessionState, SessionState.notLoaded);
    expect(tester.takeException(), isNull);

    // Só o "Tentar de novo" leva a `awake`.
    h.healthDelay = Duration.zero;
    await tester.tap(find.byKey(const ValueKey('server-wake-retry')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.awake);
    h.controller.dispose();
  });

  testWidgets(
      'como o main: com login guardado e servidor dormindo, initialize() '
      'termina logo e a tela de acordar aparece depois do prazo curto',
      (tester) async {
    final h = await _Harness.create();
    h.healthDelay = const Duration(milliseconds: 100); // lento e ainda 503

    // Igual ao main(): espera o initialize() e só então monta o app.
    var initialized = false;
    unawaited(h.controller.initialize().whenComplete(() => initialized = true));
    await tester.pump(const Duration(milliseconds: 50)); // < prazo curto
    expect(
      initialized,
      isTrue,
      reason: 'initialize() esperou o servidor acordar: nada seria desenhado',
    );

    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    expect(find.byType(HomeSplashScreen), findsOneWidget);
    expect(find.text(wakingText), findsNothing);
    expect(h.controller.sessionState, SessionState.notLoaded);

    // Passou do prazo curto: a tela de acordar cobre a inicial.
    await tester.pump(const Duration(milliseconds: 200));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.waking);
    expect(find.text(wakingText), findsOneWidget);

    // O servidor acorda: a sessão carrega sozinha e a tela some.
    h.up = true;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(h.controller.serverWakeStatus, ServerWakeStatus.awake);
    expect(find.text(wakingText), findsNothing);
    expect(h.controller.sessionState, SessionState.noProfile);
    h.controller.dispose();
  });

  testWidgets('sem SERVER_URL, initialize() continua esperando a sessão',
      (tester) async {
    final h = await _Harness.create(config: const AppConfig());
    await h.controller.initialize();

    expect(h.controller.sessionState, SessionState.noProfile);
    expect(h.healthCalls, 0);
    h.controller.dispose();
  });

  testWidgets('sem login, servidor lento não mostra a tela de acordar',
      (tester) async {
    final h = await _Harness.create(signedIn: false);
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(h.controller.serverWakeStatus, ServerWakeStatus.waking);
    expect(h.controller.showServerWake, isFalse);
    expect(find.text(wakingText), findsNothing);
    h.controller.dispose();
  });

  testWidgets('não publicado: não acorda nem manda sinal de vida',
      (tester) async {
    final h = await _Harness.create(config: const AppConfig());
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));

    expect(h.controller.sessionState, SessionState.noProfile);
    expect(h.controller.serverWakeStatus, ServerWakeStatus.idle);
    expect(h.controller.showServerWake, isFalse);
    expect(await h.controller.ensureServerAwake(), isTrue);
    expect(h.healthCalls, 0);
    h.controller.dispose();
  });

  testWidgets('sinal de vida chama /health a cada intervalo só com sessão e para ao sair',
      (tester) async {
    final h = await _Harness.create();
    h.up = true;
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.controller.sessionState, SessionState.noProfile);

    h.healthCalls = 0;
    await tester.pump(const Duration(seconds: 10));
    expect(h.healthCalls, 1);
    await tester.pump(const Duration(seconds: 20));
    expect(h.healthCalls, 3);

    await h.controller.signOut();
    await tester.pump();
    h.healthCalls = 0;
    await tester.pump(const Duration(seconds: 60));
    expect(h.healthCalls, 0);
    h.controller.dispose();
  });

  testWidgets('sem sessão não há sinal de vida', (tester) async {
    final h = await _Harness.create(signedIn: false);
    h.up = true;
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    h.healthCalls = 0;
    await tester.pump(const Duration(seconds: 60));
    expect(h.healthCalls, 0);
    h.controller.dispose();
  });

  testWidgets('aviso de reconexão só aparece depois do atraso e some ao reconectar',
      (tester) async {
    final h = await _Harness.create();
    h.up = true;
    h.meBody = _profileJson;
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.channels, hasLength(1));

    // Ainda sem conexão: só avisa depois de 5 s seguidos.
    expect(h.controller.isConnected, isFalse);
    await tester.pump(const Duration(milliseconds: 4800));
    expect(h.controller.showReconnecting, isFalse);
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.controller.showReconnecting, isTrue);

    // Conectou: some na hora.
    h.channels.single.incoming.add('{"event":"connected","payload":{}}');
    await tester.pump();
    expect(h.controller.isConnected, isTrue);
    expect(h.controller.showReconnecting, isFalse);

    // Queda curta: o relógio recomeça do zero.
    unawaited(h.channels.single.incoming.close());
    await tester.pump(const Duration(seconds: 3));
    expect(h.controller.isConnected, isFalse);
    expect(h.controller.showReconnecting, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(h.controller.showReconnecting, isTrue);
    h.controller.dispose();
  });

  testWidgets('tela de acordar cabe em 360 px sem estouro', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final h = await _Harness.create();
    await tester.pumpWidget(GuessTheNumberApp(controller: h.controller));
    unawaited(h.controller.initialize());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(wakingText), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(failedText), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    h.controller.dispose();
  });
}
