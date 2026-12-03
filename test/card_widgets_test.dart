import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_number/core/network/api_client.dart';
import 'package:game_number/core/network/ws_client.dart';
import 'package:game_number/core/state/game_controller.dart';
import 'package:game_number/core/storage/local_storage.dart';
import 'package:game_number/core/widgets/safe_rive_asset.dart';
import 'package:game_number/features/game/cards/card_tray.dart';
import 'package:game_number/features/game/game_screen.dart';
import 'package:game_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SafeRiveAsset.useFallbackInTests = true;
  });

  tearDown(() {
    SafeRiveAsset.useFallbackInTests = false;
  });

  Widget tray({
    required List<CardType> cards,
    required bool canUseActive,
    ValueChanged<CardType>? onUse,
  }) => MaterialApp(
    home: Scaffold(
      body: CardTray(
        cards: cards,
        canUseActive: canUseActive,
        onUse: onUse ?? (_) {},
      ),
    ),
  );

  testWidgets('bandeja mostra 3 espaços e o Escudo sem toque', (tester) async {
    final used = <CardType>[];
    await tester.pumpWidget(
      tray(cards: const [CardType.shield], canUseActive: true, onUse: used.add),
    );

    expect(find.byKey(const ValueKey('card-slot')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-slot-empty')), findsNWidgets(2));
    expect(find.text('Escudo'), findsOneWidget);

    await tester.tap(find.text('Escudo'));
    await tester.pump();
    expect(used, isEmpty);
  });

  testWidgets('carta ativa na minha vez chama onUse', (tester) async {
    final used = <CardType>[];
    await tester.pumpWidget(
      tray(cards: const [CardType.freeze], canUseActive: true, onUse: used.add),
    );

    await tester.tap(find.text('Congelar'));
    await tester.pump();
    expect(used, [CardType.freeze]);
  });

  testWidgets('fora da vez a carta não é tocável', (tester) async {
    final used = <CardType>[];
    await tester.pumpWidget(
      tray(
        cards: const [CardType.freeze],
        canUseActive: false,
        onUse: used.add,
      ),
    );

    await tester.tap(find.text('Congelar'));
    await tester.pump();
    expect(used, isEmpty);
  });

  group('na tela de jogo', () {
    MatchState match({
      bool cardsEnabled = true,
      bool meLightning = false,
      List<CardType> myCards = const [],
      bool twoOpponents = false,
      List<(String, String, bool)>? opponents,
    }) => MatchState(
      matchId: 'm1',
      hostId: 'p1',
      gameType: GameType.multiplayer,
      secretMode: SecretMode.random,
      maxRange: 100,
      status: MatchStatus.inProgress,
      currentTurnPlayerId: 'p1',
      cardsEnabled: cardsEnabled,
      players: [
        MatchPlayer(
          playerId: 'p1',
          nick: 'Maxuel',
          color: PlayerColor.blue,
          hasChosenSecret: true,
          secretNumber: 42,
          cards: myCards,
          cardCount: myCards.length,
          hasLightning: meLightning,
        ),
        for (final (id, nick, frozen)
            in opponents ??
                [('p2', 'Bia', false), if (twoOpponents) ('p3', 'Caio', false)])
          MatchPlayer(
            playerId: id,
            nick: nick,
            color: PlayerColor.red,
            hasChosenSecret: true,
            cardCount: 2,
            isFrozen: frozen,
          ),
      ],
    );

    Future<_GameTestController> pump(
      WidgetTester tester,
      MatchState state,
    ) async {
      SharedPreferences.setMockInitialValues({'rn_player_id': 'p1'});
      final controller = _GameTestController(await LocalStorage.init());
      await controller.initialize();
      controller.match = state;
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(controller: controller, onExitToDashboard: () {}),
        ),
      );
      await tester.pump();
      return controller;
    }

    testWidgets('com Raio o palpite vira CHUTAR ⚡ e envia sem número', (
      tester,
    ) async {
      final controller = await pump(tester, match(meLightning: true));

      expect(
        find.text(
          '⚡ Você foi atingido pelo Raio: o número desta vez será sorteado.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('CHUTAR'), findsNothing);

      await tester.tap(find.text('CHUTAR ⚡'));
      await tester.pump();

      expect(controller.guesses, [('p2', null)]);
      controller.dispose();
    });

    testWidgets('cartas desligadas: sem bandeja, contagem nem Raio', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          cardsEnabled: false,
          meLightning: true,
          myCards: [CardType.freeze],
        ),
      );

      expect(find.byType(CardTray), findsNothing);
      expect(find.textContaining('🂠'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('CHUTAR'), findsOneWidget);
      expect(find.textContaining('Raio'), findsNothing);
      controller.dispose();
    });

    testWidgets('tocar Congelar com 1 adversário usa direto', (tester) async {
      final controller = await pump(tester, match(myCards: [CardType.freeze]));

      expect(find.byType(CardTray), findsOneWidget);
      expect(find.textContaining('🂠 2'), findsOneWidget);
      await tester.tap(find.text('Congelar'));
      await tester.pump();

      expect(controller.cardUses, [(CardType.freeze, 'p2', null)]);
      controller.dispose();
    });

    testWidgets('Congelar com 3 adversários: diálogo omite o congelado', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          myCards: [CardType.freeze],
          opponents: const [
            ('p2', 'Bia', false),
            ('p3', 'Caio', true),
            ('p4', 'Davi', false),
          ],
        ),
      );

      await tester.tap(find.text('Congelar'));
      await tester.pumpAndSettle();

      expect(find.text('Usar ❄️ Congelar em quem?'), findsOneWidget);
      final dialog = find.byType(SimpleDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('Bia')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('Davi')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('Caio')),
        findsNothing,
      );

      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Davi')),
      );
      await tester.pumpAndSettle();
      expect(controller.cardUses, [(CardType.freeze, 'p4', null)]);
      controller.dispose();
    });

    testWidgets('Congelar com todos congelados: nada é enviado e avisa', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          myCards: [CardType.freeze],
          opponents: const [('p2', 'Bia', true), ('p3', 'Caio', true)],
        ),
      );

      await tester.tap(find.text('Congelar'));
      await tester.pumpAndSettle();

      expect(find.byType(SimpleDialog), findsNothing);
      expect(
        find.text('Todos os adversários já estão congelados.'),
        findsOneWidget,
      );
      expect(controller.cardUses, isEmpty);
      controller.dispose();
    });

    testWidgets('diálogo de alvo lista os adversários e envia o escolhido', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(myCards: [CardType.lightning], twoOpponents: true),
      );

      await tester.tap(find.text('Raio'));
      await tester.pumpAndSettle();
      expect(find.text('Usar ⚡ Raio em quem?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Caio'),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.cardUses, [(CardType.lightning, 'p3', null)]);
      controller.dispose();
    });

    testWidgets('Coringa trocar valida o número e envia', (tester) async {
      final controller = await pump(
        tester,
        match(myCards: [CardType.swapNumber]),
      );

      await tester.tap(find.text('Coringa: trocar número'));
      await tester.pumpAndSettle();
      expect(find.text('Escolha seu número novo (1 a 100)'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '42');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pump();
      expect(
        find.text('Escolha um número diferente do atual.'),
        findsOneWidget,
      );
      expect(controller.cardUses, isEmpty);

      await tester.enterText(find.byType(TextField).last, '57');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pumpAndSettle();
      expect(controller.cardUses, [(CardType.swapNumber, null, 57)]);
      controller.dispose();
    });
  });
}

class _GameTestController extends GameController {
  _GameTestController(LocalStorage storage)
    : super(
        storage: storage,
        apiClient: ApiClient(
          host: '127.0.0.1:1',
          httpClient: MockClient((_) async => http.Response('{}', 404)),
        ),
        wsClient: WsClient(),
      );

  MatchState? match;
  final guesses = <(String, int?)>[];
  final cardUses = <(CardType, String?, int?)>[];

  @override
  MatchState? get currentMatch => match;

  @override
  void submitGuess({required String targetPlayerId, int? guessValue}) {
    guesses.add((targetPlayerId, guessValue));
  }

  @override
  void useCard(CardType card, {String? targetPlayerId, int? newSecret}) {
    cardUses.add((card, targetPlayerId, newSecret));
  }
}
