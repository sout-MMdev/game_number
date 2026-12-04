# Novo nome "Guess the number" — Plano

> **For agentic workers:** executado inline (superpowers:executing-plans).

**Goal:** trocar o nome do jogo para "Guess the number" no app, no servidor e no GitHub, sem mudar comportamento.

**Architecture:** só renomeações; o teste de widget da tela inicial prova o nome visível; `flutter analyze/test` e `dart analyze/test` provam que os renomes internos não quebraram nada.

**Tech Stack:** Flutter 3.47 / Dart 3.13; gh CLI.

**Spec:** `docs/superpowers/specs/2026-12-03-nome-guess-the-number-design.md`

## Global Constraints
- Nome visível exato: `Guess the number`; na tela inicial: `GUESS THE NUMBER`.
- Pacote Dart do app: `guess_the_number`; do servidor: `guess_the_number_backend`.
- Identificador: `com.soutmmdev.guessthenumber` (iOS testes: `com.soutmmdev.guessthenumber.RunnerTests`).
- Nunca `git add -A`/`git add .` no frontend (`.idea/`, `*.iml` não são nossos).
- Sem push nem merge sem pedido do usuário.

## Review Focus
- Texto longo na tela inicial (16 letras, fonte 32) em celular estreito: não pode estourar a tela.
- `MainActivity.kt` no caminho do pacote novo, senão o app Android não abre.
- Nenhum `package:game_number`/`package:backend_game_number` sobrando.
- `localStorage`/`shared_preferences` continuam com as mesmas chaves (jogadores não perdem o perfil).

---

### Task 1: Nome visível no app
**Files:** `test/widget_test.dart`, `lib/features/home/home_splash_screen.dart`, `lib/main.dart`, `web/index.html`, `web/manifest.json`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist`, `windows/runner/main.cpp`, `windows/runner/Runner.rc`, `pubspec.yaml` (description)
- [ ] Teste: na tela inicial `find.text('GUESS THE NUMBER')` acha 1 widget e o `MaterialApp.title` é `'Guess the number'`; rodar → FAIL.
- [ ] Trocar os textos; classe raiz `GuessTheNumberApp`; rodar `flutter test` → PASS. Commit.

### Task 2: Identificadores internos do app
**Files:** `pubspec.yaml` (name), imports `package:game_number/` em `test/`, `android/app/build.gradle.kts`, `android/app/src/main/kotlin/.../MainActivity.kt` (mover para `com/soutmmdev/guessthenumber/`), `ios/Runner.xcodeproj/project.pbxproj`, `windows/CMakeLists.txt`
- [ ] Renomear; `flutter pub get`, `flutter analyze`, `flutter test` → PASS; `git grep` sem nome antigo fora de `docs/`. Commit.

### Task 3: Servidor
**Files:** `pubspec.yaml`, imports em `bin/` e `test/`, mensagem de início em `bin/server.dart`, prefixos de pasta temporária nos testes
- [ ] Renomear; `dart pub get`, `dart analyze`, `dart test` → PASS. Commit.

### Task 4: READMEs
- [ ] App e servidor com o nome novo, a estrutura `game_number_random/frontend` + `backend` e os links dos repositórios. Commit.

### Task 5: GitHub
- [ ] `gh repo rename guess_the_number -R sout-MMdev/game_number`; atualizar `origin` local; conferir com `gh repo view`.
