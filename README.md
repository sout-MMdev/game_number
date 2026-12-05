# Guess the number (`guess_the_number`)

Jogo mobile multiplayer local desenvolvido em **Flutter** (frontend) e **Dart** (backend), projetado para rodar localmente na mesma rede Wi-Fi.

---

## 1. Stack e Estrutura de Repositórios

* **Pastas do projeto:** `frontend/` (este repositório, `guess_the_number`) e `backend/` (repositório privado `guess_the_number_backend`), lado a lado na mesma pasta.
* **Frontend (Mobile):** Flutter `3.47.4` / Dart `3.13.3` — pasta `frontend`
* **Backend (Servidor Local):** Dart `3.13.3` (`shelf`, `shelf_router`, `shelf_web_socket`) — pasta `../backend`
* **Comunicação:**
  * **HTTP / REST:** Sincronização de perfil, consulta de painel, busca de jogadores online e criação de partida Single Player.
  * **WebSocket:** Convites em tempo real pelo nick, sala/lobby, escolha de número secreto, turnos e palpites instantâneos.
* **Persistência:** Armazenamento local no backend (arquivo JSON ou SQLite) para perfis, vitórias e XP; estado das partidas ativas em memória RAM.
* **Conexão em Rede Local:** Os dispositivos mobile conectam-se ao **IP local** da máquina que executa o servidor Dart (ex.: `192.168.1.X:8080`).

---

## 2. Regras de Negócio

### 2.1. Perfil, Nick e Cores
* **Identidade fixa (`playerId`):** Cada dispositivo gera e salva um `UUID v4` localmente (`shared_preferences`). Isso permite que o jogador **troque seu nick quantas vezes quiser** sem perder vitórias, XP ou nível.
* **Cores disponíveis (6 opções):** `Azul`, `Vermelho`, `Rosa`, `Amarelo`, `Verde` e `Roxo`.
* **Restrição por partida:** Jogadores na mesma sala/partida **não podem ter o mesmo nick nem a mesma cor**.

### 2.2. Painel do Usuário & Sistema de Nível (`Lvl 1` ao `Lvl 30`)
* Cada jogador possui um painel próprio exibindo seu nick, cor, **vitórias**, partidas jogadas e barra de progresso de nível.
* **Ganho de XP:**
  * **Vitória:** `+10 XP` (e `+1` vitória contabilizada)
  * **Derrota / Eliminação:** `+2 XP`
* **Progressão de Nível:**
  * Nível inicial: **Lvl 1** (`0 XP`)
  * **Lvl 1 ao Lvl 29:** `100 XP` por nível (`2.800 XP` acumulados para chegar ao Lvl 29)
  * **Lvl 29 para o Lvl 30:** `400 XP` (`3.200 XP` acumulados para chegar ao Lvl 30)
  * Nível máximo: **Lvl 30**

### 2.3. Modos de Jogo
* **Single Player (1 vs Bot):** Partida contra um jogador virtual controlado por script no backend (estratégia baseada nos limites de Maior/Menor com variação aleatória, podendo ganhar ou perder).
* **Multiplayer (2 a 5 jogadores):** Um jogador cria a sala e convida amigos pelo **nick**.

### 2.4. Submodos de Número e Faixas
* **Número Aleatório (`RANDOM`):** O servidor sorteia um número secreto para cada jogador.
* **Número Escolhido (`CHOSEN`):** Cada jogador define secretamente o seu próprio número antes de os turnos iniciarem.
* **Faixas disponíveis:** `100`, `150`, `200`, `300` (intervalo de `1` até o limite escolhido).

### 2.5. Mecânica de Turnos, Dicas e Eliminação
1. Apenas jogadores ainda não eliminados jogam na fila de turnos.
2. Na sua vez, o jogador seleciona um oponente ativo (automático no 1v1) e envia um palpite.
3. O servidor compara o palpite com o `secretNumber` do alvo:
   * Se errar, retorna a dica **privada apenas para quem chutou** informando se o número secreto é **Maior** ou **Menor** que o palpite (os demais jogadores veem apenas que houve erro).
   * Se acertar, o jogador alvo é **eliminado** da partida e o acerto é anunciado para todos.
4. A partida continua eliminando jogadores até restar **apenas 1 sobrevivente**, que é declarado **vencedor** (`+10 XP`). Todos os eliminados recebem `+2 XP`.
5. Por segurança, o `secretNumber` dos adversários nunca é enviado aos clientes enquanto eles estiverem ativos na partida.

---

## 3. Estrutura de Dados

### Enums
* `PlayerColor`: `blue`, `red`, `pink`, `yellow`, `green`, `purple`
* `GameType`: `singlePlayer`, `multiplayer`
* `SecretMode`: `random`, `chosen`
* `NumberRange`: `100`, `150`, `200`, `300`
* `MatchStatus`: `lobby`, `choosingNumbers`, `inProgress`, `finished`
* `GuessHint`: `higher`, `lower`, `exact`

### Modelos Principais
* **`PlayerProfile`:** `id` (UUID), `nick`, `color`, `wins`, `losses`, `totalXp` (nível e progresso calculados de forma pura a partir de `totalXp`).
* **`Invite`:** `inviteId`, `matchId`, `fromPlayerId`, `fromNick`, `toPlayerId`, `secretMode`, `maxRange`, `status`.
* **`MatchState`:** `matchId`, `gameType`, `secretMode`, `maxRange`, `status`, `currentTurnPlayerId`, `winnerId`, `players` (`List<MatchPlayer>`), `history` (`List<GuessRecord>`).
* **`MatchPlayer`:** `playerId`, `nick`, `color`, `isBot`, `isHost`, `hasChosenSecret`, `isEliminated`, `secretNumber?` (omitido para outros jogadores durante a partida).
* **`GuessRecord`:** `turnNumber`, `fromPlayerId`, `targetPlayerId`, `guessValue`, `hint`, `createdAt`.

---

## 4. Contrato de Comunicação (Resumo)

* **REST:**
  * `POST /players/sync` — Cria/atualiza perfil (`id`, `nick`, `color`).
  * `GET /players/{id}` — Retorna dados do painel do jogador.
  * `GET /players/online?nick=...` — Busca jogadores online para convite.
  * `POST /matches/single` — Inicia partida Single Player contra o Bot.
* **WebSocket (`/ws?playerId=...`):**
  * Cliente → Servidor: `create_lobby`, `send_invite`, `respond_invite`, `start_match`, `submit_secret`, `make_guess`.
  * Servidor → Cliente: `invite_received`, `lobby_updated`, `match_state`, `guess_result`, `match_finished`, `error_event`.

---

## 5. Estrutura de Pastas Planejada

### Frontend (`frontend/lib`)
* `core/theme/` — Paleta das 6 cores e tema visual.
* `core/network/` — Cliente HTTP e cliente WebSocket (configurável por IP local).
* `core/storage/` — Persistência do `playerId` e IP do servidor.
* `models/` — Modelos Dart (`PlayerProfile`, `MatchState`, `LevelProgress`, etc.).
* `features/onboarding/` — Escolha inicial de nick e cor.
* `features/dashboard/` — Painel do jogador (vitórias, barra Lvl 1–30, edição de perfil).
* `features/lobby/` — Seleção de modos, convites por nick e sala de espera.
* `features/game/` — Escolha do número secreto, turnos, histórico de dicas e resultado.

### Backend (`backend`)
* `bin/server.dart` — Servidor HTTP + WebSocket na porta `8080`.
* `lib/models/` — Modelos compartilhados e enums.
* `lib/services/` — `player_service.dart`, `lobby_service.dart`, `match_engine.dart`, `bot_ai.dart`.
* `lib/storage/` — Persistência local em JSON/SQLite.
* `lib/routes/` — Rotas REST e handler WebSocket.


---

## 6. Assets Visuais e Animações (dotLottie & Rive)

Os assets adicionados em `src/img/` utilizam **dotLottie (`.lottie`)** e **Rive (`.riv`)** (dependências recomendadas no Flutter: `lottie` + `dotlottie_loader` para `.lottie`, e `rive` para `.riv`):

* **Capa / Splash de Entrada:** `src/img/homeScreen/imgLotti/game_asset.lottie`
* **Barra de XP / Nível:** `src/img/candy-progress.riv`
* **Recompensa de XP (`+10` / `+2`):** `src/img/coin.riv`
* **Vitória na Partida:** `src/img/confetti-rain.riv`
* **Level Up:** `src/img/treasure-chest.riv`
* **Loading / Aguardando Turno:** `src/img/spark-spinner.riv`
* **Botões Animados:** `src/img/duo-button.riv`, `src/img/shine-button.riv`
* **Efeitos / Personagem:** `src/img/follow-eyes.riv`, `src/img/orange-fog.riv`

---

## 7. Login com Firebase (e-mail/senha e Google)

O jogo agora exige login. A tela inicial leva ao login quando não há sessão; o painel tem o botão **Sair**.

### 7.1. Gerar `lib/firebase_options.dart`

O arquivo `lib/firebase_options.dart` está no `.gitignore` e **não vai para o repositório**: cada máquina precisa gerá-lo localmente.

```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=<id-do-projeto> --platforms=web
```

Peça o `<id-do-projeto>` a quem administra o projeto no Firebase. Nunca coloque chaves nem o id real em commits, README ou chat.

### 7.2. Emulador do Auth (sem tocar no projeto real)

Com o emulador do Firebase Auth rodando na porta `9099` (projeto `demo-guess-the-number`), aponte o app para ele:

```bash
flutter run -d chrome --dart-define=USE_AUTH_EMULATOR=true
```

O mesmo vale para `flutter build web --dart-define=USE_AUTH_EMULATOR=true`.

### 7.3. Limitação do login com Google (até a parte 3)

**Entrar com Google só funciona em `localhost`** até a parte 3 (domínios autorizados). Se abrir o jogo pelo IP da rede (ex.: `192.168.1.X`), use **e-mail e senha**; o app avisa quando o Google não está disponível naquele endereço.

### 7.4. Perfil de antes do login (recuperação)

Quem já jogava antes do login tem o perfil antigo (nick, cor, vitórias e XP) no servidor, ligado ao id que o navegador guardou em `rn_player_id`. No primeiro login o app tenta recuperar esse perfil sozinho, antes de criar qualquer outro.

* **Abra o jogo no mesmo endereço de antes** (mesmo host e porta). O `rn_player_id` fica guardado no navegador **daquele endereço**: em outro endereço, ou em outro navegador, o app não encontra o id e o perfil antigo não é recuperado.
* **Se o nick aparecer como "em uso"** (`Esse nick já está em uso.`) na tela de criar o perfil, **não crie outro perfil** com outro nick: fale com o administrador do servidor. Ele consegue ligar o perfil antigo à sua conta pelo comando `migrate` do backend (ou `migrate --replace`, se um perfil novo já tiver sido criado). Ver o README do backend.

---

## 8. Publicar

O app web é publicado em `https://guess-the-number.web.app` (site `guess-the-number` do Firebase Hosting) e fala com o servidor em `https://guess-the-number-server-ba0m.onrender.com` por https/wss.

### 8.1. Montar com o endereço fixo

```bash
flutter build web --release --dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com
```

Com `SERVER_URL`, o app usa sempre esse endereço (https/wss) e esconde o diálogo "Servidor Local (Wi-Fi)", o texto `Servidor: ...` e o indicador online/offline da tela inicial. Sem o `--dart-define`, nada muda: o app continua falando com o servidor local por `http`/`ws` (porta 8080 por padrão).

### 8.2. Seção `hosting` do `firebase.json`

O `firebase.json` é local (está no `.gitignore`). Acrescente nele esta seção, sem mexer no resto:

```json
"hosting": {
  "site": "guess-the-number",
  "public": "build/web",
  "rewrites": [{ "source": "**", "destination": "/index.html" }],
  "headers": [
    {
      "source": "**/*.@(js|json|html)",
      "headers": [{ "key": "Cache-Control", "value": "no-cache" }]
    }
  ]
}
```

Depois: `firebase deploy --only hosting:guess-the-number`.

## Sons e músicas

- **Músicas:** os arquivos `.mp3` não vão para o git. Coloque-os em `src/audio/musica/` com os nomes exatos listados em `src/audio/musica/LEIA-ME.md`. Sem eles o jogo funciona, só que sem música.
- **Efeitos:** os `.wav` em `src/audio/efeitos/` são gerados por código. Para refazê-los, rode `dart run tool/gerar_sons.dart`.
- **Botão de som:** na barra do painel, da sala e da partida, o ícone de volume abre um menu com "Música" e "Efeitos", que ligam e desligam cada um (a escolha fica salva no aparelho).
- **Publicar:** `firebase deploy --only hosting:guess-the-number` (o id real do projeto fica só nos arquivos locais, fora do git: `firebase.json`, `.firebaserc` e `lib/firebase_options.dart`; a documentação usa o marcador `<id-do-projeto>`).
