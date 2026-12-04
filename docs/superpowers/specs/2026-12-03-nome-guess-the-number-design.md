# Novo nome do jogo: "Guess the number"

**Data:** 2026-12-03 · **Status:** aprovado pelo usuário ("Pode prosseguir pela parte 1")

## Intenção
O jogo passa a se chamar **"Guess the number"**. O nome antigo aparece de três jeitos ("Random
Number", "Game Number", "game_number"); tudo passa a usar o nome novo. É a parte 1 do roteiro
(depois vêm login no Firebase, colocar online, tema e sons), e vem primeiro porque o Firebase
registra o app pelo identificador.

## Abordagens
1. **Trocar o nome visível e os identificadores internos agora** (escolhida): o identificador
   `com.example.*` não é aceito pelas lojas, e trocá-lo depois de registrar no Firebase obriga a
   registrar de novo.
2. Só o nome visível: mais rápido, mas deixa o retrabalho para a parte 2.

## O que muda
- **Nome visível** "Guess the number" (na tela inicial, em maiúsculas: "GUESS THE NUMBER"):
  título do app, aba do navegador, manifesto web, rótulo Android, nome no iPhone, janela do
  Windows, READMEs.
- **Nome interno do app:** pacote Dart `game_number` → `guess_the_number`; classe raiz
  `RandomNumberApp` → `GuessTheNumberApp`.
- **Identificador:** `com.example.game_number` / `com.example.gameNumber` →
  `com.soutmmdev.guessthenumber` (Android, iOS; testes iOS `.RunnerTests`); executável Windows
  `guess_the_number`.
- **Servidor:** pacote `backend_game_number` → `guess_the_number_backend`, textos visíveis
  (mensagem ao iniciar, README).
- **GitHub:** repositório `sout-MMdev/game_number` → `sout-MMdev/guess_the_number` (o GitHub
  redireciona o link antigo); o servidor já está em `sout-MMdev/guess_the_number_backend`.

## Fica como está
- Pastas do PC (`game_number_random/frontend` e `backend`).
- Documentos antigos em `docs/superpowers/` (registro histórico).
- Arquivos da IDE não versionados (`.idea/`, `*.iml`).

## Anti-objetivo
- Quebrar o jogo: comportamento, protocolo e dados salvos (`players.json`, `localStorage`) não
  mudam.
