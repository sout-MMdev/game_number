# Login (e-mail/senha e Google) e perfis no Firebase — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Login obrigatório (e-mail/senha e Google) com o Firebase Auth. O servidor passa a identificar o jogador pelo `uid` do token, e os perfis vão para o Firestore, acessado só pelo servidor. Os perfis antigos com placar são migrados.

**Architecture:**
- **Servidor Dart (shelf).** Confere o ID token do Firebase em toda rota, menos `/health`, e na primeira mensagem do WebSocket. Os perfis ficam em memória e são gravados num `PlayerRepository`: o Firestore em produção e no emulador, uma versão em memória nos testes. O nick único é garantido por documentos de reserva, gravados em transação.
- **App Flutter web.** Usa `firebase_auth` atrás de uma interface `AuthService`. Envia o token no cabeçalho `Authorization` (REST) e como primeira mensagem do WebSocket. Ganha uma tela de login, o botão "Sair" e a migração automática pelo `rn_player_id` antigo.

**Tech Stack:**
- Backend: Dart 3 + shelf, `firebase_admin_sdk` 0.6.x (substituto oficial do `dart_firebase_admin`, que foi descontinuado) e Firestore via `app.firestore()` (pacote `google_cloud_firestore`).
- App: Flutter + `firebase_core` e `firebase_auth`.
- Testes ponta a ponta: Firebase Emulator Suite, rodando com `firebase-tools` 15.38.1 e Java 25 (presente no PC).

**Spec:** `docs/superpowers/specs/2026-12-03-login-firebase-design.md` (repo do frontend)

**Repos:**
- **Tarefas 1–5:** backend, pasta `backend/` (ao lado da pasta `frontend/`), branch `feat/login-firebase` criada a partir de `main`.
- **Tarefas 6–9:** frontend, pasta `frontend/`, branch `feat/login-firebase` já existente.
- O controlador roda os scripts de revisão a partir da árvore do repo da tarefa.

**Pré-requisitos (controlador, fora das tarefas):**
- Projeto Firebase `<id-do-projeto>` já criado, com Auth E-mail/senha + Google ativos e Firestore `(default)` em `southamerica-east1`, modo produção.
- **Antes da Tarefa 6:** com o usuário logado no `firebase login`, rodar
  `flutterfire configure --project=<id-do-projeto> --platforms=web --out=lib/firebase_options.dart --yes`
  no frontend. O executável fica na pasta `bin` do cache do pub (`<cache do pub>/bin/flutterfire.bat`).

## Global Constraints

- Toda mensagem ao usuário é em pt-BR. Textos exatos:
  - **REST**
    - sem token ou token inválido → 401 `{"error":"Faça login para continuar."}`
    - nick de outra pessoa (inclusive reservado por perfil antigo) → 409 `{"error":"Esse nick já está em uso."}`
    - `GET /me` sem perfil → 404 `{"error":"Perfil não encontrado."}`
    - migração sem perfil antigo disponível → 404 `{"error":"Nenhum perfil antigo para recuperar."}`
    - nick fora do tamanho → 400 `{"error":"O nick deve ter entre 2 e 16 caracteres."}` (texto atual)
  - **App**
    - senha errada, e-mail inexistente ou credencial inválida → `E-mail ou senha incorretos.`
    - `invalid-email` → `E-mail inválido.`
    - `email-already-in-use` → `Já existe uma conta com esse e-mail.`
    - `weak-password` → `A senha precisa ter pelo menos 6 caracteres.`
    - `too-many-requests` → `Muitas tentativas. Espere um pouco e tente de novo.`
    - `network-request-failed` → `Sem internet. Confira a conexão e tente de novo.`
    - `popup-blocked` → `O navegador bloqueou a janela do Google. Libere pop-ups para este site.`
    - `unauthorized-domain` / `operation-not-supported-in-this-environment` → `Entrar com Google ainda não funciona neste endereço. Use e-mail e senha.`
    - `user-disabled` → `Esta conta foi desativada.`
    - `popup-closed-by-user` / `cancelled-popup-request` → nenhuma mensagem (cancelamento)
    - qualquer outro código → `Não foi possível entrar agora. Tente de novo.`
    - campos vazios → `Preencha o e-mail e a senha.`
    - confirmação diferente → `As senhas não conferem.`
    - depois de "Esqueci minha senha", sempre (exista a conta ou não) → `Se existir uma conta com esse e-mail, enviamos um link para redefinir a senha.`
    - WebSocket recusado por login → `Sua sessão expirou. Entre de novo.`
- **Identidade.**
  - O servidor usa só o `uid` do token verificado.
  - Ignora `body['id']`, `body['playerId']`, `?playerId=` e `?excludeId=`.
  - A rota `/players/sync` deixa de existir.
- **WebSocket.**
  - A primeira mensagem do cliente é `{"action":"auth","payload":{"token":"<idToken>"}}`.
  - Sem ela em 10 s, ou com token inválido, ou se a primeira mensagem for outra ação: fechar com código **4001**, motivo `unauthorized`.
  - Mensagens que chegam antes de o token ser conferido são processadas, na ordem, depois do sucesso.
  - O token nunca vai na URL.
  - O código 4000 (`replaced`) continua igual.
- **Firestore** (esquema). O `id` de reserva de nick é `nickDocId(nick) = 'n_' + Uri.encodeComponent(nick.trim().toLowerCase())`.
  - `players/{uid}`: `nick`, `nickLower`, `color` (nome do enum), `wins`, `losses`, `totalXp`, `createdAt`, `updatedAt`, `migratedFrom` (opcional).
  - `legacyPlayers/{legacyId}`: `nick`, `nickLower`, `color`, `wins`, `losses`, `totalXp`, `claimedBy` (`null` até migrar), `claimedAt`.
  - `nicks/{nickDocId}`: `ownerType` (`'player'` | `'legacy'`), `ownerId`.
- **Regras do Firestore:** negam todo acesso de clientes (`allow read, write: if false;`).
- **Segredos.**
  - A chave da conta de serviço fica em `backend/secrets/` (pasta já auto-ignorada).
  - O caminho vem por `GOOGLE_APPLICATION_CREDENTIALS`.
  - O conteúdo da chave e os tokens nunca vão para logs, testes, commits ou chat.
  - `lib/firebase_options.dart` (frontend) fica no `.gitignore`.
- **Emulador:** portas Auth **9099** e Firestore **8085** (a 8080 é do jogo), projeto `demo-guess-the-number`, UI do emulador desligada.
- **Testes do servidor:** com servidor manual só na porta **8090** e pasta temporária, nunca em `data/players.json` real. Os testes automatizados usam porta 0.
- **Commits:**
  - nunca `git add -A` no frontend; adicionar arquivos pelo nome;
  - mensagens em pt-BR, terminando com `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Comandos de teste:**
  - backend `dart test` (e `dart analyze`);
  - frontend `flutter test` (e `flutter analyze`).
  - Infos de análise que já existiam (4 no frontend, 2 no backend) não contam.

## Review Focus

1. **Trocar de conta na mesma aba.** "Sair" e entrar com outra conta não podem mostrar perfil, sala, partida ou convite da conta anterior, e o WebSocket reconecta com o token da nova conta. Teste: Tarefa 8, `sair e entrar com outra conta não herda estado e reconecta com o novo token`.
2. **Token vencido numa reconexão.** Depois de 1 h, cada reconexão pede um token novo, em vez de reusar o primeiro. Teste: Tarefa 7, `cada reconexão pede um token novo ao provedor`.
3. **Mudar só maiúsculas/minúsculas do próprio nick** ("max" → "Max"): tem que funcionar, porque não é "nick em uso". Teste: Tarefa 2, `mudar só as maiúsculas do próprio nick é permitido`.
4. **Falha momentânea ao gravar o placar no Firestore.** O placar fica na memória e a gravação é repetida até dar certo, sem perder vitórias. Teste: Tarefa 2, `falha temporária ao gravar o placar é repetida e o valor final persiste`.
5. **Janela do Google fechada pelo jogador.** Não aparece erro, e o botão volta a funcionar. Teste: Tarefa 6, `fechar a janela do Google não gera mensagem`; Tarefa 9, `Entrar com Google cancelado não mostra erro`.

---

### Task 1: Repositório de perfis (interface + versão em memória + contrato)

**Files:**
- Create: `backend/lib/storage/player_repository.dart`
- Create: `backend/lib/storage/in_memory_player_repository.dart`
- Create: `backend/test/support/player_repository_contract.dart`
- Test: `backend/test/in_memory_player_repository_test.dart`

**Interfaces:**
- Produces (em `player_repository.dart`):
  - `String nickDocId(String nick)` (fórmula das Global Constraints).
  - `class LegacyProfile { final PlayerProfile profile; final String? claimedBy; }`. Aqui `profile.id` é o id antigo.
  - `class PlayerSnapshot { final Map<String, PlayerProfile> players; final Map<String, LegacyProfile> legacy; }`. `players` é indexado por uid.
  - `class NickTakenException implements Exception {}`
  - `class LegacyUnavailableException implements Exception {}`
  - `abstract interface class PlayerRepository`:
    - `Future<PlayerSnapshot> loadAll();`
    - `Future<void> saveProfile(PlayerProfile profile, {String? previousNick});` Cria ou atualiza `players/{profile.id}`. Se o nick mudou (sem diferenciar maiúsculas) ou o perfil é novo, toma a reserva do nick novo e libera a do anterior, tudo atômico. Lança `NickTakenException` se a reserva pertence a outro dono.
    - `Future<void> saveStats(PlayerProfile profile);` Grava só `wins`, `losses` e `totalXp`.
    - `Future<int> importLegacy(List<PlayerProfile> legacy);` Idempotente: ignora ids que já estão em `legacyPlayers`. Só cria a reserva de nick quando ela ainda não existe. Devolve quantos importou.
    - `Future<PlayerProfile> claimLegacy({required String legacyId, required String uid});` Atômico. Lança `LegacyUnavailableException` se o perfil antigo não existe, já foi migrado ou se `players/{uid}` já existe. Cria `players/{uid}` com nick, cor e placar do antigo e `migratedFrom: legacyId`. Passa a reserva do nick para `player/uid`. Marca `claimedBy` e `claimedAt`.
    - `Future<void> releaseLegacyNick(String legacyId);` Apaga a reserva só se o dono for esse perfil antigo.
- Produces (contrato): `void runPlayerRepositoryContract(Future<PlayerRepository> Function() create)`. É o grupo de testes reusado pela Tarefa 4 no emulador.

- [ ] **Step 1: Escrever o contrato e o teste.** O teste chama `runPlayerRepositoryContract(() async => InMemoryPlayerRepository())`. O contrato tem estes testes:
  - `perfil novo é gravado e aparece no loadAll`
  - `nick reservado por outro jogador lança NickTakenException` (`Max` e depois `max` com outro uid)
  - `trocar de nick libera o anterior` (depois de A trocar `Ana` → `Bia`, B consegue `ana`)
  - `mudar só maiúsculas do próprio nick é permitido` (`max` → `Max` com o mesmo uid, `previousNick: 'max'`)
  - `saveStats não mexe no nick`
  - `importLegacy é idempotente e reserva os nicks` (importar 2× devolve 2 e depois 0; um jogador novo com o nick reservado → `NickTakenException`)
  - `claimLegacy copia o placar, transfere o nick e não serve de novo` (segunda chamada → `LegacyUnavailableException`; `loadAll().legacy[id]!.claimedBy == uid`)
  - `claimLegacy falha se o uid já tem perfil`
  - `releaseLegacyNick libera o nick de perfil antigo não migrado`
  - `nickDocId aceita nicks com barra e pontos` (`nickDocId('a/b') == 'n_a%2Fb'`; `nickDocId('..') == 'n_..'`)
- [ ] **Step 2:** `dart test test/in_memory_player_repository_test.dart` → FAIL (arquivos/classes inexistentes).
- [ ] **Step 3:** Implementar `player_repository.dart` e `InMemoryPlayerRepository`. Os mapas ficam em memória, e cada método faz as conferências de forma síncrona antes de mudar o estado, para ter a mesma semântica de transação.
- [ ] **Step 4:** `dart test test/in_memory_player_repository_test.dart` → PASS; `dart test` → todos passam; `dart analyze` sem novos avisos.
- [ ] **Step 5:** Commit `feat: repositório de perfis com reserva de nick e migração`.

### Task 2: PlayerService assíncrono + rotas REST com login

**Files:**
- Modify: `backend/lib/services/player_service.dart` (reescrita)
- Create: `backend/lib/auth/token_verifier.dart`
- Create: `backend/test/support/fake_token_verifier.dart`
- Modify: `backend/lib/routes/rest_routes.dart`
- Modify: `backend/bin/server.dart`. Por enquanto só a parte de CORS e a montagem; a ligação com o Firebase fica para a Tarefa 5. Até lá o servidor de verdade usa `InMemoryPlayerRepository` e um verificador que recusa tudo, com um `// TODO(tarefa 5)`.
- Modify: `backend/test/game_engine_test.dart`, `backend/test/cards_engine_test.dart`, `backend/test/server_integration_test.dart`. Trocar as chamadas para a nova API e apagar o grupo `PlayerService — entrar em aparelho novo com nick existente`, cujo comportamento é removido de propósito.
- Test: `backend/test/player_service_test.dart`, `backend/test/rest_auth_test.dart`

**Interfaces:**
- Consumes: Tarefa 1 (`PlayerRepository`, `NickTakenException`, `LegacyUnavailableException`, `InMemoryPlayerRepository`).
- Produces:
  - `abstract interface class TokenVerifier { Future<String> verify(String idToken); }`. Devolve o uid ou lança `InvalidTokenException`.
  - `class InvalidTokenException implements Exception {}`
  - `FakeTokenVerifier`: o token `tok:<uid>` vira `<uid>`; qualquer outro texto lança `InvalidTokenException`.
  - `class PlayerService`:
    - `static Future<PlayerService> load(PlayerRepository repo, {Duration Function(int attempt)? retryDelay})`. O atraso padrão é `Duration(seconds: 1 << (attempt - 1))`, com no máximo 5 tentativas.
    - `PlayerProfile? getById(String uid)`
    - `Future<PlayerProfile> saveMyProfile({required String uid, required String nick, required PlayerColor color})`. Lança `ArgumentError` para o tamanho e `StateError('Esse nick já está em uso.')`.
    - `Future<PlayerProfile?> claimLegacyProfile({required String uid, required String legacyId})`. Devolve `null` quando não há o que migrar ou quando o uid já tem perfil. Registra no stdout `Migração: perfil antigo <legacyId> → <uid>`.
    - `PlayerProfile? awardMatchResult({required String playerId, required bool won})`. Continua síncrono. A gravação vai para uma fila por uid que sempre grava o valor atual da memória e repete em caso de falha. Se esgotar as tentativas, escreve no stderr sem dados do token.
    - `Future<void> flush()`. Espera as gravações pendentes.
    - `List<PlayerProfile> searchOnline({required Set<String> onlinePlayerIds, String query = '', String? excludePlayerId})`. Igual ao atual.
  - `RestRoutes({required PlayerService playerService, required MatchEngine matchEngine, required WsHandler wsHandler, required TokenVerifier tokenVerifier})`.
  - Rotas:
    - `GET /health` (aberta).
    - `GET /me`, `POST /me` `{nick,color}`, `POST /me/migrate` `{legacyId}`.
    - `GET /players/<id>`.
    - `GET /players/online/search?nick=` (exclui o próprio uid).
    - `POST /matches/single` `{secretMode,maxRange,cardsEnabled}`.
  - O uid fica em `request.context['auth.uid']`.
  - CORS: `Access-Control-Allow-Headers: Origin, Content-Type, Accept, Authorization`.

- [ ] **Step 1: Escrever `player_service_test.dart`.** Usa `InMemoryPlayerRepository` e `retryDelay: (_) => Duration.zero`. Testes:
  - `perfil novo é criado com o uid`
  - `nick de outro jogador → StateError Esse nick já está em uso.`
  - `nick reservado por perfil antigo → StateError`
  - `mudar só as maiúsculas do próprio nick é permitido`
  - `claimLegacyProfile copia o placar e não serve de novo` (a segunda vez → `null`)
  - `claimLegacyProfile devolve null se o uid já tem perfil`
  - `awardMatchResult soma na memória e persiste após flush` (um novo `PlayerService.load` no mesmo repo mostra `wins == 1`)
  - `falha temporária ao gravar o placar é repetida e o valor final persiste`. Usa um repo que estende o em memória e falha as 2 primeiras chamadas de `saveStats`. Depois de duas vitórias seguidas e `flush()`, o repo tem `wins == 2`.
- [ ] **Step 2: Escrever `rest_auth_test.dart`.** Usa servidor shelf em porta 0, `FakeTokenVerifier` e repo em memória. Testes:
  - `rotas exigem login`: `GET /me`, `POST /me`, `GET /players/x` e `POST /matches/single` sem cabeçalho → 401 com a mensagem; `Bearer lixo` → 401; `/health` → 200.
  - `GET /me sem perfil → 404 Perfil não encontrado.`
  - `POST /me cria o perfil do uid do token, ignorando id no corpo`: o corpo traz `{"id":"outro",...}` e o perfil criado tem `id == uid`.
  - `POST /me/migrate migra o perfil antigo e depois responde 404`
  - `POST /matches/single usa o uid do token mesmo com playerId de outro no corpo`
  - `busca online exclui o próprio jogador mesmo sem excludeId`
- [ ] **Step 3:** `dart test test/player_service_test.dart test/rest_auth_test.dart` → FAIL.
- [ ] **Step 4:** Implementar `token_verifier.dart`, `fake_token_verifier.dart`, o novo `PlayerService` e as rotas com o middleware de login (que deixa passar `OPTIONS` e `/health`).
- [ ] **Step 5: Atualizar os testes existentes.**
  - Os construtores passam a ser `await PlayerService.load(InMemoryPlayerRepository())`.
  - `syncPlayer(id:…)` vira `await saveMyProfile(uid:…)`.
  - No `server_integration_test.dart`, os helpers `syncPlayer`, `getProfile` e `createSingleMatch` mandam `Authorization: Bearer tok:<id>` e usam `/me` e `/matches/single` sem `playerId`.
  - O `connectWs` continua com `?playerId=` até a Tarefa 3.
- [ ] **Step 6:** `dart test` → todos passam; `dart analyze` sem novos avisos.
- [ ] **Step 7:** Commit `feat: servidor identifica o jogador pelo token e perfis com nick único`.

### Task 3: WebSocket com login na primeira mensagem

**Files:**
- Modify: `backend/lib/routes/ws_handler.dart`
- Modify: `backend/bin/server.dart` (passa o `TokenVerifier`)
- Modify: `backend/test/server_integration_test.dart` (`connectWs` manda a mensagem `auth` com `tok:<id>`, sem query)
- Test: `backend/test/ws_auth_test.dart`

**Interfaces:**
- Consumes: Tarefa 2 (`TokenVerifier`, `FakeTokenVerifier`, `PlayerService`).
- Produces:
  - `WsHandler({…, required TokenVerifier tokenVerifier, Duration authTimeout = const Duration(seconds: 10)})`
  - `static const int unauthorizedCloseCode = 4001;`
  - O evento `connected` continua com `{'playerId': uid}`.

- [ ] **Step 1: Escrever `ws_auth_test.dart`** (servidor em porta 0, `authTimeout` curto quando precisar). Testes:
  - `sem mensagem auth a conexão fecha com 4001 depois do prazo`
  - `token inválido fecha com 4001`
  - `primeira mensagem diferente de auth fecha com 4001`
  - `auth válido recebe connected com o uid do token e ignora playerId da URL`: conecta com `?playerId=intruso` e token `tok:ana`, e recebe `connected.payload.playerId == 'ana'`.
  - `mensagens enviadas antes da confirmação são processadas depois, em ordem`: manda `auth` e, sem esperar, `create_lobby`, e recebe `lobby_updated` depois de `connected`.
  - `segunda conexão do mesmo uid substitui a primeira com 4000`
- [ ] **Step 2:** `dart test test/ws_auth_test.dart` → FAIL.
- [ ] **Step 3:** Implementar o aperto de mão:
  - o handler não lê mais a query;
  - antes da confirmação, cada conexão guarda uma lista de mensagens pendentes;
  - o registro da conexão (substituir a anterior, cancelar remoção pendente, `connected`) acontece só depois do `verify` dar certo.
- [ ] **Step 4:** Atualizar `connectWs` no teste de integração. `dart test` → todos passam; `dart analyze` limpo.
- [ ] **Step 5:** Commit `feat: conexão do jogo exige login na primeira mensagem`.

### Task 4: Firestore e verificação de token de verdade (com emulador)

**Files:**
- Modify: `backend/pubspec.yaml` (`dart pub add firebase_admin_sdk`, que resolve para 0.6.x)
- Create: `backend/lib/storage/firestore_player_repository.dart`
- Create: `backend/lib/auth/firebase_token_verifier.dart`
- Create: `backend/firebase.json`. Emuladores `auth` 9099 e `firestore` 8085, `ui.enabled: false`, `firestore.rules: "firestore.rules"`.
- Create: `backend/firestore.rules`. `rules_version = '2'`, com `match /{document=**} { allow read, write: if false; }`.
- Modify: `backend/.gitignore` (`firebase-debug.log`, `firestore-debug.log`, `.firebase/`)
- Test: `backend/test/emulator/firestore_player_repository_test.dart`, `backend/test/emulator/firebase_token_verifier_test.dart`

**Interfaces:**
- Consumes: Tarefa 1 (contrato, `PlayerRepository`) e Tarefa 2 (`TokenVerifier`, `InvalidTokenException`).
- Produces:
  - `FirestorePlayerRepository(Firestore firestore)`. Usa transações (`runTransaction`, `transaction.get/create/set/delete`) em `saveProfile`, `importLegacy` e `claimLegacy`.
  - `FirebaseTokenVerifier(Auth auth)`. Chama `auth.verifyIdToken(token)` e devolve `.uid`. Qualquer exceção vira `InvalidTokenException`.

- [ ] **Step 1: Testes de emulador.** Os dois arquivos levam `@Tags(['emulator'])` e são pulados (`skip:`) quando `FIRESTORE_EMULATOR_HOST` ou `FIREBASE_AUTH_EMULATOR_HOST` não estão definidas.
  - O teste do repositório inicia `FirebaseApp.initializeApp(options: AppOptions(projectId: 'demo-guess-the-number'))`, limpa as coleções antes de cada teste e roda `runPlayerRepositoryContract`.
  - O teste do verificador cria um usuário no emulador de Auth (`POST http://$FIREBASE_AUTH_EMULATOR_HOST/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake` com e-mail, senha e `returnSecureToken: true`). Depois confere:
    - `token do emulador devolve o uid` (`localId`);
    - `token adulterado lança InvalidTokenException`.
- [ ] **Step 2:** Rodar `firebase emulators:exec --only auth,firestore --project demo-guess-the-number "dart test test/emulator"` → FAIL (classes inexistentes).
- [ ] **Step 3:** Implementar as duas classes. As datas usam `Timestamp` do Firestore e `claimedBy` começa em `null`.
- [ ] **Step 4:**
  - O mesmo comando do Step 2 → PASS (contrato inteiro + verificador).
  - `dart test` sem emulador → todos passam, com os testes de emulador pulados.
  - `dart analyze` limpo.
- [ ] **Step 5:** Commit `feat: perfis no Firestore e conferência do token do Firebase`.

### Task 5: Ligar o servidor ao Firebase, importar perfis antigos e comandos de administração

**Files:**
- Create: `backend/lib/storage/legacy_importer.dart`
- Modify: `backend/lib/storage/json_store.dart` (remove `savePlayers`; fica só leitura)
- Modify: `backend/bin/server.dart`
- Create: `backend/bin/admin.dart`
- Modify: `backend/README.md` (seção "Login e Firebase")
- Test: `backend/test/legacy_importer_test.dart`

**Interfaces:**
- Consumes: Tarefas 1–4.
- Produces:
  - `List<PlayerProfile> selectLegacyProfiles(Map<String, PlayerProfile> fromJson)`. Para nicks repetidos (sem diferenciar maiúsculas), fica só o de maior `totalXp`. No empate, o de mais partidas; persistindo o empate, o menor id.
  - `Future<int> importLegacyFile(JsonStore store, PlayerRepository repo)`.
  - **Configuração do `bin/server.dart`:**
    - `GOOGLE_APPLICATION_CREDENTIALS`: caminho da chave, lida com `Credential.fromServiceAccount(File(path))`.
    - Com as variáveis do emulador definidas, a chave não é exigida, e o projeto vem de `GCLOUD_PROJECT` (padrão `demo-guess-the-number`).
    - Sem chave e sem emulador, o servidor sai com código 1 e esta mensagem, sem imprimir o conteúdo da chave: `Configure GOOGLE_APPLICATION_CREDENTIALS com o caminho da chave da conta de serviço (veja o README).`
    - `LEGACY_PLAYERS_FILE` (padrão `data/players.json`): se existir, é importado ao iniciar (de forma idempotente), e o log mostra `Perfis antigos importados: N`.
    - Em SIGINT, chama `playerService.flush()` antes de sair.
  - `bin/admin.dart`:
    - `dart run bin/admin.dart list-legacy`: id, nick e situação.
    - `dart run bin/admin.dart migrate <legacyId> <uid>`.
    - `dart run bin/admin.dart release-nick <legacyId>`.
    - Usa a mesma configuração do servidor. Diz no fim que é preciso reiniciar o servidor para ver a mudança.

- [ ] **Step 1: Escrever `legacy_importer_test.dart`.** Testes:
  - `duplicado zerado do mesmo nick não é importado` (como a "mariana": o perfil de 38 XP fica, o de 0 XP sai);
  - `nicks diferentes são todos importados`;
  - `importLegacyFile lê o JSON e grava no repositório só uma vez` (usa um `players.json` de teste numa pasta temporária, escrito com `jsonEncode`, e o repo em memória).
- [ ] **Step 2:** `dart test test/legacy_importer_test.dart` → FAIL.
- [ ] **Step 3:** Implementar o importador, a ligação no `bin/server.dart` (`PlayerService.load(FirestorePlayerRepository(app.firestore()))` e `FirebaseTokenVerifier(app.auth())`), o `admin.dart` e o README.
- [ ] **Step 4: Fumaça com o emulador.** Rodar, com uma cópia de teste de `players.json` numa pasta temporária (nunca a real):
  `firebase emulators:exec --only auth,firestore --project demo-guess-the-number "dart run bin/server.dart"` com `PORT=8090` e `LEGACY_PLAYERS_FILE=<temp>/players.json`.
  Conferir no log `Perfis antigos importados: N` e `GET http://127.0.0.1:8090/health` → 200. Depois `dart test` → todos passam e `dart analyze` limpo.
- [ ] **Step 5:** Commit `feat: servidor usa o Firebase e importa os perfis antigos`.

### Task 6: Firebase no app + serviço de login

**Files:**
- Modify: `frontend/pubspec.yaml` (`flutter pub add firebase_core firebase_auth`)
- Modify: `frontend/.gitignore` (`lib/firebase_options.dart`, `firebase.json`, `.firebaserc`)
- Create: `frontend/lib/core/auth/auth_service.dart`
- Create: `frontend/lib/core/auth/firebase_auth_service.dart`
- Create: `frontend/lib/app.dart`. Recebe `GuessTheNumberApp`, `_RootNavigator` e `appRouteObserver`, movidos de `main.dart` sem mudar o comportamento.
- Modify: `frontend/lib/main.dart`. Só inicializa: `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`, cria `FirebaseAuthService` e roda o app.
- Modify: `frontend/test/widget_test.dart` (importa `app.dart` em vez de `main.dart`)
- Create: `frontend/test/support/fake_auth_service.dart`
- Test: `frontend/test/auth_error_message_test.dart`

**Interfaces:**
- Produces (`auth_service.dart`):
  - `class AuthUser { final String uid; final String? email; }`
  - `class AuthFailure implements Exception { final String? message; }`. `message == null` quer dizer cancelamento.
  - `String? authErrorMessage(String code)`. Mapeia os códigos das Global Constraints.
  - `abstract interface class AuthService`:
    - `AuthUser? get currentUser;`
    - `Future<String> idToken({bool forceRefresh = false});`
    - `Future<void> signInWithEmail(String email, String password);`
    - `Future<void> createAccount(String email, String password);`
    - `Future<void> sendPasswordReset(String email);`
    - `Future<void> signInWithGoogle();`
    - `Future<void> signOut();`
    - Todos os métodos que entram lançam `AuthFailure`. `sendPasswordReset` engole `user-not-found` e `invalid-email`, para não revelar contas.
- Produces (`FakeAuthService`): `nextFailure` (código para a próxima chamada), `tokenFor(uid)` = `'tok:<uid>'`, contador `idTokenCalls`, e `signedInAs(uid)`.
- `FirebaseAuthService`:
  - chama `setLanguageCode('pt-BR')`;
  - com `bool.fromEnvironment('USE_AUTH_EMULATOR')`, chama `useAuthEmulator('localhost', 9099)`;
  - o Google usa `signInWithPopup(GoogleAuthProvider())` na web; fora da web lança `AuthFailure('Entrar com Google ainda não está disponível neste aparelho.')`.

- [ ] **Step 1: Escrever `auth_error_message_test.dart`.** Testes:
  - `credencial errada vira E-mail ou senha incorretos.` (`wrong-password`, `user-not-found`, `invalid-credential`, `invalid-login-credentials`);
  - `fechar a janela do Google não gera mensagem` (`popup-closed-by-user`, `cancelled-popup-request` → `null`);
  - `domínio não autorizado explica que o Google não funciona neste endereço`;
  - `código desconhecido usa a mensagem genérica`;
  - um `expect` para cada um dos demais códigos da lista.
- [ ] **Step 2:** `flutter test test/auth_error_message_test.dart` → FAIL.
- [ ] **Step 3:** Implementar `auth_service.dart`, `firebase_auth_service.dart` e `fake_auth_service.dart`. Separar `app.dart` de `main.dart` e atualizar o import do `widget_test.dart`.
- [ ] **Step 4:** `flutter test` → todos passam; `flutter analyze` sem novos avisos; `flutter build web` compila.
- [ ] **Step 5:** Commit (arquivos pelo nome; conferir com `git status` que `lib/firebase_options.dart` NÃO entrou) `feat: Firebase no app e serviço de login`.

### Task 7: Rede com token (REST e WebSocket) e id antigo no aparelho

**Files:**
- Modify: `frontend/lib/core/network/api_client.dart`
- Modify: `frontend/lib/core/network/ws_client.dart`
- Modify: `frontend/lib/core/storage/local_storage.dart`
- Modify: `frontend/test/support/fake_ws_server.dart`. Responde `connected` só depois de receber a mensagem `auth`, e guarda os tokens recebidos em `authTokens`.
- Modify: `frontend/lib/core/state/game_controller.dart`. Só o mínimo para compilar:
  - `playerId` passa a ser o `id` do perfil devolvido pelo servidor (`''` sem perfil);
  - `getMyProfile` / `saveMyProfile` no lugar de `getPlayer(_playerId)` / `syncPlayer`;
  - as regras de sessão ficam para a Tarefa 8.
- Modify: `frontend/lib/main.dart`. Passa `idToken: authService.idToken` aos dois clientes.
- Modify: `frontend/test/ws_client_test.dart`, e os testes que constroem `ApiClient`/`WsClient`, para compilar com as novas assinaturas (`idToken: () async => 'tok:p1'`).
- Test: `frontend/test/api_client_test.dart`, `frontend/test/ws_client_test.dart` (novos casos)

**Interfaces:**
- Consumes: Tarefa 6 (`AuthService.idToken`). Rotas e textos das Tarefas 2 e 3.
- Produces:
  - `ApiClient({required String host, required Future<String> Function() idToken, http.Client? httpClient})`. Métodos:
    - `Future<PlayerProfile?> getMyProfile()` (404 → `null`)
    - `Future<PlayerProfile> saveMyProfile({required String nick, required PlayerColor color})`
    - `Future<PlayerProfile?> migrateLegacyProfile(String legacyId)` (404 → `null`)
    - `Future<PlayerProfile?> getPlayer(String id)`
    - `Future<List<PlayerProfile>> searchOnline({required String query})`
    - `Future<MatchState> createSinglePlayerMatch({required SecretMode secretMode, required NumberRange range, bool cardsEnabled = true})`
    - `checkHealth()` não muda.
    - Toda chamada, menos `/health`, manda `authorization: Bearer <token>`.
    - 401 → `UnauthorizedException`, que estende `ApiException`.
  - O construtor de `WsClient` ganha o parâmetro obrigatório `required Future<String> Function() idToken`, além dos parâmetros atuais. `connect({required String host})`:
    - a URI fica sem query;
    - cada abertura (`_open`) busca um token novo e manda `{"action":"auth","payload":{"token":…}}` como primeira mensagem;
    - se buscar o token falhar, conta como queda e agenda nova tentativa;
    - fechamento 4001 → emite `WsEvent('unauthorized', {})` e para de reconectar;
    - `static const unauthorizedCloseCode = 4001`.
  - `LocalStorage`:
    - `String? get legacyPlayerId` (lê `rn_player_id` sem criar);
    - `Future<void> clearLegacyPlayerId()`;
    - saem `getOrCreatePlayerId` e `savePlayerId`.

- [ ] **Step 1: Escrever os testes.**
  - `api_client_test.dart` (com `MockClient`):
    - `chamadas levam o token no cabeçalho Authorization`;
    - `health não leva token`;
    - `401 vira UnauthorizedException`;
    - `partida single não envia playerId`;
    - `getMyProfile devolve null no 404`.
  - `ws_client_test.dart`:
    - `a primeira mensagem é auth com o token`;
    - `cada reconexão pede um token novo ao provedor` (o servidor falso derruba a 1ª conexão; `authTokens == ['t1','t2']`);
    - `fechamento 4001 emite unauthorized e não reconecta`.
- [ ] **Step 2:** `flutter test test/api_client_test.dart test/ws_client_test.dart` → FAIL.
- [ ] **Step 3:** Implementar e ajustar `FakeWsServer` e os testes existentes.
- [ ] **Step 4:** `flutter test` → todos passam; `flutter analyze` sem novos avisos.
- [ ] **Step 5:** Commit `feat: app envia o login nas chamadas e na conexão do jogo`.

### Task 8: Sessão no GameController (entrar, sair, migrar, salvar perfil)

**Files:**
- Modify: `frontend/lib/core/state/game_controller.dart`
- Modify: `frontend/lib/main.dart` (passa o `AuthService` ao controlador)
- Modify: `frontend/test/game_controller_profile_test.dart`. Substitui o teste do "aparelho novo com nick existente", cujo comportamento é removido.
- Modify: `frontend/test/game_controller_reconnect_test.dart`, `frontend/test/card_widgets_test.dart` (`_GameTestController`) e `frontend/test/widget_test.dart` (construtores com `FakeAuthService`).
- Test: `frontend/test/game_controller_session_test.dart`

**Interfaces:**
- Consumes: Tarefas 6 e 7.
- Produces:
  - `GameController({required LocalStorage storage, required ApiClient apiClient, required WsClient wsClient, required AuthService auth})`
  - `bool get isSignedIn`
  - `String get playerId` (uid ou `''`)
  - `Future<bool> signInWithEmail(String email, String password)`
  - `Future<bool> createAccount(String email, String password, String confirmPassword)`
  - `Future<bool> signInWithGoogle()`
  - `Future<void> sendPasswordReset(String email)`. Põe em `infoMessage` o texto fixo.
  - `Future<void> signOut()`
  - `Future<bool> syncProfile({required String nick, required PlayerColor color})`. Mesmo nome de hoje, agora via `saveMyProfile`.
  - Constantes `sessionExpiredMessage`, `resetSentMessage`, `emptyFieldsMessage` e `passwordMismatchMessage`, com os textos das Global Constraints.
  - **Comportamento:**
    - Depois de entrar, e no `initialize()` se já houver sessão, roda `_loadSession()`: primeiro `getMyProfile`; se não houver perfil e existir `legacyPlayerId`, chama `migrateLegacyProfile`. Com sucesso, limpa o id antigo. Havendo perfil, conecta o WebSocket (o `WsClient` já busca o token sozinho).
    - O evento `unauthorized` faz `signOut()` e põe `sessionExpiredMessage` em `errorMessage`.
    - `AuthFailure` com `message == null` não põe erro.

- [ ] **Step 1: Escrever `game_controller_session_test.dart`.** Usa `FakeAuthService`, `MockClient` e `FakeWsServer`, com `test()` e não `testWidgets()`, como nos testes atuais de I/O. Testes:
  - `entrar carrega o perfil e conecta o jogo com o token`
  - `primeiro login sem perfil migra o id antigo, limpa o id e pula a tela de nick` (`profile` preenchido; `legacyPlayerId == null`)
  - `primeiro login sem perfil e sem id antigo fica sem perfil`
  - `sair limpa perfil, sala, partida e convite e desconecta`
  - `sair e entrar com outra conta não herda estado e reconecta com o novo token` (`authTokens.last == 'tok:bia'`)
  - `conexão recusada por login encerra a sessão com a mensagem`
  - `campos vazios e senhas diferentes mostram a mensagem sem chamar o Firebase`
  - `esqueci minha senha sempre mostra a mesma mensagem`
  - `cancelar o Google não mostra erro`
- [ ] **Step 2:** `flutter test test/game_controller_session_test.dart` → FAIL.
- [ ] **Step 3:** Implementar e ajustar os testes e construtores existentes.
- [ ] **Step 4:** `flutter test` → todos passam; `flutter analyze` sem novos avisos.
- [ ] **Step 5:** Commit `feat: sessão de login no controlador do jogo`.

### Task 9: Tela de login, navegação e botão Sair

**Files:**
- Create: `frontend/lib/features/auth/login_screen.dart`
- Modify: `frontend/lib/app.dart` (`_RootNavigator`)
- Modify: `frontend/lib/features/dashboard/dashboard_screen.dart` (novo `onSignOut` e botão "Sair" nas `actions` do AppBar)
- Modify: `frontend/README.md`. Explica como gerar `firebase_options.dart` com `flutterfire configure`, a flag `--dart-define=USE_AUTH_EMULATOR=true` e que o Google só funciona em `localhost` até a parte 3.
- Test: `frontend/test/login_screen_test.dart`, `frontend/test/widget_test.dart` (navegação)

**Interfaces:**
- Consumes: Tarefa 8 (métodos de sessão do `GameController`).
- Produces:
  - `LoginScreen({required GameController controller, required VoidCallback onSignedIn})`. A tela tem:
    - campos com as chaves `login-email`, `login-password` e `login-password-confirm` (este só no modo criar conta);
    - botão `login-submit`, com o texto `ENTRAR` ou `CRIAR CONTA`;
    - `login-toggle-mode`, com o texto `Criar conta` ou `Já tenho conta`;
    - `login-forgot` (`Esqueci minha senha`) e `login-google` (`Entrar com Google`);
    - um título `Entrar` / `Criar conta` em `AppFonts.display`.
  - Mostra `errorMessage` e `infoMessage` do controlador e desativa os botões enquanto `isLoading`. O visual segue as telas atuais (cores de `AppColors`).
  - `DashboardScreen(..., required VoidCallback onSignOut)`, com o botão `Sair` (chave `dashboard-sign-out`).
  - **Navegação:**
    - na tela inicial, "ENTRAR NO JOGO" sem sessão leva ao `LoginScreen`;
    - ao entrar, vai ao painel se há perfil e à escolha de nick e cor se não há (substituindo a tela de login);
    - com sessão, o comportamento é o de hoje;
    - "Sair" chama `controller.signOut()`, volta à primeira rota e abre o `LoginScreen`.

- [ ] **Step 1: Escrever os testes de widget** (`FakeAuthService` e `MockClient`; tela 360x800). Testes:
  - `sem sessão, ENTRAR NO JOGO abre a tela de login`
  - `entrar com perfil vai ao painel`
  - `entrar sem perfil vai à escolha de nick e cor`
  - `criar conta com senhas diferentes mostra As senhas não conferem.`
  - `Entrar com Google cancelado não mostra erro`
  - `Google em endereço não autorizado mostra a mensagem do endereço`
  - `Sair volta à tela de login e encerra a sessão`
  - `tela de login cabe em 360 px sem estouro`
- [ ] **Step 2:** `flutter test test/login_screen_test.dart test/widget_test.dart` → FAIL.
- [ ] **Step 3:** Implementar a tela, a navegação, o botão e o README.
- [ ] **Step 4:** `flutter test` → todos passam; `flutter analyze` sem novos avisos; `flutter build web` compila.
- [ ] **Step 5:** Commit `feat: tela de login e botão Sair`.

---

## Verificação final (controlador, depois da revisão final)

1. **Ponta a ponta no emulador.** Nada aqui toca o projeto real.
   - **Servidor:** com `firebase emulators:exec --only auth,firestore --project demo-guess-the-number`, rodar o servidor na porta 8090, com uma cópia de teste do `players.json` numa pasta temporária.
   - **App:** `flutter build web --dart-define=USE_AUTH_EMULATOR=true`, servido localmente e apontando para `127.0.0.1:8090`.
   - **Roteiro com o Playwright:**
     1. criar conta;
     2. escolher nick;
     3. jogar uma partida contra o Bot;
     4. "Sair";
     5. entrar de novo e conferir o placar;
     6. testar o nick já usado;
     7. testar a migração com um `rn_player_id` de teste.
2. **Varredura de segredos antes de qualquer push.** Nos diffs dos dois repos, não pode aparecer:
   - `private_key`
   - `BEGIN PRIVATE KEY`
   - `AIza`
   - `firebase_options.dart`
   - o e-mail do usuário
3. **Passos com o usuário** (pedir antes):
   - restringir a chave web no Google Cloud aos endereços do jogo;
   - primeiro teste no projeto real;
   - ligar o servidor real com a chave (a importação dos perfis antigos acontece aí).
