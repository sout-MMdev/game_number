# Parte 4 — Tema claro e escuro: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o app ganha um visual claro além do escuro atual, com escolha Sistema/Claro/Escuro no painel, salva no aparelho.

**Architecture:** as cores fixas de `AppColors` passam a ser lidas de uma `ThemeExtension` (`AppPalette`) com uma instância escura (valores de hoje) e uma clara. O `MaterialApp` recebe `theme`, `darkTheme` e `themeMode`, e o modo vem do `GameController`, que o guarda no `LocalStorage`.

**Tech Stack:** Flutter (Material 3), `shared_preferences`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-04-tema-claro-escuro-design.md`

## Global Constraints

- Paleta escura **idêntica** à de hoje, valor por valor: background `0xFF0F1322`, surface `0xFF1A2038`, surfaceLight `0xFF242C4C`, accent `0xFF4CC9F0`, gold `0xFFFFC857`, success `0xFF2EC4B6`, danger `0xFFE63946`, textPrimary `0xFFF8F9FA`, textSecondary `0xFFA9B2D0`.
- Paleta clara: background `0xFFF2F4FA`, surface `0xFFFFFFFF`, surfaceLight `0xFFE3E8F4`, accent `0xFF0B6E99`, gold `0xFF8A5A00`, success `0xFF0B6B61`, danger `0xFFC0262F`, textPrimary `0xFF141A2E`, textSecondary `0xFF4D5672`.
- Tinta de personagem no claro (`playerInk`): blue `0xFF1F5FCC`, red `0xFFB3202B`, pink `0xFFB8195A`, yellow `0xFF7A5600`, green `0xFF0B6B61`, purple `0xFF6A22D6`. No escuro, `playerInk` devolve a própria cor de preenchimento.
- Preenchimento de personagem (`fromPlayerColor`) e texto sobre ele (`foregroundFor`) iguais nos dois temas.
- Chave no aparelho: `rn_theme_mode`, valores `system` | `light` | `dark`; ausente ou inválido = `system`.
- Botão do painel: `Icons.brightness_6_rounded`, `Key('dashboard-theme')`, nas `actions` antes do "Sair"; menu com "Sistema", "Claro", "Escuro", a atual marcada.
- Fora do escopo: cores personalizadas, tema no perfil/servidor, sons (parte 5), contraste da paleta escura.
- Textos e comentários do código em pt-BR, como o resto do projeto.
- Nunca `git add -A`: adicionar arquivos pelo nome. Nunca adicionar `.idea/`, `*.iml`, `firebase.json` nem `lib/firebase_options.dart`.
- Suítes: `flutter test` verde e `flutter analyze` sem avisos novos (hoje há 6 infos antigos).

## Review Focus

1. **Tela montada fora do `MaterialApp` do jogo** (testes que usam `MaterialApp(home: X)` sem a extensão): `context.palette` não pode quebrar; cai na paleta conforme o `brightness` do tema. Teste na Tarefa 1.
2. **Trocar o tema no meio de uma partida ou com a tela "Acordando o servidor…" aberta:** a troca não recria o `Navigator` nem perde estado. Teste na Tarefa 2 (a rota empurrada continua de pé depois da troca).
3. **Painel em tela estreita (360 px)** com o botão novo: sem estouro de layout. Teste na Tarefa 2.
4. **Aparelho muda de claro para escuro com o app aberto no modo Sistema:** o app acompanha. Teste na Tarefa 2 (`platformDispatcher.platformBrightnessTestValue`).
5. **Texto branco fixo (`Colors.white*`) sobre fundo da paleta** some no claro. A Tarefa 3 troca esses usos pela paleta, exceto sobre preenchimento de personagem ou de `accent`, e a guarda aceita só exceções comentadas.

---

### Task 1: Paleta por tema e modo salvo no aparelho

**Files:**
- Create: `lib/core/theme/app_palette.dart`
- Modify: `lib/core/storage/local_storage.dart`, `.gitignore`
- Test: `test/app_palette_test.dart`, `test/local_storage_theme_test.dart`

**Interfaces:**
- Produces:
  - `class AppPalette extends ThemeExtension<AppPalette>` com os campos `Color background, surface, surfaceLight, accent, gold, success, danger, textPrimary, textSecondary` e `Map<PlayerColor, Color> playerInks`.
  - `static const AppPalette dark` (lê as constantes de `AppColors`; inks = cores de preenchimento) e `static const AppPalette light`.
  - `Color playerFill(PlayerColor c)` (= `AppColors.fromPlayerColor`), `Color playerInk(PlayerColor c)`, `Color onPlayerFill(PlayerColor c)` (= `AppColors.foregroundFor`).
  - `copyWith({...9 cores})` e `lerp(other, t)` (cores com `Color.lerp`; `playerInks` de `this` se `t < 0.5`, senão de `other`).
  - `extension AppPaletteContext on BuildContext { AppPalette get palette; }` → `Theme.of(this).extension<AppPalette>()`, ou, se ausente, `AppPalette.light` quando `Theme.of(this).brightness == Brightness.light`, senão `AppPalette.dark`.
  - `LocalStorage.themeMode` (getter `ThemeMode`) e `Future<void> LocalStorage.setThemeMode(ThemeMode mode)`.
- `AppColors` continua existindo em `lib/core/theme/` como fonte das constantes escuras; só o tema pode usá-lo (a guarda vem na Tarefa 3).

- [ ] **Step 1: Write the failing tests** em `test/app_palette_test.dart`:
  - `'paleta escura igual às cores de hoje'`: cada um dos 9 campos de `AppPalette.dark` igual ao valor da Global Constraints.
  - `'paleta clara tem os valores do desenho'`: os 9 campos de `AppPalette.light`.
  - `'textos e destaques do claro têm contraste >= 4,5 nos três fundos'`: para `textPrimary, textSecondary, accent, gold, success, danger` contra `background, surface, surfaceLight`, `contraste(a, b) >= 4.5` (WCAG: `(L1 + 0.05) / (L2 + 0.05)`, com `Color.computeLuminance()`).
  - `'tinta de personagem do claro tem contraste >= 4,5 nos três fundos'`: as 6 cores de `PlayerColor`.
  - `'playerInk no escuro devolve a cor de preenchimento'` e `'playerInk no claro devolve a variante escura'` (os 6 valores).
  - `'playerFill e onPlayerFill iguais nos dois temas'`.
  - `'lerp no meio mistura as cores e lerp(1) vira o outro'` e `'copyWith troca só o campo pedido'`.
  - `'context.palette sem extensão segue o brightness do tema'`: `MaterialApp(theme: ThemeData.light(), home: Builder(...))` → `AppPalette.light`; com `ThemeData.dark()` → `AppPalette.dark`; com a extensão em `extensions` → a instância da extensão.
  Em `test/local_storage_theme_test.dart`: `'sem valor salvo o modo é system'`, `'valor inválido vale system'` (`rn_theme_mode: 'roxo'`), `'grava e lê light e dark'` (confere também `prefs.getString('rn_theme_mode')`).

- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/app_palette_test.dart test/local_storage_theme_test.dart`
  Expected: FAIL de compilação (`AppPalette` e `themeMode` não existem).

- [ ] **Step 3: Implementar** `lib/core/theme/app_palette.dart` e o modo no `LocalStorage` com os nomes acima (chave `_keyThemeMode = 'rn_theme_mode'`). Acrescentar `.firebase/` na seção "# Firebase (gerados / locais)" do `.gitignore`.

- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test test/app_palette_test.dart test/local_storage_theme_test.dart` e depois `flutter test`
  Expected: PASS; suíte inteira verde.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/core/theme/app_palette.dart lib/core/storage/local_storage.dart .gitignore test/app_palette_test.dart test/local_storage_theme_test.dart
  git commit -m "feat: paleta clara e escura e modo de tema salvo no aparelho"
  ```

### Task 2: Tema ligado no app e botão no painel

**Files:**
- Create: `lib/core/theme/app_theme.dart`
- Modify: `lib/core/theme/app_fonts.dart`, `lib/core/state/game_controller.dart`, `lib/app.dart`, `lib/features/dashboard/dashboard_screen.dart` (só a barra)
- Test: `test/theme_mode_test.dart`

**Interfaces:**
- Consumes: `AppPalette.dark/.light`, `LocalStorage.themeMode/setThemeMode` (Tarefa 1).
- Produces:
  - `ThemeData buildAppTheme(AppPalette palette, Brightness brightness)`: base `ThemeData.dark()` ou `ThemeData.light()`, `.copyWith(scaffoldBackgroundColor: palette.background, colorScheme: ColorScheme.fromSeed(seedColor: palette.accent, brightness: brightness), appBarTheme: AppBarTheme(backgroundColor: palette.background, foregroundColor: palette.textPrimary, elevation: 0), extensions: [palette])`, passado por `AppFonts.applyTo`. O tema escuro resultante tem as mesmas cores de hoje.
  - `AppFonts.applyTo` lê `textPrimary` da extensão do tema recebido (com o mesmo recuo por `brightness` da Tarefa 1), e não mais de `AppColors`.
  - `GameController`: `ThemeMode get themeMode`, `ValueListenable<ThemeMode> get themeModeListenable` (lido do armazenamento no construtor) e `Future<void> setThemeMode(ThemeMode mode)` (mesmo modo → não faz nada; senão atualiza, chama `notifyListeners()` e grava).
  - `GuessTheNumberApp` envolve o `MaterialApp` num `ValueListenableBuilder<ThemeMode>` sobre `themeModeListenable`, com `theme: buildAppTheme(AppPalette.light, Brightness.light)`, `darkTheme: buildAppTheme(AppPalette.dark, Brightness.dark)`, `themeMode:` o valor. O `builder` (tela de acordar) e `home` continuam iguais.
  - Painel: `PopupMenuButton<ThemeMode>` com `key: Key('dashboard-theme')`, `tooltip: 'Tema'`, ícone `Icons.brightness_6_rounded`, itens `CheckedPopupMenuItem` "Sistema", "Claro", "Escuro" (marcado = `controller.themeMode`), `onSelected: controller.setThemeMode`.

- [ ] **Step 1: Write the failing tests** em `test/theme_mode_test.dart` (montando `GuessTheNumberApp` como `test/login_screen_test.dart` já faz, com `SharedPreferences.setMockInitialValues`):
  - `'botão de tema do painel abre menu com Sistema, Claro e Escuro'`.
  - `'escolher Claro deixa o app claro e grava light'`: depois do toque, `Theme.of(contexto do painel).brightness == Brightness.light` e `prefs.getString('rn_theme_mode') == 'light'`.
  - `'app aberto com dark salvo começa escuro mesmo com aparelho claro'`.
  - `'modo Sistema segue o aparelho e muda junto'`: `tester.platformDispatcher.platformBrightnessTestValue = Brightness.light` → claro; troca para `dark` e `pump` → escuro.
  - `'trocar o tema não derruba a rota aberta'`: com uma rota empurrada por cima do painel (`Navigator.push` de um `Scaffold` com `Key('rota-teste')`), `controller.setThemeMode(ThemeMode.light)` + `pumpAndSettle` → `find.byKey(Key('rota-teste'))` continua achando.
  - `'painel com 360 px de largura não estoura com o botão de tema'`: `tester.view.physicalSize = Size(360, 640)`, `devicePixelRatio = 1`; `tester.takeException()` nulo nos dois temas.
  - `'tema escuro do app usa as cores de hoje'`: `buildAppTheme(AppPalette.dark, Brightness.dark).scaffoldBackgroundColor == Color(0xFF0F1322)` e `appBarTheme.titleTextStyle!.color == Color(0xFFF8F9FA)`; no claro, título `Color(0xFF141A2E)`.

- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/theme_mode_test.dart`
  Expected: FAIL (`buildAppTheme`, `themeMode` e `Key('dashboard-theme')` não existem).

- [ ] **Step 3: Implementar** `buildAppTheme`, o ajuste do `AppFonts.applyTo`, o modo no `GameController`, o `MaterialApp` e o botão do painel, com as assinaturas acima. Se a barra do painel estourar em 360 px, o texto "Online/Offline" vira só o ícone abaixo de 400 px de largura (o ícone mantém a cor e ganha `Tooltip` com o texto).

- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test test/theme_mode_test.dart` e depois `flutter test` e `flutter analyze`
  Expected: PASS; suíte verde; analyze só com os 6 infos antigos.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/core/theme/app_theme.dart lib/core/theme/app_fonts.dart lib/core/state/game_controller.dart lib/app.dart lib/features/dashboard/dashboard_screen.dart test/theme_mode_test.dart
  git commit -m "feat: escolha de tema Sistema/Claro/Escuro no painel"
  ```

### Task 3: Telas lendo a paleta, guarda contra regressão e conferência visual

**Files:**
- Modify: todos os arquivos de `lib/` fora de `lib/core/theme/` que usam `AppColors.` (hoje: `lib/app.dart` se sobrar algo, `lib/core/widgets/*`, `lib/features/**`), e os `Colors.white*`/`Colors.grey*` de `lib/features/game/game_screen.dart` e `lib/features/onboarding/profile_setup_screen.dart`.
- Modify: `test/widget_test.dart:342` (o teste de `AppColors.fromPlayerColor` passa a usar `AppPalette.dark.playerFill`).
- Test: `test/theme_guard_test.dart`, `test/screens_both_themes_test.dart`

**Interfaces:**
- Consumes: `context.palette`, `palette.playerFill/playerInk/onPlayerFill` (Tarefa 1); `buildAppTheme` (Tarefa 2).
- Regra de troca:
  - `AppColors.<nome>` → `context.palette.<nome>` (ou uma variável local `final palette = context.palette;` no `build`). `const` que deixarem de compilar perdem o `const`.
  - `AppColors.fromPlayerColor(c)` → `palette.playerFill(c)` quando é **preenchimento** (fundo de avatar, chip, cartão, barra); → `palette.playerInk(c)` quando é **texto, ícone ou borda fina** sobre fundo da paleta.
  - `AppColors.foregroundFor(c)` → `palette.onPlayerFill(c)`.
  - `Colors.white*` usado como texto/ícone sobre fundo da paleta → `palette.textPrimary`/`textSecondary`. Sobre preenchimento de personagem ou de `accent` pode ficar, com comentário `// tema: sobre preenchimento` na mesma linha.
  - Animações (Rive/Lottie/ilustração) ficam como estão. Se alguma ficar ilegível no claro, ganha um fundo `surfaceLight` arredondado.

- [ ] **Step 1: Write the failing tests**
  `test/theme_guard_test.dart`:
  - `'AppColors só aparece dentro de lib/core/theme'`: varre `lib/**/*.dart` (via `dart:io`) e falha listando arquivo:linha de cada `AppColors.` fora de `lib/core/theme/`.
  - `'sem Color(0x nem Colors.white fixos nas telas'`: em `lib/features/` e `lib/core/widgets/`, falha em `Color(0x` ou `Colors.white`/`Colors.black`/`Colors.grey`, exceto em linhas com o comentário `// tema:`.
  `test/screens_both_themes_test.dart`: para cada tema (`AppPalette.light` e `.dark` via `buildAppTheme`), monta as telas principais (login, configuração de perfil, painel, sala, partida em andamento, fim de partida com vitória, tela de acordar o servidor) do mesmo jeito que `test/widget_test.dart`/`test/server_wake_test.dart` já montam, e confere `tester.takeException()` nulo. Mais um caso: `'nick do jogador amarelo no painel claro usa a tinta escura'` → o `Text` do nick (ou o elemento que hoje usa `fromPlayerColor` como cor de texto) tem cor `Color(0xFF7A5600)` no claro.

- [ ] **Step 2: Rodar e ver falhar**
  Run: `flutter test test/theme_guard_test.dart test/screens_both_themes_test.dart`
  Expected: FAIL na guarda (lista os `AppColors.` atuais) e no caso do amarelo.

- [ ] **Step 3: Migrar arquivo por arquivo** pela regra de troca, rodando `flutter analyze` a cada arquivo.

- [ ] **Step 4: Rodar e ver passar**
  Run: `flutter test` e `flutter analyze`
  Expected: suíte verde; analyze só com os 6 infos antigos.

- [ ] **Step 5: Commit**
  ```bash
  git add <arquivos de lib/ alterados, um por um> test/widget_test.dart test/theme_guard_test.dart test/screens_both_themes_test.dart
  git commit -m "feat: telas usam a paleta do tema (claro e escuro)"
  ```

### Conferência visual (controlador, depois da Tarefa 3)

Tudo local: emuladores de Auth/Firestore (`--project demo-guess-the-number`), servidor de teste na 8090 (**nunca** a 8080) e app em `flutter run -d web-server --web-port 8095 --dart-define=USE_AUTH_EMULATOR=true --dart-define=SERVER_URL=http://localhost:8090`. Conta de teste criada só no emulador. Capturas de login, painel, sala e partida no claro e no escuro, salvas no scratchpad (fora do repositório). Texto ilegível vira correção com teste antes da revisão final.
