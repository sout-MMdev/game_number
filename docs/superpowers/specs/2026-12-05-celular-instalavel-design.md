# Guess the number no celular (site instalável) — desenho curto

Data: 2026-12-05. Depois das 5 partes do roteiro.

## Intenção

O jogo vai ser jogado no celular, em iPhone e Android. O usuário escolheu o **site instalável**: uma versão só, de graça, que a pessoa abre pelo link e adiciona à tela inicial, com ícone do jogo e tela cheia. Apps nas lojas ficam fora: o iOS exige Mac e a conta paga da Apple.

Aprovado pelo usuário em 2026-12-05 ("aprovado, pode seguir e publicar, eu testo no iPhone"). Ele pediu um ícone legal para a tela inicial. Itens marcados como **call do Claude** podem ser corrigidos depois.

## Objetivos

1. **Ícone e cara de app**
   - Ícone próprio e original, gerado por um script do projeto com a fonte do título (Lilita One, OFL). Substitui o logo do Flutter em:
     - `web/icons/Icon-192.png`, `Icon-512.png`, `Icon-maskable-192.png`, `Icon-maskable-512.png`;
     - `web/icons/apple-touch-icon.png` (180×180);
     - `web/favicon.png`.
   - **Desenho (call do Claude):**
     - fundo escuro do jogo (`#0F1322`) até a borda, com um brilho suave azul (`#4CC9F0`) atrás;
     - no centro, uma moeda dourada (`#FFC857`, com borda mais escura) com um "?" grande na fonte do título;
     - na versão maskable, a moeda cabe no círculo seguro (80% do lado).
     - Todos são quadrados opacos (o iPhone arredonda os cantos sozinho).
   - O `manifest.json` usa `background_color` e `theme_color` `#0F1322` no lugar do azul do Flutter.
   - O `index.html` ganha:
     - a marcação de tela cheia também para iPhones antigos;
     - o ícone da Apple de 180;
     - a cor da barra por tema (claro `#F2F4FA`, escuro `#0F1322`);
     - o fundo da página nessa mesma cor, para não piscar branco ao abrir.
2. **Dica de instalação (call do Claude)**
   - Aparece na tela inicial **só** no navegador do celular, quando o jogo ainda não está instalado e a pessoa não fechou a dica antes.
   - **Android:** botão "Instalar o jogo", que abre a instalação do Chrome. Só aparece se o Chrome ofereceu a instalação.
   - **iPhone:** texto "Para instalar: toque em Compartilhar e depois em Adicionar à Tela de Início".
   - Botão de fechar; fechada, não volta (`rn_install_hint_dismissed` no aparelho).
3. **Login com Google no celular**
   - No site publicado (`guess-the-number.web.app`), o `authDomain` do Firebase passa a ser o próprio endereço do site. É a opção 1 da página "redirect best practices" do Firebase, para sites `*.web.app`.
     - Exige autorizar `https://guess-the-number.web.app/__/auth/handler` no cliente OAuth do Google Cloud. O usuário autorizou; é feito pelo Chrome na publicação.
   - No celular, o login com Google **vai para a página do Google e volta** (`signInWithRedirect`), como o Firebase recomenda para celular. No computador continua a janela (`signInWithPopup`).
   - Na volta, o app termina o login antes de abrir a primeira tela. Se der erro, a mensagem aparece na tela de login.
4. **Sons no iPhone**
   - Na web, o `audioplayers` cria um elemento de áudio e um contexto de áudio novos por som e por troca de faixa. O Safari só libera os que nascem de um toque, então a música da partida e os sons de início e fim (que vêm do servidor) podem ficar mudos no iPhone.
   - Só na web, um motor próprio:
     - **um** contexto de áudio, criado e retomado **no próprio toque** (sem espera no meio);
     - efeitos carregados na memória e tocados por esse contexto;
     - a música com **um único** elemento de áudio, reaproveitado em todas as faixas e ligado ao contexto para o volume funcionar.
   - Cada toque na tela retoma o contexto (o iPhone o interrompe ao ir para segundo plano ou numa ligação).
   - Se mesmo assim a faixa for recusada, ela fica pendente e começa no próximo toque (comportamento que já existe).
   - **Call do Claude:** sessão de áudio "ambient" quando o Safari oferece. Com o iPhone no silencioso o jogo fica mudo, como os jogos instalados, e não corta a música de outro app.
   - Fora da web (Android/iOS nativos), segue o `audioplayers`.
5. **Conferência:** testes automáticos, simulação de celular no Chromium (toque, tela estreita, manifest instalável) e, por último, o usuário no iPhone de verdade.

## Fora do escopo

- apps nas lojas;
- jogar sem internet (o jogo precisa do servidor);
- telas de abertura por modelo de iPhone (`apple-touch-startup-image`);
- leitor de tela ou teclado desbloqueando o som.

## Anti-objetivos

- dica de instalação no computador ou em quem já instalou;
- login que volta do Google e cai deslogado sem mensagem;
- som que some depois da primeira troca de faixa no iPhone;
- erro na tela por causa de áudio, ícone ou instalação;
- quebrar o login por e-mail, o login no computador ou o teste local (`localhost`, emulador).

## Abordagens consideradas

- **A — site instalável (escolhida pelo usuário).**
- **B — site + app Android (APK).**
- **C — apps nas duas lojas.** Precisa de Mac e da conta da Apple.

Motor de som:
- **próprio na web (escolhida):** controla quando o contexto nasce e reaproveita o elemento.
- **manter o `audioplayers` e "pré-tocar" os sons no primeiro toque:** não funciona, porque ele recria o elemento a cada troca de fonte.
- **tudo por buffers do Web Audio, inclusive a música:** descartado, porque cada faixa decodificada ocupa ~80 MB de memória no iPhone.

## Publicação

Com o OK do usuário:
1. ajustar o cliente OAuth no Google Cloud;
2. merge local na `main` e `push`;
3. `flutter build web --release --dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com`, com as músicas presentes;
4. `firebase deploy --only hosting:guess-the-number`;
5. o usuário testa no iPhone.
