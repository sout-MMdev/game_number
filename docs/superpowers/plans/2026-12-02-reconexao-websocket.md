# Reconexão automática do WebSocket — Plano de Implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Quedas curtas de conexão não tiram o jogador do jogo: o app reconecta sozinho e o servidor tolera 30 s antes de remover/eliminar.

**Architecture:** Backend (`../backend_game_number`): `WsHandler` agenda a remoção do jogador 30 s após a queda e cancela se ele voltar; nova ação `resync` devolve o estado da sala/partida. Frontend (`game_number`): `WsClient` reconecta com espera crescente; `GameController` pede `resync` ao reconectar; telas mostram faixa "Reconectando…".

**Tech Stack:** Dart 3.13.3, Flutter 3.47.4, shelf_web_socket 3.0.0, web_socket_channel 3.0.3, package:test / flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-02-reconexao-websocket-design.md`

## Global Constraints
- Tolerância padrão: `Duration(seconds: 30)`; ping do servidor: `Duration(seconds: 10)`.
- Espera de reconexão do app: tentativa 1 → 1 s, 2 → 2 s, 3 → 4 s, 4 → 8 s, ≥5 → 10 s; sem limite de tentativas.
- Mensagem de envio sem conexão (exata): `Sem conexão com o servidor. Tentando reconectar…`
- Texto da faixa (exato): `Reconectando ao servidor…`
- Textos em pt-BR; identificadores seguem o padrão atual do código (inglês).
- **Não fazer commit** (o usuário não pediu; o backend nem é repositório git).
- Comandos: backend `dart test` (em `backend_game_number`); frontend `flutter test` (em `game_number`).

## Review Focus
- Jogador fecha o app de vez durante a partida → após 30 s é eliminado e os outros recebem o estado (Task 1, teste de expiração).
- Partida termina enquanto o jogador está fora → ao voltar recebe `match_finished`, não fica preso em "em andamento" (Task 2).
- `disconnect()` manual (troca de servidor) não pode disparar reconexão para o host antigo (Task 3).
- Servidor desligado: reconexão não pode virar loop sem espera (Task 3, teste de falha no `ready`).
- `controller.dispose()` precisa cancelar o timer de reconexão, senão o widget test existente falha com "Timer is still pending" (Task 3, coberto pelo `flutter test` completo).

---

### Task 1: Backend — tolerância de 30 s e ping

**Files:**
- Modify: `backend_game_number/lib/routes/ws_handler.dart` (construtor, `handler`, `_onDisconnect`)
- Test: `backend_game_number/test/server_integration_test.dart`

**Interfaces:**
- Produces: `WsHandler({required PlayerService playerService, required LobbyService lobbyService, required MatchEngine matchEngine, Duration disconnectGracePeriod = const Duration(seconds: 30), Duration? pingInterval = const Duration(seconds: 10)})`

- [ ] **Step 1: Refatorar o `setUp` em helper** `Future<void> startServer({Duration grace = const Duration(seconds: 30)})` que monta o servidor com `disconnectGracePeriod: grace`; o `setUp` chama `startServer()`; testes que precisam de outra tolerância fecham o servidor atual e chamam `startServer(grace: ...)`. Extrair helpers `syncPlayer(id, nick, color)`, `createSingleMatch(playerId) → matchId` e `getProfile(id) → Map` para não repetir HTTP.

- [ ] **Step 2: Escrever os testes**
  - `queda durante partida não elimina antes da tolerância`: tolerância padrão; partida single em `inProgress`; fecha o ws pelo cliente; espera 300 ms; `expect(profile['losses'], 0)`.
  - `sem reconexão dentro da tolerância o jogador é eliminado`: `grace: 300ms`; fecha o ws; espera 800 ms; `expect(profile['losses'], 1)` (guarda de regressão — já passa hoje).
  - `reconectar dentro da tolerância cancela a eliminação`: `grace: 300ms`; fecha; reconecta após 100 ms; espera 800 ms; `expect(profile['losses'], 0)`.

- [ ] **Step 3: Rodar e confirmar RED** — `dart test test/server_integration_test.dart`: os testes 1 e 3 falham com `Expected: <0> Actual: <1>`.

- [ ] **Step 4: Implementar** em `ws_handler.dart`: `final Map<String, Timer> _pendingRemovals`; na conexão, `_pendingRemovals.remove(playerId)?.cancel()`; `_onDisconnect(playerId, channel)` mantém a checagem de identidade, remove de `_connections` e agenda `Timer(disconnectGracePeriod, ...)` que, se o jogador não estiver em `_connections`, chama `_removePlayerFromGame(playerId)` (corpo atual de leaveLobby + handlePlayerDisconnect + broadcasts). Passar `pingInterval` ao `webSocketHandler`.

- [ ] **Step 5: Rodar tudo** — `dart test` → `All tests passed!` (8 atuais + 3 novos = 11). `dart analyze` sem novos avisos.

### Task 2: Backend — ação `resync`

**Files:**
- Modify: `backend_game_number/lib/routes/ws_handler.dart` (`_onMessage`, novo `_handleResync`)
- Test: `backend_game_number/test/server_integration_test.dart`

**Interfaces:**
- Consumes: helpers da Task 1.
- Produces: ação WS `{"action":"resync","payload":{"matchId": String?, "inLobby": bool?}}`; respostas só para quem pediu: `lobby_updated` | `left_lobby`, `match_state` (+ `match_finished` se `status == finished`).

- [ ] **Step 1: Escrever os testes**
  - `resync devolve match_state da partida em andamento`: partida single `inProgress`; reconecta; envia resync com `matchId`; espera 150 ms; último `match_state` tem `status == 'inProgress'`.
  - `resync de partida terminada devolve match_state e match_finished`: `grace: 200ms`; partida single; fecha ws; espera 500 ms (eliminado → partida finalizada); reconecta; resync com `matchId`; recebe `match_state` com `status == 'finished'` e um `match_finished` com `payload['matchId'] == matchId`.
  - `resync com inLobby devolve lobby_updated quando ainda está na sala`: `create_lobby` via ws1; fecha; reconecta; resync `{inLobby: true}`; recebe `lobby_updated` cujos `players` contêm `player-1`.
  - `resync com inLobby devolve left_lobby quando já foi removido`: `grace: 200ms`; cria lobby; fecha; espera 500 ms; reconecta; resync `{inLobby: true}`; recebe `left_lobby`.
- [ ] **Step 2: Rodar e confirmar RED** — falham com `error_event` "Ação desconhecida: resync" / evento ausente.
- [ ] **Step 3: Implementar `_handleResync(String playerId, Map<String, dynamic> payload)`**; ignorar `matchId` de partida inexistente ou da qual o jogador não participa.
- [ ] **Step 4: Rodar tudo** — `dart test` → todos passam; `dart analyze` sem novos avisos.

### Task 3: Frontend — `WsClient` com reconexão automática

**Files:**
- Modify: `game_number/lib/core/network/ws_client.dart`
- Create: `game_number/test/ws_client_test.dart`

**Interfaces:**
- Produces:
  - `WsClient({WebSocketChannel Function(Uri uri)? connector, Duration Function(int attempt)? reconnectDelay})` (padrões: `WebSocketChannel.connect` e `defaultReconnectDelay`)
  - `static Duration defaultReconnectDelay(int attempt)`
  - Todos os métodos de envio (`createLobby`, `updateLobbyConfig`, `leaveLobby`, `sendInvite`, `respondInvite`, `startMatch`, `submitSecret`, `makeGuess`) passam a retornar `bool` (enviado ou não).
  - Novo `bool resync({String? matchId, required bool inLobby})`.
  - Eventos: continua emitindo `disconnected` a cada queda; o `connected` do servidor chega a cada (re)conexão.

- [ ] **Step 1: Escrever os testes** usando um servidor local `dart:io` (`HttpServer.bind(InternetAddress.loopbackIPv4, 0)` + `WebSocketTransformer.upgrade`) e `reconnectDelay: (_) => Duration(milliseconds: 20)`:
  - `defaultReconnectDelay segue 1,2,4,8,10,10 s` para tentativas 1..6.
  - `reconecta sozinho quando o servidor fecha a conexão`: servidor fecha a 1ª conexão; em até 2 s chega a 2ª conexão com o mesmo `playerId`.
  - `reconecta quando a tentativa falha no handshake`: servidor responde 503 na 1ª requisição e aceita a 2ª; em até 2 s há conexão aceita.
  - `não reconecta após disconnect() manual`: após `disconnect()`, espera 300 ms; servidor viu só 1 conexão.
  - `envio sem conexão retorna false`: após o servidor fechar e antes de reconectar (delay de 1 s no teste), `makeGuess(...)` retorna `false`.
- [ ] **Step 2: Rodar e confirmar RED** — `flutter test test/ws_client_test.dart` falha (parâmetros inexistentes / sem 2ª conexão).
- [ ] **Step 3: Implementar**: estado `_shouldReconnect` (true em `connect`, false em `disconnect`), `_attempt`, `Timer? _reconnectTimer`. Abrir canal → `await channel.ready` com `catchError` → em falha ou `onDone/onError`, se `_shouldReconnect`, emitir `disconnected` e agendar nova abertura com `reconnectDelay(++_attempt)`; ao receber o evento `connected`, zerar `_attempt`. `_send` retorna `false` se não conectado. `disconnect()`/`dispose()` cancelam o timer.
- [ ] **Step 4: Rodar tudo** — `flutter test` → todos passam (inclusive o widget test existente).

### Task 4: Frontend — `GameController` pede `resync` e avisa envio sem conexão

**Files:**
- Modify: `game_number/lib/core/state/game_controller.dart`
- Create: `game_number/test/game_controller_reconnect_test.dart`

**Interfaces:**
- Consumes: `WsClient` da Task 3 (`resync`, métodos retornando `bool`, `connector`, `reconnectDelay`).

- [ ] **Step 1: Escrever os testes** (servidor `dart:io` local + `MockClient` HTTP como em `widget_test.dart`; o `ApiClient` usa `127.0.0.1:<porta do servidor local>`):
  - `após reconectar com partida em andamento envia resync com o matchId`: inicia single player (mock `/matches/single` devolve `matchId: m1`, `status: inProgress`); servidor envia `connected`, depois fecha; na 2ª conexão envia `connected`; o servidor recebe `{"action":"resync","payload":{"matchId":"m1","inLobby":false}}`.
  - `não envia resync na primeira conexão sem partida/lobby`.
  - `comando sem conexão define mensagem de erro`: com o cliente desconectado, `submitGuess(...)` → `controller.errorMessage == 'Sem conexão com o servidor. Tentando reconectar…'`.
- [ ] **Step 2: Rodar e confirmar RED.**
- [ ] **Step 3: Implementar**: no `case 'connected'`, se `_currentMatch` não terminado ou `_currentLobby != null`, chamar `_wsClient.resync(matchId: _currentMatch?.matchId, inLobby: _currentLobby != null)`; nos métodos que enviam por WS, se o envio retornar `false`, definir a mensagem exata. Tratar `match_finished` recebido via resync igual ao atual.
- [ ] **Step 4: Rodar tudo** — `flutter test` → todos passam.

### Task 5: Frontend — faixa "Reconectando…" no lobby e na partida

**Files:**
- Create: `game_number/lib/core/widgets/reconnecting_banner.dart`
- Modify: `game_number/lib/features/lobby/lobby_screen.dart`, `game_number/lib/features/game/game_screen.dart` (topo do `body`, dentro do `AnimatedBuilder` existente)
- Test: `game_number/test/widget_test.dart`

**Interfaces:**
- Produces: `ReconnectingBanner({Key? key, required bool visible})` — `visible == false` → `SizedBox.shrink()`.

- [ ] **Step 1: Escrever os testes**: `ReconnectingBanner(visible: true)` mostra `Reconectando ao servidor…`; `visible: false` não mostra.
- [ ] **Step 2: Rodar e confirmar RED** (arquivo inexistente).
- [ ] **Step 3: Implementar** o widget (faixa com `CircularProgressIndicator` pequeno + texto, cores de `AppColors`) e inseri-lo nas duas telas com `visible: !widget.controller.isConnected`.
- [ ] **Step 4: Rodar tudo** — `flutter test` e `flutter analyze` → sem falhas nem novos avisos.

### Verificação final
- [ ] Backend: `dart test` e `dart analyze` limpos. Frontend: `flutter test` e `flutter analyze` limpos.
- [ ] Ponta a ponta: subir backend de teste em outra porta + build web, abrir no navegador, entrar em partida single, derrubar/reabrir a conexão e confirmar que a partida continua.
