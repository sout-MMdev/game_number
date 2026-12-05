# Parte 5 — Sons, músicas e animações (desenho curto)

Data: 2026-12-04. Roteiro: parte 5 de 5 do Guess the number.

## Intenção

O jogo ganha música, efeitos sonoros e as animações que faltavam. O pedido do usuário (roteiro de 2026-12-03, reforçado em 2026-12-04: "lembra dos sons que te pedi, precisa colocar no app"):
- música no início;
- músicas de partida em rodízio;
- sons de botão e de início;
- som de vitória;
- Lottie de vitória e de carregamento.

O usuário pediu para seguir e publicar sem perguntas ("pode prosseguir e publicar e salvar no github"). As decisões marcadas como **call do Claude** podem ser corrigidas depois.

## Objetivos

1. **Música do menu**
   - Toca `cscprod-eternal-surge-275773.mp3` em laço fora da partida: tela inicial, login, perfil, painel e sala de espera.
2. **Músicas de partida em rodízio**
   - As faixas são `lnplusmusic-game-gaming-music-644130.mp3`, `sub_clair-game-music-628077.mp3` e `monume-retro-arcade-game-music-629809.mp3`.
   - Ao entrar numa partida (fase de escolher números ou em andamento), começa a próxima faixa do rodízio, em laço até o fim da partida.
   - Cada partida nova usa a faixa seguinte.
   - **Call do Claude:** a primeira faixa da sessão é sorteada, para não ouvir sempre a mesma.
   - Reconectar na mesma partida não troca a faixa.
3. **Fim de partida**
   - A música para.
   - Quem venceu ouve o som de vitória.
   - Quem perdeu ouve um som curto de fim (**call do Claude**: sem ele, o fim fica mudo de repente).
   - Ao voltar ao painel, a música do menu retoma.
4. **Efeitos**
   - O som de **clique** toca nos botões de ação principais: entrar, salvar perfil, jogar/criar/entrar em sala, pronto/iniciar, enviar palpite e usar carta.
   - O som de **início** toca quando a partida começa (passa para "em andamento").
5. **Origem dos efeitos (call do Claude)**
   - Nada é baixado da internet: os efeitos são **gerados por um script Dart do próprio projeto** (`tool/gerar_sons.dart`), em WAV curto, na pasta `src/audio/efeitos/`.
     - `clique.wav`
     - `inicio.wav`
     - `vitoria.wav`
     - `derrota.wav`
   - São originais, sem licença de terceiros, e vão para o repositório.
6. **Controles de som**
   - Um botão de som (`Icons.volume_up_rounded`, ou `volume_off_rounded` quando tudo está desligado) abre um menu com duas opções marcáveis, "Música" e "Efeitos".
   - Aparece na barra do painel, da sala e da partida.
   - As escolhas ficam salvas no aparelho (`rn_music_on`, `rn_sfx_on`, padrão ligado).
   - Desligar a música para na hora; religar retoma a faixa da cena atual.
7. **Navegador**
   - O navegador bloqueia som antes do primeiro toque. A música que não pôde tocar fica pendente e começa no primeiro toque em qualquer lugar do app.
   - Com a aba ou o app em segundo plano a música pausa, e volta ao retornar.
8. **Volume (call do Claude)**
   - música 0,35;
   - efeitos 0,8.
9. **Animações**
   - **Vitória:** o `Trophy.lottie` que o usuário baixou entra como `src/img/trophy.lottie`. Na tela de fim, quem venceu vê o troféu no lugar da moeda; o baú de "subiu de nível" continua como está.
   - **Carregamento (call do Claude):** o usuário não baixou Lottie de carregamento. A tela "Acordando o servidor…" troca o círculo de progresso pelo `spark-spinner.riv`, que já está no app.
     - Se ele baixar uma Lottie depois, a troca é de uma linha.
10. **Falha de áudio nunca quebra o jogo**
    - Arquivo ausente, formato não suportado ou bloqueio do navegador viram silêncio, sem exceção na tela.

## Arquivos de música e o repositório público (call do Claude)

- As 4 músicas ficam em `src/audio/musica/` **fora do git** (no `.gitignore`), com um `LEIA-ME.md` versionado dizendo quais arquivos colocar lá.
  - Motivos:
    1. O nome segue o padrão do Pixabay, cuja licença permite usar dentro do jogo mas não redistribuir os arquivos soltos, e o repositório é público.
    2. São ~16 MB de binário.
  - O site publicado leva as músicas normalmente, porque o build é feito no PC, onde os arquivos existem.
  - Num clone sem as músicas, o jogo roda em silêncio (objetivo 10).
- Os efeitos gerados (pequenos e originais) e o `trophy.lottie` vão para o repositório, como o `game_asset.lottie` já foi.

## Arquitetura (call do Claude)

- **Pacote `audioplayers`** (suporta web e Android; toca vários sons ao mesmo tempo e em laço).
- **Camadas:**
  - `lib/core/audio/audio_backend.dart`: interface mínima (tocar música em laço, parar, pausar/retomar, tocar efeito, volume).
  - `audioplayers_backend.dart`: implementação real.
  - Os testes usam um backend falso.
- **`AudioService`:** guarda as preferências e a música pendente (desbloqueio no primeiro toque) e expõe:
  - `playMenuMusic()`
  - `playMatchMusic(matchId)` (rodízio)
  - `stopMusic()`
  - `playSfx(Sfx)`
  - `setMusicOn` / `setSfxOn`
  - `unlock()`
  - `pauseForBackground` / `resumeFromBackground`
- **Diretor de música:** escuta o `GameController` e traduz o estado em cena: menu, partida(matchId), fim(matchId, venceu?). Chama o `AudioService` só quando a cena muda. As telas só tocam o clique.
- `main.dart` cria o serviço real; `GuessTheNumberApp` recebe o serviço opcional (padrão silencioso), para os testes atuais seguirem como estão.

## Fora do escopo

- músicas novas além das 4;
- controle de volume fino (slider);
- vozes e personagens (descartados pelo usuário em 2026-12-03);
- mudanças no servidor.

## Anti-objetivos

- som que toca duas vezes ou música que reinicia a cada notificação do controlador;
- música tocando com a aba escondida;
- erro na tela por causa de áudio;
- som saindo depois de o jogador desligar.

## Testes

- **Unidade (backend falso):**
  - menu → partida → fim → menu chama as faixas certas;
  - rodízio avança por partida e não troca ao reconectar na mesma;
  - vitória e derrota;
  - preferências desligadas não tocam e ficam salvas;
  - música pendente toca no `unlock`;
  - segundo plano pausa e retoma;
  - falha do backend não escapa.
- **Widget:**
  - menu de som no painel com "Música" e "Efeitos";
  - clique toca no botão de ação;
  - troféu aparece para quem venceu;
  - a tela de acordar usa o spinner.
- **Script:** `dart run tool/gerar_sons.dart` gera os 4 WAV válidos (cabeçalho RIFF/WAVE, 16 bits, mono), conferido em teste.
- **Suítes:** `flutter test` verde e `flutter analyze` sem avisos novos.

## Publicação

Junto com a parte 4, com o OK já dado pelo usuário:
1. merge local na `main`, `push`;
2. `flutter build web --release --dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com`, com as músicas presentes;
3. `firebase deploy --only hosting:guess-the-number`.
