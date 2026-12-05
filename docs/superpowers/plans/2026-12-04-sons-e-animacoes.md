# Parte 5 — Sons, músicas e animações: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o jogo toca música no menu e em rodízio nas partidas, efeitos de clique, início, vitória e derrota, mostra o troféu na vitória e o spinner animado ao acordar o servidor, com som controlável pelo jogador.

**Architecture:** um `AudioService` (preferências, música pendente, rodízio) fala com o áudio por uma interface `AudioBackend`. A implementação real usa `audioplayers`; os testes usam um backend falso. Um `MusicDirector` escuta o `GameController` e traduz o estado em cena (menu, partida, fim). As telas só tocam o clique, pelo `AudioScope`.

**Tech Stack:** Flutter, `audioplayers` (novo), `lottie` + `dotlottie_loader` e `rive` (já no projeto), `shared_preferences`.

**Spec:** `docs/superpowers/specs/2026-12-04-sons-e-animacoes-design.md`

## Global Constraints

- **Pastas:**
  - músicas em `src/audio/musica/`, **fora do git**: só o `LEIA-ME.md` dessa pasta é versionado;
  - efeitos em `src/audio/efeitos/` (versionados);
  - troféu em `src/img/trophy.lottie` (versionado).
- **Faixas:**
  - menu: `src/audio/musica/cscprod-eternal-surge-275773.mp3`;
  - partida, em rodízio: `src/audio/musica/lnplusmusic-game-gaming-music-644130.mp3`, `src/audio/musica/sub_clair-game-music-628077.mp3` e `src/audio/musica/monume-retro-arcade-game-music-629809.mp3`.
- **Efeitos:** `src/audio/efeitos/clique.wav`, `inicio.wav`, `vitoria.wav`, `derrota.wav`, gerados por `tool/gerar_sons.dart`. Nada é baixado da internet.
- **Volume:** música 0,35; efeitos 0,8.
- **Preferências no aparelho:** `rn_music_on` e `rn_sfx_on`, booleanos, padrão `true`.
- **Botão de som:**
  - ícone `Icons.volume_up_rounded`, ou `Icons.volume_off_rounded` com música e efeitos desligados; tooltip "Som";
  - menu com as opções marcáveis "Música" e "Efeitos";
  - chaves `Key('dashboard-sound')`, `Key('lobby-sound')` e `Key('game-sound')`.
- **Falha de áudio nunca vira exceção na tela** (arquivo ausente, formato, bloqueio do navegador).
- **Cores:** novas cores de tela só por `context.palette` (a guarda da parte 4 falha com `AppColors.`/`Color(0x`/`Colors.white` nas telas).
- **Idioma:** textos e comentários em pt-BR.
- **Git:**
  - nunca `git add -A`;
  - nunca versionar `.idea/`, `*.iml`, `.firebase/`, `firebase.json`, `lib/firebase_options.dart` nem os `.mp3`.
- **Servidores:** nunca a 8080.
- **Suítes:** `flutter test` verde e `flutter analyze` só com os 5 infos antigos.

## Review Focus

1. **O controlador notifica muitas vezes por segundo durante a partida.** A música não pode reiniciar nem o efeito repetir: o `MusicDirector` só age quando a cena muda. Teste na Tarefa 3.
2. **Reconexão no meio da partida** (a partida some e volta com o mesmo `matchId`): a faixa não troca e o som de início não toca de novo. Teste na Tarefa 3.
3. **Navegador bloqueia o som antes do primeiro toque.** A música fica pendente e toca no primeiro toque; o toque seguinte não reinicia. Testes nas Tarefas 2 e 3.
4. **Aba escondida.** A música pausa e volta ao reabrir, e não volta se o jogador desligou a música nesse meio-tempo. Teste na Tarefa 3.
5. **Clone sem as músicas.** O app roda em silêncio, sem erro na tela, e `flutter build web` funciona com a pasta só com o `LEIA-ME.md`. Teste de "backend falha" na Tarefa 2; a pasta e o `pubspec` na Tarefa 1.

---

### Task 1: Efeitos gerados, pastas de áudio e pacote

**Files:**
- Create: `tool/gerar_sons.dart`, `src/audio/efeitos/clique.wav`, `inicio.wav`, `vitoria.wav` e `derrota.wav` (gerados), `src/audio/musica/LEIA-ME.md`
- Modify: `pubspec.yaml` (dependência `audioplayers` via `flutter pub add audioplayers`; assets `src/audio/efeitos/` e `src/audio/musica/`), `pubspec.lock`, `.gitignore` (`src/audio/musica/*.mp3`)
- Test: `test/gerar_sons_test.dart`

**Interfaces:**
- Produces: os 4 WAV nos caminhos da Global Constraints, todos PCM 16 bits, mono, 22050 Hz; `audioplayers` disponível.

**Sons (valores fixos):**
- Ataque de 5 ms e soltura até zero no fim (sem estalo); pico normalizado em 0,8.
- `clique`: 45 ms, senoide varrendo de 1200 Hz a 900 Hz, decaimento rápido.
- `inicio`: notas C5 523,25 · E5 659,25 · G5 783,99 com 90 ms cada, depois C6 1046,5 por 220 ms.
- `vitoria`: arpejo C5 · E5 · G5 · C6 com 110 ms cada, depois o acorde C5+E5+G5+C6 por 700 ms, decaindo.
- `derrota`: G4 392 por 180 ms, E4 329,63 por 180 ms e C4 261,63 por 420 ms, decaindo.
- Timbre: senoide + 2º harmônico a 30%, para soar "de jogo".

- [ ] **Step 1: Write the failing test** `test/gerar_sons_test.dart`. Para cada um dos 4 arquivos em `src/audio/efeitos/`, o teste `'<nome>.wav é WAV PCM 16 bits mono 22050 Hz com a duração certa'` confere:
  - bytes 0–3 = `RIFF`, 8–11 = `WAVE`;
  - formato 1, 1 canal, 22050 Hz, 16 bits;
  - duração = bytes de dados / 44100 s, com tolerância de ±20 ms sobre 0,045 / 0,49 / 1,14 / 0,78 s;
  - nenhuma amostra acima de 0,8 × 32767 (+1 de arredondamento).
- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/gerar_sons_test.dart`
  Expected: FAIL (arquivos não existem).
- [ ] **Step 3: Implementar** `tool/gerar_sons.dart`: script `dart:io`/`dart:math` que escreve os 4 arquivos. Rodar `dart run tool/gerar_sons.dart`. Depois:
  - `flutter pub add audioplayers`;
  - assets no `pubspec.yaml`;
  - linha no `.gitignore`;
  - `src/audio/musica/LEIA-ME.md` com:
    - os 4 nomes de arquivo;
    - a origem (baixadas pelo dono do projeto; nome no padrão do Pixabay);
    - o motivo de ficarem fora do git (licença sem redistribuição dos arquivos soltos, repositório público, ~16 MB);
    - o aviso de que sem elas o jogo roda sem música.
- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test test/gerar_sons_test.dart`, `flutter test`, `flutter analyze`
  Expected: PASS; suíte verde; analyze sem novos.
- [ ] **Step 5: Commit** (sem os `.mp3`; confira com `git status` que nenhum `.mp3` entrou)
  ```bash
  git add tool/gerar_sons.dart src/audio/efeitos/clique.wav src/audio/efeitos/inicio.wav src/audio/efeitos/vitoria.wav src/audio/efeitos/derrota.wav src/audio/musica/LEIA-ME.md pubspec.yaml pubspec.lock .gitignore test/gerar_sons_test.dart
  git commit -m "feat: efeitos sonoros gerados e pastas de áudio"
  ```

### Task 2: Serviço de áudio

**Files:**
- Create: `lib/core/audio/audio_backend.dart`, `lib/core/audio/audioplayers_backend.dart`, `lib/core/audio/audio_service.dart`
- Modify: `lib/core/storage/local_storage.dart`
- Test: `test/audio_service_test.dart` (com `FakeAudioBackend` em `test/support/fake_audio_backend.dart`)

**Interfaces:**
- Consumes: assets da Tarefa 1.
- Produces:
  - `enum Sfx { clique, inicio, vitoria, derrota }`.
  - `abstract class AudioBackend`:
    - `Future<void> playLoop(String asset, {required double volume})`
    - `Future<void> stopMusic()`
    - `Future<void> pauseMusic()`
    - `Future<void> resumeMusic()`
    - `Future<void> playSfx(String asset, {required double volume})`
  - `class SilentAudioBackend implements AudioBackend`, que não faz nada.
  - `class AudioplayersBackend implements AudioBackend`:
    - um `AudioPlayer` de música (`ReleaseMode.loop`) e um `AudioPlayer` por efeito;
    - os assets estão em `src/`, não em `assets/`, então usar `AudioCache(prefix: '')` nos players.
  - `class AudioService extends ChangeNotifier`, com construtor `AudioService({required AudioBackend backend, LocalStorage? storage, Random? random})` e `factory AudioService.silent()`:
    - constantes `static const String menuTrack`, `static const List<String> matchTracks`, `static const double musicVolume = 0.35`, `static const double sfxVolume = 0.8` e `static String sfxAsset(Sfx s)`;
    - `bool get musicOn`, `bool get sfxOn`, `String? get currentTrack`;
    - `Future<void> setMusicOn(bool)` e `Future<void> setSfxOn(bool)`, que gravam e notificam;
    - `Future<void> playMenuMusic()`: se a cena já é o menu, nada;
    - `Future<void> playMatchMusic(String matchId)`: se o `matchId` é o mesmo da faixa atual, nada; senão, a próxima faixa do rodízio. A primeira faixa da sessão sai de `random.nextInt(3)`;
    - `Future<void> stopMusic()`;
    - `Future<void> playSfx(Sfx sfx)`: nada com os efeitos desligados;
    - `Future<void> unlock()`: toca a música pendente, se houver;
    - `Future<void> pauseForBackground()` e `Future<void> resumeFromBackground()`.
  - **Regras:**
    - Toda chamada ao backend fica em `try/catch`. Se o `playLoop` falha, a faixa desejada fica **pendente** e o `unlock()` tenta de novo.
    - Com a música desligada, a faixa desejada é lembrada sem tocar; religar toca essa faixa.
    - `resumeFromBackground` não toca nada se a música foi desligada.
  - `LocalStorage`: `bool get musicOn`, `Future<void> setMusicOn(bool)`, `bool get sfxOn` e `Future<void> setSfxOn(bool)`, nas chaves `rn_music_on` e `rn_sfx_on`.

- [ ] **Step 1: Write the failing tests** (backend falso que registra as chamadas e pode ser configurado para lançar no `playLoop`/`playSfx`):
  - `'menu toca a faixa do menu em laço com volume 0,35'`;
  - `'pedir o menu de novo não reinicia'`;
  - `'partidas seguidas avançam o rodízio a partir do sorteio'` (com `Random` fixo: começa no índice sorteado e dá a volta nas 3);
  - `'mesma partida não troca a faixa'`;
  - `'efeito toca com volume 0,8 e não toca com efeitos desligados'`;
  - `'música desligada não toca, grava rn_music_on=false e religar toca a faixa da cena'`;
  - `'falha no playLoop deixa pendente e unlock toca'`;
  - `'unlock sem pendência não chama o backend'`;
  - `'falha no playSfx não escapa'`;
  - `'segundo plano pausa e retoma; não retoma se a música foi desligada no meio'`;
  - `'preferências salvas são lidas ao criar o serviço'`;
  - `'serviço silencioso não lança'`.
- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/audio_service_test.dart`
  Expected: FAIL de compilação.
- [ ] **Step 3: Implementar** os três arquivos e as preferências.
- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test test/audio_service_test.dart`, `flutter test`, `flutter analyze`
  Expected: PASS; suíte verde; analyze sem novos.
- [ ] **Step 5: Commit**
  ```bash
  git add lib/core/audio/audio_backend.dart lib/core/audio/audioplayers_backend.dart lib/core/audio/audio_service.dart lib/core/storage/local_storage.dart test/audio_service_test.dart test/support/fake_audio_backend.dart
  git commit -m "feat: serviço de áudio com rodízio, preferências e desbloqueio"
  ```

### Task 3: Diretor de música e ligação no app

**Files:**
- Create: `lib/core/audio/music_director.dart`, `lib/core/audio/audio_scope.dart`
- Modify: `lib/app.dart`, `lib/main.dart`
- Test: `test/music_director_test.dart`

**Interfaces:**
- Consumes: `AudioService` (Tarefa 2); `GameController.currentMatch` (`MatchState?` com `matchId`, `status` e `winnerId`) e `GameController.playerId`. `exitFinishedMatch()` zera a partida ao voltar ao painel.
- Produces:
  - `MusicDirector({required GameController controller, required AudioService audio})`, com `void start()` (escuta o controlador e aplica a cena atual) e `void dispose()`.
  - **Cena:**
    - sem partida → menu;
    - `lobby`/`choosingNumbers`/`inProgress` → partida(`matchId`);
    - `finished` → fim(`matchId`, venceu = `winnerId == playerId`).
  - **Ações por mudança de cena:**
    - menu → `playMenuMusic()`;
    - partida → `playMatchMusic(matchId)`. Se o `status` passou a `inProgress` nessa partida e o início dela ainda não tocou, `playSfx(Sfx.inicio)`, uma vez por `matchId`;
    - fim → `stopMusic()` e `playSfx(venceu ? Sfx.vitoria : Sfx.derrota)`, uma vez por `matchId`.
  - **Ciclo de vida:** um `AppLifecycleListener` no `start()`:
    - `hidden`/`paused` → `pauseForBackground()`;
    - `resumed` → `resumeFromBackground()`.
  - `class AudioScope extends InheritedNotifier<AudioService>` com `static AudioService of(BuildContext context)`. Sem escopo, devolve um `AudioService.silent()` compartilhado.
  - `VoidCallback? comClique(BuildContext context, VoidCallback? acao)`: `null` se `acao` é `null`; senão toca `Sfx.clique` e chama `acao`.
  - `GuessTheNumberApp({required GameController controller, AudioService? audio})`:
    - envolve o `MaterialApp` em `AudioScope`, com `audio ?? AudioService.silent()`;
    - no `builder`, um `Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => audio.unlock())` em volta do conteúdo atual (tela de acordar incluída).
  - `main.dart` cria `AudioService(backend: AudioplayersBackend(), storage: storage)` e `MusicDirector(...)..start()`, e passa o `audio` ao app.

- [ ] **Step 1: Write the failing tests** (`GameController` real com os fakes de `test/support/` e o `FakeAudioBackend` da Tarefa 2):
  - `'sem partida toca o menu'`;
  - `'entrar na partida toca a faixa da partida'`;
  - `'notificações repetidas na mesma cena não chamam o áudio de novo'`;
  - `'partida em andamento toca o início uma vez'`;
  - `'reconectar na mesma partida não troca faixa nem repete o início'`;
  - `'fim com vitória para a música e toca vitória'`;
  - `'fim com derrota toca derrota'`;
  - `'voltar ao painel retoma o menu'`;
  - `'aba escondida pausa e reaberta retoma'` (via `tester.binding.handleAppLifecycleStateChanged`);
  - `'primeiro toque no app chama unlock'` (monta `GuessTheNumberApp` com o serviço e o backend falso que falha uma vez no `playLoop`).
- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/music_director_test.dart`
  Expected: FAIL de compilação.
- [ ] **Step 3: Implementar** o diretor, o escopo, o app e o `main.dart`.
- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test test/music_director_test.dart`, `flutter test`, `flutter analyze`
  Expected: PASS; os testes antigos seguem verdes sem mudança (o padrão é silencioso); analyze sem novos.
- [ ] **Step 5: Commit**
  ```bash
  git add lib/core/audio/music_director.dart lib/core/audio/audio_scope.dart lib/app.dart lib/main.dart test/music_director_test.dart
  git commit -m "feat: música do menu e da partida e efeitos de início e fim"
  ```

### Task 4: Botão de som, cliques, troféu e spinner

**Files:**
- Create: `lib/core/widgets/sound_menu_button.dart`, `src/img/trophy.lottie` (copiado pelo controlador antes da tarefa)
- Modify:
  - `lib/core/constants/game_assets.dart`: `static const String trophyLottie = 'src/img/trophy.lottie'`;
  - `lib/features/dashboard/dashboard_screen.dart`, `lib/features/lobby/lobby_screen.dart` e `lib/features/game/game_screen.dart`: botão de som na barra, ao lado do botão de tema;
  - os botões de clique listados abaixo;
  - `lib/features/home/server_wake_screen.dart`;
  - `test/server_wake_test.dart:178`;
  - `README.md`, com a seção "Sons e músicas" e o deploy com `--only hosting:guess-the-number`.
- Test: `test/sound_ui_test.dart`

**Interfaces:**
- Consumes: `AudioScope.of`, `comClique`, `Sfx` (Tarefas 2–3); `context.palette` (parte 4).
- Produces:
  - **`SoundMenuButton({required Key key})`:** `PopupMenuButton<String>` com as duas opções marcáveis, que liga e desliga pelo `AudioScope`.
  - **Clique** (via `comClique`) em:
    - login: `login-submit` e `login-google`;
    - tela inicial: o botão de continuar;
    - perfil: salvar;
    - painel: os dois cartões de jogar (contra o bot e multijogador);
    - sala: "JOGAR CONTRA O BOT", "Convidar" e "INICIAR PARTIDA";
    - partida: "CONFIRMAR NÚMERO SECRETO", os dois "CHUTAR", o uso de carta (`_onUseCard`) e "Voltar ao Painel" no fim.
  - **Fim de partida:** no ramo sem "subiu de nível", quem venceu vê `SizedBox(height: 120, key: Key('fim-trofeu'))` com o troféu, no lugar da moeda. O troféu é carregado como a capa da tela inicial (`DotLottieLoader.fromAsset` + `Lottie.memory`, com `errorBuilder` que cai na moeda).
  - **Tela de acordar o servidor:** o `CircularProgressIndicator` vira `SizedBox(height: 72, key: Key('wake-spinner'), child: SafeRiveAsset(assetPath: GameAssets.sparkSpinner))`.

- [ ] **Step 1: Write the failing tests** `test/sound_ui_test.dart`:
  - `'botão de som do painel mostra Música e Efeitos marcados'`;
  - `'desmarcar Música desliga e o ícone vira volume_off só com os dois desligados'`;
  - `'botão de som aparece na sala e na partida'`;
  - `'tocar ENTRAR toca o clique'` (backend falso registra `clique.wav`);
  - `'botão desabilitado continua desabilitado'` (`comClique(ctx, null) == null`);
  - `'vitória mostra o troféu e derrota mostra a moeda'`.
  - Atualizar `test/server_wake_test.dart:178` para `find.byKey(Key('wake-spinner'))`.
- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/sound_ui_test.dart test/server_wake_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implementar.** Se a barra do painel estourar em 360 px com tema + som + "Sair", o "Sair" vira só ícone (com tooltip) abaixo de 400 px. O teste de 360 px da parte 4 continua valendo.
- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test`, `flutter analyze`
  Expected: suíte verde; analyze sem novos.
- [ ] **Step 5: Commit**
  ```bash
  git add lib/core/widgets/sound_menu_button.dart src/img/trophy.lottie lib/core/constants/game_assets.dart <telas alteradas, uma por uma> lib/features/home/server_wake_screen.dart README.md test/sound_ui_test.dart test/server_wake_test.dart
  git commit -m "feat: botão de som, cliques, troféu da vitória e spinner ao acordar"
  ```

### Conferência no navegador (controlador, depois da Tarefa 4)

Tudo local: emuladores, servidor de teste na 8090 e app na 8095 com `USE_AUTH_EMULATOR=true`. Conferir:
- nas requisições de rede, que as músicas e os efeitos carregam com 200 (o caminho `src/audio/...` no web);
- a música do menu depois do primeiro toque;
- a faixa de partida contra o bot e o som de vitória;
- o botão de som desligando.
