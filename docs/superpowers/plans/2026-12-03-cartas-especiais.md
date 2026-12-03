# Cartas Especiais — Plano de Implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 7 cartas especiais na partida (3 espaços por jogador, Escudo inicial), decididas pelo servidor, com opção Ligadas/Desligadas e Bot usando cartas.

**Architecture:** O servidor (`../backend_game_number`) guarda as cartas e efeitos dentro do `MatchState` (imutável, via `copyWith`) e os envia filtrados por jogador em `match_state` — assim reconexão/`resync` restauram tudo sem código novo. Regras puras e sorteios ficam em `CardRules` (injetável nos testes); o `MatchEngine` orquestra a vez; o `WsHandler` recebe as novas ações, agenda os prazos dos avisos e conduz o Bot. O app só exibe e envia ações.

**Tech Stack:** Dart 3 / shelf + shelf_web_socket (backend), Flutter (app), `package:test` e `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-03-cartas-especiais-design.md`

## Global Constraints
- 3 espaços por jogador; ao entrar em `inProgress`, todo jogador vivo recebe 1 🛡️ Escudo. Espaços cheios = não ganha carta.
- Começo de cada vez do jogador (inclusive vez que será perdida por congelamento): se tem espaço, **25%** de ganhar carta; **60%** se, desde a vez anterior dele, algum adversário chutou a **10 ou menos** do número dele sem acertar. As 7 cartas com chances iguais (inclusive Escudo).
- Na sua vez: até **1 carta ativa** (Congelar, Coringa trocar, Coringa de margem, Raio, Change) e depois o chute, que encerra a vez. Escudo e Bola de fogo são reações e não contam.
- Escudo: chute que erra por **1 a 6** → aviso de **10 s** ao alvo; usou → atacante ganha **1 chute extra** na hora (com a dica do 1º chute); errou → alvo escolhe número novo em **20 s** (senão sorteado). Chute extra não dispara outro Escudo. Escudo é gasto nos dois casos.
- Bola de fogo: aviso de **10 s** no começo da vez congelada; sem resposta = passa a vez.
- Coringa de margem: faixa de **11** números contendo o número do alvo, posição sorteada, limitada a 1..faixa da partida. Só quem usou vê.
- Raio: na próxima vez **jogada** do alvo, o número é sorteado pelo servidor **depois** que ele confirma o alvo (o app não envia número).
- Change: os dois recebem números novos sorteados (diferentes dos atuais).
- Coringa trocar: número novo escolhido pelo jogador, diferente do atual, em qualquer modo.
- Opção `cardsEnabled`: padrão **true** quando o campo falta na API (REST/WS); no `MatchEngine` o padrão é **false** (testes atuais seguem clássicos). Desligadas = jogo idêntico ao atual.
- Nenhum dado enviado a um jogador revela cartas, números ou faixas alheias. Pausas só acontecem quando o jogador tem a carta.
- Todo texto de interface em pt-BR (cópias na Task 12/13).
- Git: o backend ganha um repositório **local** na Task 0 (aprovado pelo usuário; `data/` e `.dart_tool/` ignorados) e cada task de backend termina com commit lá. O app commita na branch `feat/cartas-especiais`. **Nada de push** em nenhum dos dois.

## Review Focus
1. Prazo de aviso vencendo com o dono **desconectado** → a partida segue (Task 9).
2. Jogador eliminado (inclusive por queda) enquanto um aviso ou duelo do Escudo o envolve → nada trava (Task 7).
3. Vazamento no JSON: outro jogador não pode receber `cards`, `inDanger`, faixa revelada nem o tipo do aviso alheio (Task 1).
4. Cadeias de congelamento com 3+ jogadores e 1x1 (a vez volta para quem congelou) (Task 5).
5. Cartas desligadas: sem mão, sem sorteio, `use_card` recusado, Escudo nunca pausa (Task 3).

---

### Task 0: Branch e documentos

- [ ] **Step 1:** No app, commitar a correção do nick já pronta na branch atual (`lib/core/state/game_controller.dart`, `lib/core/storage/local_storage.dart`, `test/game_controller_profile_test.dart`, `test/support/fake_ws_server.dart`) com a mensagem `Recupera o perfil existente ao entrar com o mesmo nick em outro aparelho`.
- [ ] **Step 2:** `git checkout -b feat/cartas-especiais` e commitar spec + este plano (`docs: design e plano das cartas especiais`).
- [ ] **Step 3:** No backend: `git init`, `.gitignore` com `.dart_tool/`, `data/`, `*.tmp`; commit inicial `Estado inicial do backend (com reconexão e recuperação de perfil por nick)`. Rodar `dart test` antes → 28/28.

### Task 1: Modelos das cartas e serialização filtrada (backend)

**Files:**
- Create: `../backend_game_number/lib/models/card_models.dart`
- Modify: `../backend_game_number/lib/models/game_models.dart` (exporta `card_models.dart`; `MatchPlayer`, `MatchState`)
- Modify: `../backend_game_number/lib/services/match_engine.dart` (trocar as construções `MatchState(...)` por `copyWith`)
- Test: `../backend_game_number/test/card_models_test.dart`

**Interfaces:**
- Produces (`card_models.dart`):
  - `enum CardType { freeze, fireball, swapNumber, revealRange, lightning, change, shield }` com `bool get isActive` (freeze, swapNumber, revealRange, lightning, change), `bool get needsTarget` (freeze, revealRange, lightning, change), `static CardType fromKey(String)`.
  - `enum MatchEventKind { cardGained, cardUsed, rangeRevealed, numberChanged, frozenSkipped, fireballUsed, shieldActivated }`
  - `class MatchEvent { int seq; int afterGuess; MatchEventKind kind; String actorId; String? targetId; CardType? card; String? visibleTo; int? rangeMin; int? rangeMax; bool isVisibleTo(String viewerId); Map<String,dynamic> toJson(); }` — `visibleTo == null` = público; `afterGuess` = `history.length` no momento.
  - `enum PromptKind { shield, fireball, newSecret }`
  - `class PendingPrompt { String id; PromptKind kind; String playerId; String? attackerId; DateTime deadline; Map<String,dynamic> toSanitizedJson({required String viewerId}); }` — dono recebe `{id, kind, playerId, attackerId, deadline}`; os demais `{id, kind: 'waiting', playerId, deadline}`.
  - `class ShieldDuel { String attackerId; String targetId; Map<String,dynamic> toJson(); }`
- Produces (`game_models.dart`):
  - `MatchPlayer` + `List<CardType> cards = const []`, `bool isFrozen = false`, `bool hasLightning = false`, `bool inDanger = false` (no `copyWith` também). JSON: `cardCount`, `isFrozen`, `hasLightning` para todos; `cards` (nomes) só se `playerId == viewerId`; `inDanger` nunca.
  - `MatchState` + `bool cardsEnabled = false`, `bool cardUsedThisTurn = false`, `PendingPrompt? pendingPrompt`, `ShieldDuel? shieldDuel`, `List<MatchEvent> events = const []`; `MatchState copyWith({MatchStatus? status, String? currentTurnPlayerId, bool clearCurrentTurn = false, String? winnerId, List<MatchPlayer>? players, List<GuessRecord>? history, Map<String,int>? xpGainedByPlayer, bool? cardsEnabled, bool? cardUsedThisTurn, PendingPrompt? pendingPrompt, bool clearPendingPrompt = false, ShieldDuel? shieldDuel, bool clearShieldDuel = false, List<MatchEvent>? events})`. JSON acrescenta `cardsEnabled`, `cardUsedThisTurn`, `pendingPrompt` (filtrado), `shieldDuel`, `events` (só os visíveis ao viewer).

- [ ] **Step 1: Testes que falham** em `test/card_models_test.dart`:
  - `'dono vê as próprias cartas; os outros só a quantidade'`: player p1 com `[shield, freeze]`; `toSanitizedJson(viewerId:'p2')` → `cardCount == 2`, `containsKey('cards') == false`, `containsKey('inDanger') == false`; viewer `p1` → `cards == ['shield','freeze']`.
  - `'evento privado só aparece para quem pode ver'`: `MatchState` com evento `rangeRevealed` `visibleTo:'p1'` e um `cardUsed` público → JSON de `p2` tem 1 evento (o público), de `p1` tem 2.
  - `'aviso pendente mostra o tipo só para o dono'`: prompt `shield` de `p2` → JSON de `p2`: `kind == 'shield'`, `attackerId == 'p1'`; de `p1`: `kind == 'waiting'` sem `attackerId`.
  - `'copyWith preserva campos e limpa os opcionais pedidos'`: `copyWith(clearPendingPrompt: true)` zera `pendingPrompt` e mantém `events`/`cardsEnabled`.
- [ ] **Step 2:** `dart test test/card_models_test.dart` → FAIL (tipos inexistentes).
- [ ] **Step 3:** Implementar os modelos e trocar as 4 construções `MatchState(...)` do `match_engine.dart` (`_choosingPhaseState`, `makeGuess`, `_eliminateFromMatch`, `_finalizeMatch`) por `match.copyWith(...)`.
- [ ] **Step 4:** `dart test` (suíte inteira) → PASS (28 antigos + 4 novos); `dart analyze` sem erros.

### Task 2: `CardRules` — regras puras e sorteios (backend)

**Files:**
- Create: `../backend_game_number/lib/services/card_rules.dart`
- Test: `../backend_game_number/test/card_rules_test.dart`

**Interfaces:**
- Produces: `class CardRules` com constantes `maxSlots = 3`, `dropChance = 0.25`, `dangerDropChance = 0.60`, `dangerDistance = 10`, `shieldDistance = 6`, `revealWindowSize = 11`; campos `Duration shieldPromptTime` (10 s), `fireballPromptTime` (10 s), `newSecretPromptTime` (20 s); construtor `CardRules({Random? random, Duration shieldPromptTime, Duration fireballPromptTime, Duration newSecretPromptTime})`; métodos (não-`final`, para os testes do motor sobrescreverem):
  - `List<CardType> initialHand()` → `[CardType.shield]`
  - `CardType? rollDrop({required int handSize, required bool inDanger})` — `null` se `handSize >= 3` ou o sorteio falhar; senão carta uniforme entre as 7.
  - `({int min, int max}) revealWindow({required int secret, required int maxRange})` — 11 números contendo `secret`, dentro de 1..maxRange.
  - `int newRandomSecret({required int current, required int maxRange})` — diferente de `current`.

- [ ] **Step 1: Testes que falham** (usar um `_ScriptedRandom implements Random` com filas de `nextDouble`/`nextInt`):
  - `'mão inicial é um Escudo'`.
  - `'sem espaço não sorteia'`: `rollDrop(handSize: 3, inDanger: true)` → `null` sem consumir o random.
  - `'25% normal e 60% em perigo'`: `nextDouble` 0.24 → carta; 0.25 → null; com `inDanger` 0.59 → carta; 0.60 → null.
  - `'faixa revelada tem 11 números, contém o segredo e respeita os limites'`: para secret 1, 50, 100 (maxRange 100) e 10 sorteios cada: `max - min == 10`, `min <= secret <= max`, `min >= 1`, `max <= 100`.
  - `'número novo sorteado nunca repete o atual'`: com `nextInt` roteirizado para devolver o atual primeiro → resultado ≠ atual.
- [ ] **Step 2:** `dart test test/card_rules_test.dart` → FAIL.
- [ ] **Step 3:** Implementar `card_rules.dart`.
- [ ] **Step 4:** `dart test test/card_rules_test.dart` → PASS.

### Task 3: Opção Ligadas/Desligadas e mão inicial (backend)

**Files:**
- Modify: `lib/services/match_engine.dart`, `lib/services/lobby_service.dart`, `lib/routes/ws_handler.dart` (`create_lobby`, `update_lobby_config`), `lib/routes/rest_routes.dart` (`/matches/single`) — todos em `../backend_game_number`
- Test: `../backend_game_number/test/cards_engine_test.dart` (novo), `test/server_integration_test.dart`

**Interfaces:**
- Consumes: `CardRules` (Task 2), modelos (Task 1).
- Produces: `MatchEngine({..., CardRules? cardRules})`; `createSinglePlayerMatch({..., bool cardsEnabled = false})`; `createMultiplayerMatch({..., bool cardsEnabled = false})`; `LobbyRoom.cardsEnabled` (padrão `true`, no `toJson`); `LobbyService.createLobby({..., bool cardsEnabled = true})`, `updateLobbyConfig({..., bool? cardsEnabled})`; `startMatch` repassa. WS `create_lobby`/`update_lobby_config` leem `payload['cardsEnabled']` (bool?; ausente no create = true). REST lê `body['cardsEnabled']` (ausente = true). A mão inicial (`cardRules.initialHand()`) é dada no momento em que a partida entra em `inProgress` (criação aleatória ou fim do `_choosingPhaseState`), só se `cardsEnabled`.
- Helper de teste (em `cards_engine_test.dart`): `class _ScriptedCardRules extends CardRules` com fila `drops` (sobrescreve `rollDrop` para tirar da fila, `null` quando vazia) e `revealWindow`/`newRandomSecret` determinísticos; `startCardsMatch({required List<int> secrets, int maxRange = 100})` cria multiplayer `chosen` com `cardsEnabled: true` e envia os segredos (retorna o estado em `inProgress`).

- [ ] **Step 1: Testes que falham:**
  - `'com cartas ligadas todos começam com um Escudo'` (multiplayer chosen e single random).
  - `'cartas desligadas: sem mão, sem sorteio, use_card recusado e Escudo não pausa'`: `cardsEnabled: false`, drops roteirizados não aparecem após 3 vezes; `useCard` lança `StateError`; chute a 3 do segredo passa a vez sem `pendingPrompt`.
  - Integração: `'POST /matches/single sem cardsEnabled cria partida com cartas'` (`cardsEnabled == true`, `players[0].cards == ['shield']`) e `'create_lobby com cardsEnabled false reflete no lobby_updated'`.
- [ ] **Step 2:** Rodar → FAIL.
- [ ] **Step 3:** Implementar o repasse da opção e a mão inicial.
- [ ] **Step 4:** `dart test` → PASS (suíte inteira).

### Task 4: Sorteio no começo da vez e uso das cartas ativas (backend)

**Files:** Modify `../backend_game_number/lib/services/match_engine.dart`; Test `test/cards_engine_test.dart`

**Interfaces:**
- Produces: interno `_beginTurn(MatchState, String playerId)`, chamado sempre que a vez passa a um jogador (início da partida, depois de chute, pulo ou eliminação) quando `cardsEnabled`: `rollDrop(handSize, inDanger)` → adiciona carta + evento privado `cardGained`; zera `inDanger` e `cardUsedThisTurn`. (O tratamento de congelado entra na Task 5, no fim deste método.) `makeGuess` marca `inDanger` no alvo quando erra por ≤ 10.
- Produces: `MatchState useCard({required String matchId, required String playerId, required CardType card, String? targetPlayerId, int? newSecret})`. Nos testes, cartas chegam à mão pelo drop roteirizado.
- Validações (`StateError`/`ArgumentError`): cartas ligadas; `inProgress`; sem `pendingPrompt` e sem `shieldDuel`; é a vez do jogador; `!cardUsedThisTurn`; tem a carta; `card.isActive`; alvo vivo e adversário quando `needsTarget`; Congelar não em alvo já congelado; Coringa trocar com `newSecret` em 1..maxRange e ≠ atual.
- Efeitos (remove a carta, `cardUsedThisTurn = true`):
  - freeze → `target.isFrozen = true`; evento público `cardUsed`.
  - swapNumber → novo segredo; evento público `numberChanged(card: swapNumber)` (sem número).
  - revealRange → evento público `cardUsed` + evento privado `rangeRevealed(min,max)` para o jogador.
  - lightning → `target.hasLightning = true`; evento público `cardUsed`.
  - change → `newRandomSecret` para os dois; evento público `cardUsed` + `numberChanged(card: change)` para cada um.

- [ ] **Step 1: Testes que falham:**
  - Sorteio: `'ganha carta no começo da vez quando o sorteio acerta'` (drop roteirizado `freeze` → a mão do próximo jogador vira `[shield, freeze]` e há evento `cardGained` visível só a ele); `'chute a 10 ou menos marca perigo e o sorteio usa a chance de perigo'` (o `_ScriptedCardRules` registra o `inDanger` recebido → `true` só na vez seguinte do alvo; depois volta a `false`).
  - Cartas (uma por carta + validações): `'Congelar marca o alvo e avisa todos'`, `'Coringa trocar muda o número e o aviso não mostra o número'`, `'Coringa de margem revela a faixa só para quem usou'` (JSON do alvo não tem `rangeMin`), `'Raio marca o alvo'`, `'Change dá números novos aos dois'`, `'só uma carta por vez e ainda pode chutar'`, `'não usa carta fora da vez, sem tê-la ou reativa'`, `'não congela quem já está congelado'`.
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` → PASS.

### Task 5: Congelamento e Bola de fogo (backend)

**Files:** Modify `../backend_game_number/lib/services/match_engine.dart`; Test `test/cards_engine_test.dart`

**Interfaces:**
- Consumes: `_beginTurn` e `useCard` (Task 4).
- Produces: no fim do `_beginTurn`, se `isFrozen`: com Bola de fogo → `pendingPrompt(fireball, deadline = agora + fireballPromptTime)`; sem → descongela, evento público `frozenSkipped`, passa ao próximo vivo e chama `_beginTurn` dele (o sorteio acontece antes, então uma Bola de fogo ganha nessa vez já vale). `MatchState respondFireball({required String matchId, required String playerId, required bool use})`: `true` → remove a carta, descongela, evento `fireballUsed`, limpa o aviso, jogador joga normalmente; `false` → igual ao pulo.

- [ ] **Step 1: Testes que falham:**
  - `'congelado sem Bola de fogo perde a vez e a vez volta para quem congelou (1x1)'`.
  - `'três jogadores: congelado é pulado e a vez segue para o próximo'` e `'dois congelados seguidos são pulados em cadeia'`.
  - `'congelado com Bola de fogo recebe aviso de 10 s; usar quebra o gelo e ele joga'`; `'recusar a Bola de fogo perde a vez'`.
  - `'carta ganha na vez congelada pode ser a Bola de fogo e já vale'` (drop `fireball` para o congelado sem Bola de fogo → recebe aviso).
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` → PASS.

### Task 6: Raio no chute, duelo do Escudo e prazos (backend)

**Files:** Modify `../backend_game_number/lib/services/match_engine.dart`; Test `test/cards_engine_test.dart`

**Interfaces:**
- Changes: `makeGuess({..., int? guessValue})` — obrigatório, exceto quando o jogador tem `hasLightning` (aí é ignorado e sorteado 1..maxRange; o Raio é consumido ao fim da vez, valendo também para o chute extra).
- Produces: `MatchState respondShield({required String matchId, required String playerId, required bool use})`, `MatchState chooseNewSecret({required String matchId, required String playerId, required int secretNumber})`, `MatchState? expirePrompt({required String matchId, required String promptId})` (retorna `null` se o aviso já não está pendente).
- Regras: erro por 1..6, alvo com Escudo, fora de duelo → o chute entra no histórico (o atacante recebe a dica), a vez **não** passa, `pendingPrompt(shield, playerId: alvo, attackerId)`. `respondShield(true)`: remove o Escudo, evento `shieldActivated`, `shieldDuel(atacante, alvo)`. Durante o duelo só o atacante chuta e só no alvo; acerto → elimina e segue normal; erro → `pendingPrompt(newSecret, alvo)`; `chooseNewSecret` → evento `numberChanged(card: shield)`, limpa duelo e passa a vez a partir do atacante. `respondShield(false)` / prazo → passa a vez normalmente. Prazo do `newSecret` → `newRandomSecret`. Prazo da Bola de fogo → como recusar. Alvo Bot: usa o Escudo e sorteia o número novo automaticamente (sem aviso).

- [ ] **Step 1: Testes que falham:** `'Raio: número enviado é ignorado e sorteado'`; `'chute a 6 ou menos com Escudo pausa a vez e o atacante já tem a dica'`; `'chute a 7 não pausa'`; `'Escudo usado: chute extra que acerta elimina'`; `'Escudo usado: chute extra que erra pede número novo e passa a vez'`; `'chute extra não dispara outro Escudo'`; `'recusar o Escudo passa a vez e o Escudo continua na mão'`; `'prazo do Escudo vencido = não usou'` (`expirePrompt`); `'prazo do número novo vencido sorteia um número'`; `'prazo da Bola de fogo vencido = passa a vez'`; `'expirePrompt de aviso já respondido não faz nada'`; `'durante o duelo ninguém usa carta e só o atacante chuta no alvo'`.
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` → PASS.

### Task 7: Eliminação e queda com cartas (backend)

**Files:** Modify `../backend_game_number/lib/services/match_engine.dart` (`_eliminateFromMatch`, eliminação no `makeGuess`); Test `test/cards_engine_test.dart`

**Interfaces:**
- Regras: eliminado perde cartas e efeitos (`cards = []`, `isFrozen/hasLightning/inDanger = false`). Se o aviso pendente ou o duelo envolve o eliminado: limpa aviso/duelo; se ele era o dono do aviso de Escudo ou o alvo do duelo, a vez passa a partir do atacante; se era o atacante do duelo ou o dono da vez, a vez passa a partir dele; sempre com `_beginTurn` do próximo.

- [ ] **Step 1: Testes que falham:** `'queda do dono do aviso de Escudo não trava a partida'`, `'queda do atacante durante o duelo não trava a partida'`, `'queda de quem espera a Bola de fogo passa a vez'`, `'cartas do eliminado são descartadas'`.
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` → PASS.

### Task 8: Bot com cartas (backend)

**Files:** Modify `../backend_game_number/lib/services/bot_ai.dart`, `lib/services/match_engine.dart` (`executeBotTurnIfNeeded`); Test `test/game_engine_test.dart` (grupo `'BotAi com cartas'`) e `test/cards_engine_test.dart`

**Interfaces:**
- Produces (`BotAi`): `void resetBounds(String matchId)`; `void narrowBounds({required String matchId, required int min, required int max})`; `CardType? pickCardToUse({required String matchId, required int maxRange, required List<CardType> hand, required bool humanGotClose})` — só cartas ativas; `revealRange` quando o intervalo conhecido > 11; `swapNumber` quando `humanGotClose`; demais ativas com 50%.
- `executeBotTurnIfNeeded` passa a cobrir: vez do Bot (Bola de fogo automática no `_beginTurn` quando congelado; até 1 carta pela estratégia — `swapNumber` com `newRandomSecret`, alvo sempre o humano; depois o chute, sorteado se `hasLightning`) e chute extra do duelo em que o Bot é o atacante. O Bot reinicia os limites quando um evento `numberChanged` do humano acontece e usa `narrowBounds` com a própria faixa revelada. `humanGotClose` = `inDanger` do Bot lido antes do sorteio da vez.
- Proibido: o Bot ler `secretNumber` do humano.

- [ ] **Step 1: Testes que falham:** `'resetBounds esquece as dicas'`, `'narrowBounds limita o próximo chute à faixa'`, `'pickCardToUse escolhe a margem quando o intervalo é largo e nunca devolve carta reativa'`; no motor: `'Bot congelado com Bola de fogo usa e joga'`, `'Bot faz o chute extra quando o humano usa o Escudo'`, `'Bot reinicia os limites quando o humano troca de número'`.
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` → PASS.

### Task 9: Protocolo WebSocket, prazos e condução do Bot (backend)

**Files:** Modify `../backend_game_number/lib/routes/ws_handler.dart`; Test `test/server_integration_test.dart` (grupo `'cartas pelo WebSocket'`)

**Interfaces:**
- Novas ações: `use_card {matchId, card, targetPlayerId?, newSecret?}`, `respond_shield {matchId, use}`, `respond_fireball {matchId, use}`, `choose_new_secret {matchId, secretNumber}`; `make_guess.guessValue` opcional.
- `_afterMatchChange(MatchState)`: envia `match_state` a todos; se há `pendingPrompt` sem timer, agenda `Timer(deadline - agora)` → `expirePrompt` → repete o fluxo; em single player, conduz o Bot (passos com 650 ms até não haver ação do Bot). Timers guardados por id de aviso e cancelados em `dispose()`.
- `WsHandler` recebe os prazos via `MatchEngine`/`CardRules` (testes usam prazos de ms).

- [ ] **Step 1: Testes que falham:** `'use_card congela e todos recebem o estado com o aviso'`; `'Escudo pelo WebSocket: aviso, chute extra e número novo'`; `'aviso de Escudo vence sozinho com o dono desconectado e a partida segue'`; `'resync devolve a mão e o aviso pendente'`; `'single player: Bot joga depois de o humano recusar o Escudo'`.
- [ ] **Step 2:** Rodar → FAIL. **Step 3:** Implementar. **Step 4:** `dart test` + `dart analyze` → PASS / só os 2 infos antigos.

### Task 10: Modelos e comandos no app

**Files:**
- Modify: `lib/models/game_models.dart`, `lib/core/network/ws_client.dart`, `lib/core/network/api_client.dart`, `lib/core/state/game_controller.dart`
- Test: `test/card_models_test.dart` (novo), `test/ws_client_test.dart`, `test/game_controller_reconnect_test.dart` (ou novo `test/game_controller_cards_test.dart`)

**Interfaces:**
- Produces (modelos): `enum CardType` (mesmos nomes do backend) com `labelPt` (`Congelar`, `Bola de fogo`, `Coringa: trocar número`, `Coringa de margem`, `Raio`, `Change`, `Escudo`), `emoji` (❄️ ☄️ 🃏 🔍 ⚡ 🔄 🛡️), `isActive`, `needsTarget`, `fromKey`; `MatchEventKind` + `MatchEvent.fromJson`; `PromptKind { shield, fireball, newSecret, waiting }` + `PendingPrompt.fromJson` (`deadline` DateTime); `ShieldDuel.fromJson`; `MatchPlayer` + `cards` (vazio se ausente), `cardCount`, `isFrozen`, `hasLightning`; `MatchState` + `cardsEnabled`, `cardUsedThisTurn`, `pendingPrompt`, `shieldDuel`, `events`, `bool isHistoryEntryStale(int index)` (true se existe `numberChanged` do alvo do palpite com `afterGuess > index`); `LobbyRoom.cardsEnabled` (ausente = true). JSON antigo (sem campos de cartas) continua sendo lido.
- Produces (`WsClient`): `bool useCard({required String matchId, required CardType card, String? targetPlayerId, int? newSecret})`, `bool respondShield({required String matchId, required bool use})`, `bool respondFireball({required String matchId, required bool use})`, `bool chooseNewSecret({required String matchId, required int secretNumber})`; `createLobby/updateLobbyConfig` + `bool? cardsEnabled`; `makeGuess` com `int? guessValue` (omitido quando null).
- Produces (`ApiClient.createSinglePlayerMatch`): `bool cardsEnabled = true` no corpo.
- Produces (`GameController`): `startSinglePlayer({..., bool cardsEnabled = true})`, `createMultiplayerLobby({..., bool cardsEnabled = true})`, `updateLobbyConfig({..., bool? cardsEnabled})`, `void useCard(CardType card, {String? targetPlayerId, int? newSecret})`, `void respondShield(bool use)`, `void respondFireball(bool use)`, `void chooseNewSecret(int secretNumber)`, `submitGuess({required String targetPlayerId, int? guessValue})` — todos com `_reportIfNotSent`.

- [ ] **Step 1: Testes que falham:** `'lê cartas, avisos e eventos do match_state'`; `'JSON sem campos de cartas continua válido'`; `'palpite antes de uma troca de número fica antigo'`; `'useCard envia use_card com alvo'` e `'makeGuess sem número omite guessValue'` (FakeWsServer `received`); `'respondShield envia respond_shield'`.
- [ ] **Step 2:** `flutter test <arquivos>` → FAIL. **Step 3:** Implementar. **Step 4:** `flutter test` → PASS.
- [ ] **Step 5:** Commit `Modelos e comandos das cartas especiais no app`.

### Task 11: Opção "Cartas especiais" na sala e no Single Player (app)

**Files:** Modify `lib/features/lobby/lobby_screen.dart`; Test `test/widget_test.dart`

**Interfaces:**
- Consumes: Task 10 (`cardsEnabled` no controller e `LobbyRoom`).
- UI: novo `_ConfigSection(title: 'Cartas especiais')` com dois `ChoiceChip` `Ligadas` / `Desligadas`, igual ao do modo (só o host altera; reflete `lobby.cardsEnabled`); estado local `_cardsEnabled = true` repassado a `createMultiplayerLobby`/`startSinglePlayer`.

- [ ] **Step 1: Teste que falha:** `'Single Player: desligar cartas envia cardsEnabled false'` (controller de teste registra o argumento).
- [ ] **Step 2:** FAIL. **Step 3:** Implementar. **Step 4:** `flutter test` → PASS. **Step 5:** Commit `Opção de cartas especiais na criação da partida`.

### Task 12: Bandeja de cartas, alvo, Raio e estado dos jogadores (app)

**Files:**
- Create: `lib/features/game/cards/card_tray.dart`
- Modify: `lib/features/game/game_screen.dart` (`_buildPlayingPhase`)
- Test: `test/card_widgets_test.dart` (novo)

**Interfaces:**
- Produces: `CardTray({required List<CardType> cards, required bool canUseActive, required ValueChanged<CardType> onUse})` — sempre 3 espaços (vazios tracejados); cartas reativas aparecem sem toque; ativas tocáveis só com `canUseActive`.
- Na tela (só se `match.cardsEnabled`): bandeja abaixo da lista de jogadores; `canUseActive = isMyTurn && !match.cardUsedThisTurn && match.pendingPrompt == null && match.shieldDuel == null`. Tocar carta: `needsTarget` com 2+ adversários vivos → diálogo "Usar {emoji} {label} em quem?"; com 1 adversário usa direto; `swapNumber` → diálogo "Escolha seu número novo (1 a {max})". Chips de jogador: contagem `🂠 {n}` e ícones ❄️/⚡. Com `me.hasLightning` na minha vez: campo do palpite some, aviso "⚡ Você foi atingido pelo Raio: o número desta vez será sorteado." e botão `CHUTAR ⚡` (envia sem número).

- [ ] **Step 1: Testes que falham:** `'bandeja mostra 3 espaços e o Escudo sem toque'`; `'carta ativa na minha vez chama onUse'`; `'fora da vez a carta não é tocável'`; `'com Raio o palpite vira CHUTAR ⚡ e envia sem número'` (controller de teste).
- [ ] **Step 2:** FAIL. **Step 3:** Implementar. **Step 4:** `flutter test` → PASS. **Step 5:** Commit `Bandeja de cartas e Raio na tela de jogo`.

### Task 13: Avisos com contagem, duelo, linha do tempo e dicas antigas (app)

**Files:**
- Create: `lib/features/game/cards/card_prompt_panel.dart`, `lib/features/game/cards/match_event_tile.dart`
- Modify: `lib/features/game/game_screen.dart`
- Test: `test/card_widgets_test.dart`

**Interfaces:**
- `CardPromptPanel({required PendingPrompt prompt, required String Function(String playerId) nickOf, required int maxRange, required ValueChanged<bool> onShield, required ValueChanged<bool> onFireball, required ValueChanged<int> onNewSecret})` com contagem regressiva até `deadline` (`Timer.periodic` de 1 s, cancelado no dispose). Cópias:
  - shield: "🛡️ {atacante} chegou perto do seu número! Usar o Escudo?" — `USAR ESCUDO` / `Não usar`
  - fireball: "❄️ Você está congelado. Usar ☄️ Bola de fogo?" — `USAR BOLA DE FOGO` / `Passar a vez`
  - newSecret: "🛡️ O Escudo funcionou! Escolha seu número novo (1 a {max})." + campo + `CONFIRMAR` + "Se não escolher, um número será sorteado."
  - waiting: "Aguardando {nick}…"
  - contagem: "{s} s"
- Duelo (eu atacante): faixa "🛡️ {alvo} ativou o Escudo! Você tem 1 chute extra." e alvo travado.
- `MatchEventTile({required MatchEvent event, required String Function(String) nickOf, required String myId})` — cópias: freeze "{ator} usou ❄️ Congelar em {alvo}"; revealRange "{ator} usou 🔍 Coringa de margem em {alvo}"; lightning "{ator} usou ⚡ Raio em {alvo}"; change "{ator} usou 🔄 Change em {alvo} — os dois têm números novos"; numberChanged swapNumber "🃏 {ator} trocou de número"; numberChanged shield "🛡️ {ator} trocou de número"; numberChanged change não aparece; frozenSkipped "❄️ {ator} estava congelado e perdeu a vez"; fireballUsed "☄️ {ator} usou Bola de fogo e quebrou o gelo"; shieldActivated "🛡️ {ator} ativou o Escudo contra {alvo}"; rangeRevealed "🔍 O número de {alvo} está entre {min} e {max}"; cardGained "Você ganhou {emoji} {label}!". "Você" no lugar do nick quando ator = eu.
- Histórico: eventos intercalados com os palpites por `afterGuess`/`seq`; palpite com `isHistoryEntryStale` fica apagado com "(antiga)". Novo `cardGained` também aparece num SnackBar.

- [ ] **Step 1: Testes que falham:** `'aviso do Escudo mostra a contagem e responde'`; `'aviso de número novo envia o número digitado'`; `'quem espera vê Aguardando {nick}'`; `'evento de Congelar usa os nicks'`; `'palpite antigo aparece como (antiga)'`.
- [ ] **Step 2:** FAIL. **Step 3:** Implementar. **Step 4:** `flutter test` + `flutter analyze` → PASS / só infos antigos. **Step 5:** Commit `Avisos, duelo do Escudo e linha do tempo das cartas`.

### Task 14: Verificação de ponta a ponta (sem tocar no servidor em uso)

- [ ] **Step 1:** Subir backend de teste: `PORT=8090`, com o diretório de trabalho numa pasta temporária (para **não** gravar no `data/players.json` real). Gerar o app (`flutter build web --release --no-web-resources-cdn`) e servir numa porta de teste (não a 5001 em uso).
- [ ] **Step 2:** Playwright com dois jogadores (origens diferentes, `flutter.rn_server_host` apontando para :8090): partida multiplayer com cartas até o fim, cobrindo Congelar, Coringa de margem, Raio, Escudo (usar e recusar) e Change; uma partida com cartas desligadas; single player com cartas até o fim (Bot usa cartas). Registrar o que foi visto.
- [ ] **Step 3:** Derrubar os servidores de teste. **Não** reiniciar o backend real nem trocar o app da 5001 sem o OK do usuário.
