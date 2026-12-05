# Celular (site instalável) — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deixar o site do Guess the number pronto para ser instalado e jogado no iPhone e no Android: ícone próprio, dica de instalação, login com Google que funciona no celular e som que toca no Safari.

**Architecture:**
- O que depende do navegador fica atrás de importações condicionais (`dart.library.js_interop`). Assim os testes (VM) usam versões simples.
  - `Navegador` responde "é celular? iPhone? instalado? posso pedir instalação?".
  - No áudio, a web ganha um `WebAudioBackend` com uma `PortaDeAudio` fina sobre o Web Audio. A lógica fica testável com uma porta falsa.
- O login escolhe redirecionamento no celular e janela no computador. O `authDomain` vira o próprio site quando o app roda em `guess-the-number.web.app`.

**Tech Stack:** Flutter 3.47 (web), `package:web` + `dart:js_interop` + `dart:ui_web`, firebase_auth 7, audioplayers 6.8 (só fora da web).

**Spec:** `docs/superpowers/specs/2026-12-05-celular-instalavel-design.md`

## Global Constraints

- **Português (pt-BR)**
  - Textos de tela, comentários e mensagens de commit em português.
  - Commits terminam com a linha `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Git**
  - Nunca `git add -A` nem `git add .`: adicionar arquivos pelo nome.
  - Nunca adicionar `.idea/`, `*.iml`, `firebase.json`, `lib/firebase_options.dart` (locais, fora do git) nem `src/audio/musica/*.mp3`.
  - Nunca ler nem imprimir `lib/firebase_options.dart` inteiro (tem a chave web e o id do projeto). Use só `FirebaseOptions` por código.
- **Cores e tema**
  - Cores pela paleta (`context.palette.<nome>`).
  - Em `lib/features/` e `lib/core/widgets/`, nada de `Color(0x`, `Colors.white|black|grey` sem `// tema:` na linha (há teste de guarda).
  - `AppColors.` só dentro de `lib/core/theme/`.
- **Testes e análise**
  - `flutter test` todo verde.
  - `flutter analyze` sem avisos novos (hoje há 5 infos antigos: 4 `prefer_initializing_formals` em `game_controller.dart` e 1 `unnecessary_overrides` em `test/widget_test.dart`).
- **Dependências:** a única nova permitida é `web` (direta, `^1.1.0`; já vem por dependência transitiva).
- **Endereços**
  - Site: `guess-the-number.web.app`.
  - Servidor: `https://guess-the-number-server-ba0m.onrender.com`.
  - Nunca `guess-the-number-server.onrender.com` (sem sufixo), que é de outra pessoa.
- **Paleta:** escuro `background` `#0F1322`, `accent` `#4CC9F0`, `gold` `#FFC857`; claro `background` `#F2F4FA`.

## Review Focus

1. **Primeiro toque no iPhone:** `AudioService.unlock()` precisa chamar `desbloquear()` do backend antes de qualquer `await`. Na porta web, nenhum `await` pode vir antes de `ctx.resume()` e de `elemento.play()`, ou o Safari não conta como toque.
2. **Elemento de música único:** trocar de faixa reaproveita o mesmo `HTMLAudioElement` (só troca `src`). Recriar o elemento perde a liberação do Safari.
3. **Volta do Google:** `getRedirectResult()` termina dentro de `FirebaseAuthService.init()`, antes de `controller.initialize()`. Um erro na volta aparece como `errorMessage` na tela de login, em vez de sumir.
4. **Dica de instalação:** nunca aparece no computador, nem já instalado, nem depois de fechada. No Android só aparece com a instalação oferecida pelo Chrome.
5. **Falha silenciosa:** efeito que não carrega, contexto ausente ou instalação recusada viram silêncio ou nada, nunca exceção na tela.

---

### Task 1: Ícone e cara de app (PWA)

**Files:**
- Create: `tool/icone/gerar_icones_test.dart` (gerador; roda com `flutter test tool/icone/gerar_icones_test.dart`)
- Create/overwrite (geradas e versionadas):
  - `web/icons/Icon-192.png`, `web/icons/Icon-512.png`
  - `web/icons/Icon-maskable-192.png`, `web/icons/Icon-maskable-512.png`
  - `web/icons/apple-touch-icon.png`
  - `web/favicon.png`
- Modify: `web/manifest.json`, `web/index.html`
- Test: `test/pwa_web_test.dart`

**Interfaces:**
- Produces: `window.gtnInstallPrompt` no `index.html`, guardando o evento `beforeinstallprompt` ou `null`. A Task 2 lê esse valor.

- [ ] **Step 1: Escrever o teste que falha** em `test/pwa_web_test.dart`.
  - **Tamanhos:** ler o IHDR de cada PNG (bytes 16–23, largura e altura em big-endian):
    - `Icon-192` 192×192, `Icon-512` 512×512;
    - `Icon-maskable-192` 192×192, `Icon-maskable-512` 512×512;
    - `apple-touch-icon` 180×180;
    - `favicon` 32×32.
  - **Cantos:** decodificar cada ícone com `ui.instantiateImageCodec` e `toByteData(format: rawRgba)`. O pixel (1,1) tem alpha 255 e RGB a no máximo 8 de `(0x0F, 0x13, 0x22)`. Isso prova que o ícone é opaco e não é mais o do Flutter.
  - **`manifest.json`:**
    - `background_color` e `theme_color` == `#0F1322`;
    - `display` == `standalone`, `name` == `Guess the number`;
    - os 4 ícones listados.
  - **`index.html`** contém:
    - `name="apple-mobile-web-app-capable" content="yes"`;
    - `rel="apple-touch-icon" href="icons/apple-touch-icon.png"`;
    - dois `name="theme-color"`, um com `#F2F4FA` (`prefers-color-scheme: light`) e outro com `#0F1322` (`dark`);
    - `beforeinstallprompt`, `appinstalled` e `gtnInstallPrompt`.

- [ ] **Step 2: Rodar e ver falhar:** `flutter test test/pwa_web_test.dart`. Expected: FAIL (tamanhos e cantos do ícone do Flutter, manifest azul).

- [ ] **Step 3: Escrever o gerador** `tool/icone/gerar_icones_test.dart`.
  - **Fonte:** carregar `src/fonts/LilitaOne-Regular.ttf` com `FontLoader('LilitaOne')` (bytes por `dart:io`).
  - **Desenho:** com `PictureRecorder`/`Canvas`, desenhar em tamanho S e gravar PNG com `toImage(S, S)` e `toByteData(format: png)`.
    - **fundo:** `#0F1322` em todo o quadrado, opaco;
    - **brilho:** gradiente radial no centro (0,5S; 0,45S), raio 0,5S, de `#4CC9F0` com alpha 0,35 até transparente;
    - **moeda:**
      - círculo no centro, raio r = 0,36S (normal) ou 0,30S (maskable);
      - preenchimento radial de `#FFE29A` (alto) para `#FFC857` e `#E0A030` (borda);
      - aro `#B07A12` com traço 0,035S;
      - anel interno `#B07A12` com alpha 0,6, traço 0,012S, no raio 0,82r;
    - **"?":** em LilitaOne, tamanho 1,25r, cor `#0F1322`, centralizado medindo o `Paragraph`;
    - **brilho na moeda:** estrela de 4 pontas branca (alpha 0,9) em (0,70S; 0,28S), tamanho 0,06S. Só na versão normal.
  - **Arquivos gerados:**
    - normal: 192, 512, 180 (`apple-touch-icon`) e 32 (`favicon`);
    - maskable: 192, 512.
  - Ajustes finos de proporção são livres, desde que as cores e o layout fiquem.

- [ ] **Step 4: Gerar:** `flutter test tool/icone/gerar_icones_test.dart`. Expected: PASS e os 6 PNG reescritos. Abrir `web/icons/Icon-512.png` e conferir o visual.

- [ ] **Step 5: Atualizar `manifest.json`**
  - Cores `#0F1322`, mais `"id": "/"`.
  - O resto fica.

- [ ] **Step 6: Atualizar `index.html`**
  - Metas do Step 1, mantendo as que já existem.
  - Estilo `html, body { background: #0F1322 }` e `@media (prefers-color-scheme: light) { html, body { background: #F2F4FA } }`.
  - O script, antes de `flutter_bootstrap.js`:

```html
<script>
  window.gtnInstallPrompt = null;
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    window.gtnInstallPrompt = e;
  });
  window.addEventListener('appinstalled', function () {
    window.gtnInstallPrompt = null;
  });
</script>
```

- [ ] **Step 7: Rodar:** `flutter test test/pwa_web_test.dart`. Expected: PASS. Em seguida, `flutter test`, todo verde.

- [ ] **Step 8: Commit**

```bash
git add tool/icone/gerar_icones_test.dart web/icons/Icon-192.png web/icons/Icon-512.png web/icons/Icon-maskable-192.png web/icons/Icon-maskable-512.png web/icons/apple-touch-icon.png web/favicon.png web/manifest.json web/index.html test/pwa_web_test.dart
git commit -m "feat(web): ícone próprio do jogo, cores de app e captura da instalação"
```

---

### Task 2: Navegador e login com Google no celular

**Files:**
- Create:
  - `lib/core/platform/navegador.dart` (interface, `NavegadorFixo` e o export condicional de `navegadorDoSistema()`)
  - `lib/core/platform/navegador_stub.dart`
  - `lib/core/platform/navegador_web.dart`
  - `lib/core/auth/auth_domain.dart`
- Modify:
  - `pubspec.yaml` (`web: ^1.1.0`)
  - `lib/core/auth/auth_service.dart`
  - `lib/core/auth/firebase_auth_service.dart`
  - `lib/core/state/game_controller.dart`
  - `lib/main.dart`
  - `test/support/fake_auth_service.dart`
- Test:
  - `test/auth_domain_test.dart`
  - `test/firebase_auth_service_test.dart`
  - `test/navegador_test.dart`
  - um caso novo de controlador no arquivo de testes de login que já existe (o que testa `signInWithGoogle`/`errorMessage`)

**Interfaces:**
- Produces:
  - `abstract class Navegador`, com:
    - `bool get celular`, `bool get iPhone`, `bool get android`;
    - `bool get instalado`;
    - `String get host`;
    - `bool get podePedirInstalacao`;
    - `Future<bool> pedirInstalacao()`.
  - `class NavegadorFixo implements Navegador`:
    - `const` com parâmetros nomeados opcionais, padrão tudo `false` e `host: ''`;
    - `aceitarInstalacao` (bool, padrão `false`) é o que `pedirInstalacao()` devolve;
    - `int pedidosDeInstalacao` conta as chamadas (não-const: use campo mutável e construtor não-const se precisar).
  - `Navegador navegadorDoSistema()`: na web lê o navegador; na VM devolve `NavegadorFixo()`.
  - `const String siteHost = 'guess-the-number.web.app'`.
  - `FirebaseOptions opcoesParaOSite(FirebaseOptions base, {required String host})`.
  - `AuthService.takeRedirectError()` devolve `String?` e limpa.
  - `FirebaseAuthService({FirebaseAuth? auth, bool usarRedirecionamento = false, bool web = kIsWeb})`.

- [ ] **Step 1: Escrever os testes que falham**
  - `auth_domain_test`:
    - host `guess-the-number.web.app`: `authDomain` == `guess-the-number.web.app` e `apiKey`, `appId`, `projectId`, `messagingSenderId` iguais aos da base (use opções falsas no teste);
    - hosts `localhost`, `x.firebaseapp.com` e `''`: `authDomain` igual ao da base.
  - `firebase_auth_service_test`:
    - dublê: `class _AuthFalso implements FirebaseAuth` com `noSuchMethod` e registro de chamadas;
    - `usarRedirecionamento: true, web: true`: `signInWithGoogle` chama `signInWithRedirect` e não `signInWithPopup`;
    - `false`: chama `signInWithPopup`;
    - `web: false`: lança `AuthFailure`;
    - `init()` com `getRedirectResult` lançando `FirebaseAuthException(code: 'account-exists-with-different-credential')`: `takeRedirectError()` devolve `authErrorMessage('account-exists-with-different-credential')` na 1ª chamada e `null` na 2ª;
    - `init()` com `getRedirectResult` ok: `takeRedirectError()` == `null`;
    - com `web: false`, `init()` não chama `getRedirectResult`.
  - Controlador: `FakeAuthService()..redirectError = 'Erro X'`. Depois de `initialize()`, `controller.errorMessage == 'Erro X'`.
  - `navegador_test`: `NavegadorFixo()` tem tudo `false`, host `''` e `pedirInstalacao()` devolve `false`.

- [ ] **Step 2: Rodar e ver falhar:** `flutter test test/auth_domain_test.dart test/firebase_auth_service_test.dart test/navegador_test.dart`. Expected: FAIL (arquivos e símbolos não existem).

- [ ] **Step 3: Implementar**
  - **`opcoesParaOSite`:** usa `base.copyWith(authDomain: siteHost)` se existir na versão instalada; senão constrói `FirebaseOptions` copiando os campos. Só quando `host == siteHost`.
  - **`NavegadorWeb`** (`package:web`):
    - `iPhone`: `navigator.userAgent` casa com `iPhone|iPad|iPod`, ou contém `Macintosh` e `navigator.maxTouchPoints > 1`;
    - `android`: contém `Android`;
    - `celular` = `iPhone || android`;
    - `instalado`: `matchMedia('(display-mode: standalone)').matches`, ou `navigator.standalone == true` lido por `js_interop`;
    - `host` = `window.location.hostname`;
    - `podePedirInstalacao`: `window.gtnInstallPrompt != null`;
    - `pedirInstalacao`: chama `prompt()`, aguarda `userChoice` e devolve `outcome == 'accepted'`. Zera `gtnInstallPrompt`. Qualquer erro vira `false`.
  - **`FirebaseAuthService`:**
    - redirecionamento ou janela conforme o flag;
    - em `init()`, se `web`, `await _auth.getRedirectResult()`. Uma `FirebaseAuthException` guarda `authErrorMessage(e.code)` e outros erros são ignorados.
  - **`GameController.initialize()`:** logo após `await _auth.ready()`, lê `_auth.takeRedirectError()`; se não for nulo, vai para `_errorMessage`.
  - **`main.dart`:**
    - cria `final navegador = navegadorDoSistema();`;
    - opções = emulador ? `emulatorFirebaseOptions` : `opcoesParaOSite(DefaultFirebaseOptions.currentPlatform, host: navegador.host)`;
    - `FirebaseAuthService(usarRedirecionamento: kIsWeb && navegador.celular)`.

- [ ] **Step 4: Rodar:** os 3 arquivos do Step 2 e o teste de controlador. Expected: PASS. Em seguida, `flutter test` e `flutter analyze` (sem avisos novos).

- [ ] **Step 5: Commit**, com os arquivos pelo nome: `feat(login): Google por redirecionamento no celular e authDomain do próprio site`.

---

### Task 3: Dica de instalação na tela inicial

**Files:**
- Create: `lib/features/home/install_hint.dart`
- Modify:
  - `lib/core/storage/local_storage.dart`
  - `lib/core/state/game_controller.dart`
  - `lib/features/home/home_splash_screen.dart`
  - `lib/app.dart`
  - `lib/main.dart`
- Test: `test/install_hint_test.dart`

**Interfaces:**
- Consumes: `Navegador`, `NavegadorFixo` e `navegadorDoSistema()` da Task 2.
- Produces:
  - `LocalStorage`: `bool get installHintDismissed` (chave `rn_install_hint_dismissed`, padrão `false`) e `Future<void> setInstallHintDismissed(bool)`.
  - `GameController`: `bool get installHintDismissed` e `Future<void> dismissInstallHint()`.
  - `bool deveMostrarDica(Navegador n, {required bool dispensada})`.
  - `InstallHint({required Navegador navegador, required bool dispensada, required Future<void> Function() aoFechar})`.
  - `GuessTheNumberApp({..., Navegador? navegador})`, com padrão `const NavegadorFixo()`.
  - `HomeSplashScreen(..., navegador:)`.

- [ ] **Step 1: Escrever os testes que falham** (`test/install_hint_test.dart`)
  - **Tabela de `deveMostrarDica`:**

    | situação | resultado |
    |---|---|
    | computador (`celular: false`) | false |
    | iPhone instalado | false |
    | iPhone dispensada | false |
    | iPhone | true |
    | Android com `podePedirInstalacao` | true |
    | Android sem | false |

  - **Widgets:**
    - iPhone: mostra `Key('install-hint')` com texto contendo `Adicionar à Tela de Início`, sem `Key('install-hint-button')`;
    - Android com instalação: mostra o botão "Instalar o jogo". O toque chama `pedirInstalacao` uma vez, e com `aceitarInstalacao: true` a dica some;
    - `Key('install-hint-close')`: chama `aoFechar` e a dica some;
    - `GameController.dismissInstallHint()` grava `rn_install_hint_dismissed = true`.
  - **Tela inicial:** monta em 360×740 com `NavegadorFixo(celular: true, iPhone: true)` nos dois temas, sem overflow, com a dica visível.

- [ ] **Step 2: Rodar e ver falhar:** `flutter test test/install_hint_test.dart`. Expected: FAIL.

- [ ] **Step 3: Implementar**
  - `deveMostrarDica` = `celular && !instalado && !dispensada && (iPhone || (android && podePedirInstalacao))`.
  - **`InstallHint`** (Stateful, esconde-se ao fechar ou ao aceitar):
    - caixa arredondada (raio 16) com `palette.surface`;
    - ícone `Icons.install_mobile_rounded` em `palette.accent`;
    - textos:
      - Android: `Instale o jogo para abrir pela tela inicial.`, com `FilledButton.tonal` `Instalar o jogo`;
      - iPhone: `Para instalar: toque em Compartilhar e depois em "Adicionar à Tela de Início".`;
    - `IconButton(Icons.close_rounded, tooltip: 'Fechar')`.
  - **Posição:** na `HomeSplashScreen`, logo abaixo do botão "ENTRAR NO JOGO".
  - **Ligação:**
    - `GuessTheNumberApp` passa o `navegador` ao `_RootNavigator`, que o passa à `HomeSplashScreen`;
    - `main.dart` passa o mesmo `navegador` criado na Task 2.

- [ ] **Step 4: Rodar:** `flutter test test/install_hint_test.dart`. Expected: PASS. Em seguida, `flutter test` (inclui a guarda de tema) e `flutter analyze`.

- [ ] **Step 5: Commit**, com os arquivos pelo nome: `feat(inicio): dica de instalação no celular (Android e iPhone)`.

---

### Task 4: Motor de som próprio na web (iPhone)

**Files:**
- Create:
  - `lib/core/audio/porta_de_audio.dart`
  - `lib/core/audio/web_audio_backend.dart`
  - `lib/core/audio/porta_de_audio_web.dart`
  - `lib/core/audio/criar_backend.dart` (export condicional)
  - `lib/core/audio/criar_backend_stub.dart`
  - `lib/core/audio/criar_backend_web.dart`
- Modify:
  - `lib/core/audio/audio_backend.dart`
  - `lib/core/audio/audioplayers_backend.dart`
  - `lib/core/audio/audio_service.dart`
  - `lib/main.dart`
  - `test/support/fake_audio_backend.dart`
- Test: `test/web_audio_backend_test.dart` e um caso novo em `test/audio_service_test.dart`

**Interfaces:**
- Produces:
  - `AudioBackend.desbloquear()` (síncrono, `void`). `SilentAudioBackend` e `AudioplayersBackend` não fazem nada; o fake registra `'desbloquear'` em `calls`.
  - `abstract class PortaDeAudio`, com:
    - `void destravar()`, `bool get destravada`;
    - `Future<void> tocarMusica(String url, {required double volume})`;
    - `void pausarMusica()`, `Future<void> retomarMusica()`, `void pararMusica()`;
    - `Future<Object> carregarEfeito(String url)`, `void tocarEfeito(Object efeito, {required double volume})`;
    - `String urlDoAsset(String asset)`.
  - `WebAudioBackend(PortaDeAudio porta, {List<String> efeitos = const []})`.
  - `AudioBackend criarBackendDeAudio()`: na web, `WebAudioBackend(PortaDeAudioWeb(), efeitos: Sfx.values.map(AudioService.sfxAsset).toList())`; fora dela, `AudioplayersBackend()`.

- [ ] **Step 1: Escrever os testes que falham**
  - `web_audio_backend_test` com uma `_PortaFalsa`:
    - `desbloquear()` chama `destravar` toda vez. Na 1ª, carrega cada efeito da lista uma vez (2 desbloqueios → `carregarEfeito` chamado `efeitos.length` vezes, com `urlDoAsset(asset)`);
    - `playSfx` com a porta não destravada não toca nem carrega;
    - `playSfx('a.wav', volume: 0.8)` depois de destravar chama `tocarEfeito(<objeto carregado>, volume: 0.8)`;
    - `carregarEfeito` que falha: `playSfx` termina sem lançar, e o próximo `playSfx` tenta carregar de novo;
    - `playLoop('m.mp3', volume: 0.35)` chama `tocarMusica(urlDoAsset('m.mp3'), volume: 0.35)`, e o erro de `tocarMusica` chega a quem chamou;
    - `stopMusic`, `pauseMusic` e `resumeMusic` repassam para `pararMusica`, `pausarMusica` e `retomarMusica`.
  - `audio_service_test`, caso novo:
    - com `exigeToqueInicial: true`, chamar `service.unlock()` **sem await**. Logo em seguida, `fake.calls` já contém `'desbloquear'`;
    - um 2º `unlock()` registra o 2º `'desbloquear'`.

- [ ] **Step 2: Rodar e ver falhar:** `flutter test test/web_audio_backend_test.dart test/audio_service_test.dart`. Expected: FAIL.

- [ ] **Step 3: Implementar**
  - **`AudioService.unlock()`:** a primeira instrução chama `_motor.desbloquear()` dentro de `try/catch`, antes de qualquer `await`, em toda chamada.
  - **`WebAudioBackend`:**
    - cache `Map<String, Future<Object>>` de efeitos; falha remove a entrada;
    - `playSfx` engole erros;
    - `playLoop` deixa o erro subir (o `AudioService` já trata: a faixa fica pendente para o próximo toque).
  - **`PortaDeAudioWeb`** (`package:web`, `dart:js_interop`, `dart:ui_web`):
    - **`destravar()`**, tudo síncrono:
      - se existir `navigator.audioSession`, `type = 'ambient'` (em `try`);
      - `_ctx ??= AudioContext()`;
      - se `state != 'running'`, `_ctx.resume()` sem `await` (rejeição ignorada);
      - toca um buffer mudo de 1 amostra (`createBuffer(1, 1, 22050)` → `destination` → `start()`).
    - **`destravada`:** `_ctx != null`.
    - **`tocarMusica`:**
      - cria **uma vez** o `HTMLAudioElement` (`crossOrigin = 'anonymous'`, `preload = 'auto'`, `loop = true`);
      - liga-o **uma vez** por `createMediaElementSource` → `GainNode` → `destination` (se não houver contexto, cria);
      - ajusta `gain.value = volume`;
      - se a URL mudou, troca `src` e zera `currentTime`;
      - chama `_ctx.resume()` (sem `await`) e **logo** `el.play()`, e só então aguarda a promessa do `play()`. Uma rejeição lança.
    - **Controles:** `pausarMusica` faz `pause()`. `pararMusica` faz `pause()` e `currentTime = 0`, mantendo o elemento e o `src`. `retomarMusica` faz `resume()` sem `await` e depois aguarda `play()`.
    - **`carregarEfeito`:** `fetch` → `arrayBuffer` → `decodeAudioData` (forma com promessa).
    - **`tocarEfeito`:** `createBufferSource` + `GainNode` com o volume → `destination` → `start()`.
    - **`urlDoAsset(asset)`:** `ui_web.assetManager.getAssetUrl(asset)`.
  - **`criar_backend.dart`:** `export 'criar_backend_stub.dart' if (dart.library.js_interop) 'criar_backend_web.dart';`.
  - **`main.dart`:** usa `criarBackendDeAudio()` no lugar de `AudioplayersBackend()`.

- [ ] **Step 4: Rodar:** `flutter test test/web_audio_backend_test.dart test/audio_service_test.dart`. Expected: PASS. Em seguida, `flutter test`, `flutter analyze` e `flutter build web --release --dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com --output build/web-check`. O build compila a porta web. Apagar `build/web-check` depois.

- [ ] **Step 5: Commit**, com os arquivos pelo nome: `feat(audio): motor de som próprio na web, liberado no toque (iPhone)`.
