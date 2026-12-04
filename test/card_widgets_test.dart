import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/api_client.dart';
import 'package:guess_the_number/core/network/ws_client.dart';
import 'package:guess_the_number/core/state/game_controller.dart';
import 'package:guess_the_number/core/storage/local_storage.dart';
import 'package:guess_the_number/core/widgets/safe_rive_asset.dart';
import 'package:guess_the_number/features/game/cards/card_prompt_panel.dart';
import 'package:guess_the_number/features/game/cards/card_tray.dart';
import 'package:guess_the_number/features/game/cards/match_event_tile.dart';
import 'package:guess_the_number/features/game/game_screen.dart';
import 'package:guess_the_number/models/game_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';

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
    ValueChanged<CardType>? onInfo,
  }) => MaterialApp(
    home: Scaffold(
      body: CardTray(
        cards: cards,
        canUseActive: canUseActive,
        onUse: onUse ?? (_) {},
        onInfo: onInfo,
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

  testWidgets('tocar carta reativa pede a descrição, sem usar', (tester) async {
    final used = <CardType>[];
    final info = <CardType>[];
    await tester.pumpWidget(
      tray(
        cards: const [CardType.shield],
        canUseActive: true,
        onUse: used.add,
        onInfo: info.add,
      ),
    );

    await tester.tap(find.text('Escudo'));
    await tester.pump();
    expect(info, [CardType.shield]);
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

  group('CardPromptPanel', () {
    Widget panel(
      PendingPrompt prompt, {
      ValueChanged<bool>? onShield,
      ValueChanged<bool>? onFireball,
      ValueChanged<int>? onNewSecret,
      int? currentNumber,
    }) => MaterialApp(
      home: Scaffold(
        body: CardPromptPanel(
          prompt: prompt,
          nickOf: (id) => {'p1': 'Maxuel', 'p2': 'Bia'}[id] ?? id,
          maxRange: 100,
          onShield: onShield ?? (_) {},
          onFireball: onFireball ?? (_) {},
          onNewSecret: onNewSecret ?? (_) {},
          currentNumber: currentNumber,
        ),
      ),
    );

    PendingPrompt pr(PromptKind kind, {String id = 'a', int seconds = 10}) =>
        PendingPrompt(
          id: id,
          kind: kind,
          playerId: 'p1',
          attackerId: 'p2',
          deadline: clock.now().add(
            Duration(milliseconds: seconds * 1000 - 500),
          ),
        );

    testWidgets('aviso do Escudo mostra a contagem e responde', (tester) async {
      final answers = <bool>[];
      await tester.pumpWidget(
        panel(pr(PromptKind.shield), onShield: answers.add),
      );

      expect(
        find.text('🛡️ Bia chegou perto do seu número! Usar o Escudo?'),
        findsOneWidget,
      );
      expect(find.text('10 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('6 s'), findsOneWidget);

      await tester.tap(find.text('USAR ESCUDO'));
      await tester.tap(find.text('Não usar'));
      expect(answers, [true, false]);

      await tester.pump(const Duration(seconds: 30));
      expect(find.text('0 s'), findsOneWidget);
    });

    testWidgets('Bola de fogo responde usar ou passar', (tester) async {
      final answers = <bool>[];
      await tester.pumpWidget(
        panel(pr(PromptKind.fireball), onFireball: answers.add),
      );
      expect(
        find.text('❄️ Gelo na sua vez! Usar ☄️ Bola de fogo?'),
        findsOneWidget,
      );
      await tester.tap(find.text('USAR BOLA DE FOGO'));
      await tester.tap(find.text('Passar a vez'));
      expect(answers, [true, false]);
    });

    testWidgets('aviso de número novo envia o número digitado', (tester) async {
      final sent = <int>[];
      await tester.pumpWidget(
        panel(pr(PromptKind.newSecret, seconds: 20), onNewSecret: sent.add),
      );

      expect(
        find.text('🛡️ O Escudo funcionou! Escolha seu número novo (1 a 100).'),
        findsOneWidget,
      );
      expect(
        find.text('Se não escolher, um número será sorteado.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '101');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pump();
      expect(find.text('Digite um número entre 1 e 100.'), findsOneWidget);
      expect(sent, isEmpty);

      await tester.enterText(find.byType(TextField), '57');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pump();
      expect(sent, [57]);
    });

    testWidgets('número novo igual ao atual é recusado na hora', (
      tester,
    ) async {
      final sent = <int>[];
      await tester.pumpWidget(
        panel(
          pr(PromptKind.newSecret, seconds: 20),
          onNewSecret: sent.add,
          currentNumber: 42,
        ),
      );

      await tester.enterText(find.byType(TextField), '42');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pump();
      expect(
        find.text('Escolha um número diferente do atual.'),
        findsOneWidget,
      );
      expect(sent, isEmpty);

      await tester.enterText(find.byType(TextField), '43');
      await tester.tap(find.text('CONFIRMAR'));
      await tester.pump();
      expect(sent, [43]);
    });

    testWidgets('quem espera vê Aguardando {nick}', (tester) async {
      await tester.pumpWidget(
        panel(
          PendingPrompt(
            id: 'w',
            kind: PromptKind.waiting,
            playerId: 'p2',
            deadline: clock.now().add(const Duration(milliseconds: 9500)),
          ),
        ),
      );
      expect(find.text('Aguardando Bia…'), findsOneWidget);
      expect(find.text('10 s'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('mesmo aviso com novo prazo (resync) corrige a contagem', (
      tester,
    ) async {
      await tester.pumpWidget(panel(pr(PromptKind.shield, id: 'a')));
      expect(find.text('10 s'), findsOneWidget);

      await tester.pumpWidget(
        panel(pr(PromptKind.shield, id: 'a', seconds: 4)),
      );
      expect(find.text('4 s'), findsOneWidget);
    });

    testWidgets('novo id de aviso reinicia a contagem', (tester) async {
      await tester.pumpWidget(panel(pr(PromptKind.shield, id: 'a')));
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('4 s'), findsOneWidget);

      await tester.pumpWidget(
        panel(pr(PromptKind.shield, id: 'b', seconds: 20)),
      );
      expect(find.text('20 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('19 s'), findsOneWidget);
    });
  });

  group('MatchEventTile', () {
    Widget tile(MatchEvent e) => MaterialApp(
      home: Scaffold(
        body: MatchEventTile(
          event: e,
          nickOf: (id) => {'p1': 'Maxuel', 'p2': 'Bia'}[id] ?? id,
          myId: 'p1',
        ),
      ),
    );

    testWidgets('evento de Congelar usa os nicks', (tester) async {
      await tester.pumpWidget(
        tile(
          const MatchEvent(
            seq: 0,
            afterGuess: 0,
            kind: MatchEventKind.cardUsed,
            actorId: 'p2',
            targetId: 'p1',
            card: CardType.freeze,
          ),
        ),
      );
      expect(find.text('Bia usou ❄️ Congelar em você'), findsOneWidget);

      await tester.pumpWidget(
        tile(
          const MatchEvent(
            seq: 0,
            afterGuess: 0,
            kind: MatchEventKind.cardUsed,
            actorId: 'p1',
            targetId: 'p2',
            card: CardType.freeze,
          ),
        ),
      );
      expect(find.text('Você usou ❄️ Congelar em Bia'), findsOneWidget);
    });

    testWidgets('cópias dos demais eventos', (tester) async {
      Future<void> check(MatchEvent e, String text) async {
        await tester.pumpWidget(tile(e));
        expect(find.text(text), findsOneWidget);
      }

      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.frozenSkipped,
          actorId: 'p2',
        ),
        '❄️ Gelo: Bia perdeu a vez',
      );

      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.cardUsed,
          actorId: 'p2',
          targetId: 'p3',
          card: CardType.change,
        ),
        'Bia usou 🔄 Change em p3 — os dois têm números novos',
      );
      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.numberChanged,
          actorId: 'p2',
          card: CardType.swapNumber,
        ),
        '🃏 Bia trocou de número',
      );
      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.shieldActivated,
          actorId: 'p2',
          targetId: 'p1',
        ),
        '🛡️ Bia ativou o Escudo contra você',
      );
      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.fireballUsed,
          actorId: 'p2',
        ),
        '☄️ Bia usou Bola de fogo e quebrou o gelo',
      );
      await check(
        const MatchEvent(
          seq: 0,
          afterGuess: 0,
          kind: MatchEventKind.cardGained,
          actorId: 'p1',
          card: CardType.shield,
        ),
        'Você ganhou 🛡️ Escudo!',
      );
      await tester.pumpWidget(
        tile(
          const MatchEvent(
            seq: 0,
            afterGuess: 0,
            kind: MatchEventKind.numberChanged,
            actorId: 'p2',
            card: CardType.change,
          ),
        ),
      );
      expect(find.byType(ListTile), findsNothing);
    });
  });

  group('na tela de jogo', () {
    MatchState match({
      bool cardsEnabled = true,
      bool meLightning = false,
      List<CardType> myCards = const [],
      bool twoOpponents = false,
      List<(String, String, bool)>? opponents,
      List<GuessRecord> history = const [],
      List<MatchEvent> events = const [],
      PendingPrompt? prompt,
      ShieldDuel? duel,
    }) => MatchState(
      matchId: 'm1',
      hostId: 'p1',
      gameType: GameType.multiplayer,
      secretMode: SecretMode.random,
      maxRange: 100,
      status: MatchStatus.inProgress,
      currentTurnPlayerId: 'p1',
      cardsEnabled: cardsEnabled,
      history: history,
      events: events,
      pendingPrompt: prompt,
      shieldDuel: duel,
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
      // Tela alta para a lista do histórico montar todos os itens.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
      expect(find.byIcon(Icons.style), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('CHUTAR'), findsOneWidget);
      expect(find.textContaining('Raio'), findsNothing);
      controller.dispose();
    });

    testWidgets('tocar Congelar com 1 adversário usa direto', (tester) async {
      final controller = await pump(tester, match(myCards: [CardType.freeze]));

      expect(find.byType(CardTray), findsOneWidget);
      // Contagem de cartas: ícone (a fonte do navegador não tem 🂠) + número.
      expect(find.byIcon(Icons.style), findsNWidgets(2));
      expect(find.text('2'), findsOneWidget);
      expect(find.textContaining('🂠'), findsNothing);

      await tester.tap(find.text('Congelar'));
      await tester.pumpAndSettle();

      // Um só adversário: pede confirmação e explica a carta.
      expect(controller.cardUses, isEmpty);
      expect(find.text('❄️ Congelar'), findsOneWidget);
      expect(find.text(CardType.freeze.descriptionPt), findsOneWidget);
      expect(find.text('Usar em Bia'), findsOneWidget);

      await tester.tap(find.text('Usar em Bia'));
      await tester.pumpAndSettle();
      expect(controller.cardUses, [(CardType.freeze, 'p2', null)]);
      controller.dispose();
    });

    testWidgets('Cancelar na confirmação não envia nada', (tester) async {
      final controller = await pump(tester, match(myCards: [CardType.freeze]));

      await tester.tap(find.text('Congelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Usar em Bia'), findsNothing);
      expect(controller.cardUses, isEmpty);
      controller.dispose();
    });

    testWidgets('tocar o Escudo mostra a descrição e não usa a carta', (
      tester,
    ) async {
      final controller = await pump(tester, match(myCards: [CardType.shield]));

      await tester.tap(find.text('Escudo'));
      await tester.pump();

      expect(
        find.textContaining(CardType.shield.descriptionPt),
        findsOneWidget,
      );
      expect(controller.cardUses, isEmpty);
      controller.dispose();
    });

    testWidgets('o palpite é limpo depois de chutar, inclusive com Raio', (
      tester,
    ) async {
      final controller = await pump(tester, match());

      await tester.enterText(find.byType(TextField), '50');
      await tester.tap(find.text('CHUTAR'));
      await tester.pump();
      expect(controller.guesses, [('p2', 50)]);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      // Digitou algo e foi atingido pelo Raio: o chute sorteado limpa o campo.
      await tester.enterText(find.byType(TextField), '77');
      controller.setMatch(match(meLightning: true));
      await tester.pump();
      await tester.tap(find.text('CHUTAR ⚡'));
      await tester.pump();
      controller.setMatch(match());
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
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
      expect(find.text(CardType.freeze.descriptionPt), findsOneWidget);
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
      expect(find.text(CardType.swapNumber.descriptionPt), findsOneWidget);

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

    GuessRecord guess(
      int turn,
      String from,
      String fromNick,
      String target,
      String targetNick,
      int value,
      GuessHint hint,
    ) => GuessRecord(
      turnNumber: turn,
      fromPlayerId: from,
      fromNick: fromNick,
      targetPlayerId: target,
      targetNick: targetNick,
      guessValue: value,
      hint: hint,
      createdAt: DateTime(2026, 12, 3),
    );

    PendingPrompt prompt(
      PromptKind kind,
      String playerId, {
      String? attacker,
    }) => PendingPrompt(
      id: 'pr1',
      kind: kind,
      playerId: playerId,
      attackerId: attacker,
      deadline: clock.now().add(const Duration(milliseconds: 9500)),
    );

    testWidgets('quem espera vê Aguardando {nick} com contagem', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(prompt: prompt(PromptKind.waiting, 'p2')),
      );

      expect(find.text('Aguardando Bia…'), findsOneWidget);
      expect(find.text('10 s'), findsOneWidget);
      expect(find.text('CHUTAR'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('7 s'), findsOneWidget);
      controller.dispose();
    });

    testWidgets('dono do aviso do Escudo vê o aviso no lugar do chute', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(prompt: prompt(PromptKind.shield, 'p1', attacker: 'p2')),
      );

      expect(
        find.text('🛡️ Bia chegou perto do seu número! Usar o Escudo?'),
        findsOneWidget,
      );
      expect(find.text('CHUTAR'), findsNothing);
      controller.dispose();
    });

    testWidgets('duelo: faixa e alvo travado para o atacante', (tester) async {
      final controller = await pump(
        tester,
        match(
          twoOpponents: true,
          duel: const ShieldDuel(attackerId: 'p1', targetId: 'p3'),
        ),
      );

      expect(
        find.text('🛡️ Caio ativou o Escudo! Você tem 1 chute extra.'),
        findsOneWidget,
      );
      final bia = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Bia'),
      );
      final caio = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Caio'),
      );
      expect(bia.onSelected, isNull);
      expect(caio.selected, isTrue);

      await tester.enterText(find.byType(TextField), '50');
      await tester.tap(find.text('CHUTAR'));
      await tester.pump();
      expect(controller.guesses, [('p3', 50)]);
      controller.dispose();
    });

    testWidgets('linha do tempo intercala eventos e palpites, novos primeiro', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          history: [
            guess(1, 'p1', 'Maxuel', 'p2', 'Bia', 10, GuessHint.higher),
            guess(2, 'p2', 'Bia', 'p1', 'Maxuel', 20, GuessHint.lower),
          ],
          events: const [
            MatchEvent(
              seq: 0,
              afterGuess: 1,
              kind: MatchEventKind.cardUsed,
              actorId: 'p2',
              targetId: 'p1',
              card: CardType.freeze,
            ),
            MatchEvent(
              seq: 1,
              afterGuess: 2,
              kind: MatchEventKind.frozenSkipped,
              actorId: 'p1',
            ),
          ],
        ),
      );

      final order = [
        find.text('❄️ Gelo: você perdeu a vez'),
        find.text('Bia → Maxuel'),
        find.text('Bia usou ❄️ Congelar em você'),
        find.text('Você → Bia'),
      ];
      for (final f in order) {
        expect(f, findsOneWidget);
      }
      final ys = [for (final f in order) tester.getTopLeft(f).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      controller.dispose();
    });

    testWidgets('palpite antigo aparece como (antiga) na tela', (tester) async {
      final controller = await pump(
        tester,
        match(
          history: [
            guess(1, 'p2', 'Bia', 'p3', 'Caio', 10, GuessHint.higher),
            guess(2, 'p2', 'Bia', 'p3', 'Caio', 30, GuessHint.higher),
          ],
          twoOpponents: true,
          events: const [
            MatchEvent(
              seq: 0,
              afterGuess: 1,
              kind: MatchEventKind.numberChanged,
              actorId: 'p3',
              card: CardType.swapNumber,
            ),
          ],
        ),
      );

      expect(find.textContaining('(antiga)'), findsOneWidget);
      expect(find.textContaining('MAIOR que 10'), findsOneWidget);
      controller.dispose();
    });

    testWidgets('minha dica privada antiga aparece como (antiga)', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          history: [
            guess(1, 'p1', 'Maxuel', 'p2', 'Bia', 10, GuessHint.higher),
          ],
          events: const [
            MatchEvent(
              seq: 0,
              afterGuess: 1,
              kind: MatchEventKind.numberChanged,
              actorId: 'p2',
              card: CardType.shield,
            ),
          ],
        ),
      );

      expect(find.textContaining('Dica privada'), findsOneWidget);
      expect(find.textContaining('(antiga)'), findsNWidgets(2));
      controller.dispose();
    });

    testWidgets('faixa revelada fica (antiga) após troca de número', (
      tester,
    ) async {
      final controller = await pump(
        tester,
        match(
          events: const [
            MatchEvent(
              seq: 0,
              afterGuess: 0,
              kind: MatchEventKind.rangeRevealed,
              actorId: 'p1',
              targetId: 'p2',
              card: CardType.revealRange,
              rangeMin: 10,
              rangeMax: 20,
            ),
            MatchEvent(
              seq: 1,
              afterGuess: 0,
              kind: MatchEventKind.numberChanged,
              actorId: 'p2',
              card: CardType.change,
            ),
          ],
        ),
      );

      expect(find.textContaining('entre 10 e 20'), findsOneWidget);
      expect(find.textContaining('(antiga)'), findsOneWidget);
      controller.dispose();
    });

    testWidgets('novo cardGained mostra SnackBar; antigos não', (tester) async {
      const old = MatchEvent(
        seq: 0,
        afterGuess: 0,
        kind: MatchEventKind.cardGained,
        actorId: 'p1',
        card: CardType.freeze,
      );
      final controller = await pump(tester, match(events: const [old]));
      expect(find.byType(SnackBar), findsNothing);

      controller.setMatch(
        match(
          events: const [
            old,
            MatchEvent(
              seq: 1,
              afterGuess: 0,
              kind: MatchEventKind.cardGained,
              actorId: 'p1',
              card: CardType.lightning,
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Você ganhou ⚡ Raio!'),
        ),
        findsOneWidget,
      );
      controller.dispose();
    });

    MatchEvent gained(int seq, CardType card) => MatchEvent(
      seq: seq,
      afterGuess: 0,
      kind: MatchEventKind.cardGained,
      actorId: 'p1',
      card: card,
    );

    testWidgets('resync com os mesmos eventos não repete; carta nova avisa', (
      tester,
    ) async {
      final first = [gained(0, CardType.freeze), gained(1, CardType.shield)];
      final controller = await pump(tester, match(events: first));

      // Resync: o servidor reenvia o mesmo estado (objeto novo, mesmos seqs).
      controller.setMatch(match(events: [...first]));
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);

      // Carta ganha depois do resync aparece uma vez.
      controller.setMatch(
        match(events: [...first, gained(2, CardType.change)]),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Você ganhou 🔄 Change!'),
        ),
        findsOneWidget,
      );
      controller.dispose();
    });

    testWidgets('partida nova só anota o seq, sem avisar', (tester) async {
      final controller = await pump(
        tester,
        match(events: [gained(0, CardType.freeze)]),
      );

      final other = match(events: [gained(0, CardType.lightning)]);
      controller.setMatch(
        MatchState(
          matchId: 'm2',
          hostId: other.hostId,
          gameType: other.gameType,
          secretMode: other.secretMode,
          maxRange: other.maxRange,
          status: other.status,
          currentTurnPlayerId: other.currentTurnPlayerId,
          cardsEnabled: true,
          players: other.players,
          events: other.events,
        ),
      );
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);
      controller.dispose();
    });
  });
}

class _GameTestController extends GameController {
  _GameTestController(LocalStorage storage)
    : super(
        storage: storage,
        apiClient: ApiClient(
          host: '127.0.0.1:1', idToken: () async => 'tok:p1',
          // Sem perfil e sem perfil antigo, como o servidor responde.
          httpClient: MockClient(
            (request) async => http.Response(
              request.url.path == '/me/migrate'
                  ? '{"error":"Nenhum perfil antigo para recuperar."}'
                  : '{}',
              404,
            ),
          ),
        ),
        wsClient: WsClient(idToken: () async => 'tok:p1'),
        auth: FakeAuthService()..signedInAs('p1'),
      );

  @override
  String get playerId => 'p1';

  MatchState? match;
  final guesses = <(String, int?)>[];
  final cardUses = <(CardType, String?, int?)>[];

  @override
  MatchState? get currentMatch => match;

  void setMatch(MatchState state) {
    match = state;
    notifyListeners();
  }

  @override
  void submitGuess({required String targetPlayerId, int? guessValue}) {
    guesses.add((targetPlayerId, guessValue));
  }

  @override
  void useCard(CardType card, {String? targetPlayerId, int? newSecret}) {
    cardUses.add((card, targetPlayerId, newSecret));
  }
}
