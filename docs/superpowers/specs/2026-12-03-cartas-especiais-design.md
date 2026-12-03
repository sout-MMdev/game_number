# Cartas especiais na partida

**Data:** 2026-12-03 · **Status:** aprovado pelo usuário

## Intenção
Deixar as partidas **mais imprevisíveis** e dar **chance de virada**: quem está quase sendo
eliminado consegue se salvar, e quem está na frente pode ser atrapalhado. Durante a partida os
jogadores ganham cartas especiais aleatoriamente e as usam para mexer em turnos, palpites e
números secretos.

## Como o jogo funciona hoje (base)
- Cada jogador tem um número secreto entre 1 e a faixa da partida (100, 150, 200 ou 300),
  sorteado (`SecretMode.random`) ou escolhido (`SecretMode.chosen`).
- Na sua vez, você escolhe um adversário vivo e chuta um número. A dica "maior/menor" é privada
  de quem chutou; o acerto é público e elimina o alvo. Vence o último vivo.
- Multiplayer de 2 a 5 jogadores (sala com convites) ou Single Player contra o Bot.
- O servidor (`backend_game_number`) é a autoridade: `MatchEngine` aplica as regras e o
  `WsHandler` envia o estado (`match_state`) já filtrado para cada jogador
  (`toSanitizedJson(viewerId)`). Reconexão + `resync` reenviam esse estado.

## Objetivos
- 7 cartas especiais (abaixo), cada jogador com 3 espaços; todos começam com 1 Escudo.
- Cartas aparecem aleatoriamente, com chance maior para quem está em perigo.
- Na sua vez: usar **até 1 carta** e depois chutar normalmente.
- Opção **"Cartas especiais: Ligadas / Desligadas"** ao criar a partida, ligada por padrão.
- O Bot do Single Player também ganha e usa cartas.
- Tudo entregue de uma vez (escolha do usuário).

## Não-objetivos
- Coleção/loja de cartas entre partidas; mudar as regras de XP.
- Balanceamento além dos números iniciais deste documento (serão ajustados jogando).
- Animações elaboradas.

## Anti-objetivos (seria um fracasso mesmo funcionando)
- Com as cartas **desligadas**, a partida ficar diferente do jogo clássico de hoje.
- Algum jogador descobrir o que não deveria — cartas dos outros, números, resultado do
  Coringa de margem de outra pessoa — inclusive olhando os dados que chegam ao navegador.
  (Pistas pelo **tempo** de uma pausa são aceitas como parte do jogo — ver "Pausas e pistas".)
- A partida **travar** esperando a resposta de alguém (todo aviso que pede resposta tem prazo).
- O Bot "trapacear" usando informação que um jogador não teria (ex.: o número do humano).

## Abordagens consideradas
1. **Servidor decide tudo** (escolhida): o servidor sorteia, guarda as cartas, valida o uso e
   aplica os efeitos; o app só mostra e envia "usar carta". Mesmo modelo dos palpites hoje.
2. App decide as cartas: descartada — cada aparelho poderia mostrar algo diferente, daria para
   trapacear pelo navegador e a reconexão perderia o estado das cartas.

Entrega: **tudo de uma vez** (o usuário preferiu a duas etapas).

## Regras decididas

### Espaços e cartas iniciais
- Cada jogador tem **3 espaços**. Ao começar a fase de chutes (status `inProgress`), cada
  jogador recebe 1 🛡️ Escudo.
- Se os 3 espaços estão cheios, não ganha carta nova até usar uma. *(decisão do Claude)*

### Ganhar cartas
- No **começo de cada vez** de um jogador (inclusive uma vez que ele vai perder por estar
  congelado), se ele tem espaço livre: **25%** de chance de ganhar uma carta sorteada.
- A chance sobe para **60%** se, desde a vez anterior dele, algum adversário chutou a
  **10 números ou menos** do número dele (sem acertar). *(janela "desde a vez anterior":
  decisão do Claude)*
- Qualquer das 7 cartas pode cair, inclusive outro Escudo, com chances iguais. *(decisão do
  Claude; ajustável)*

### Usar cartas na sua vez
- Na sua vez você pode usar **até 1 carta ativa** (Congelar, Coringa trocar, Coringa de margem,
  Raio, Change) e depois chuta normalmente. O chute continua sendo o que encerra a vez.
- Escudo e Bola de fogo são **reações** e não contam como a carta da vez. *(Bola de fogo não
  contar: decisão do Claude)*
- Quando alguém usa uma carta, **todos** veem o aviso (ex.: "Max usou ❄️ Congelar em
  Mariana"). Resultados privados (faixa do Coringa de margem, número novo) só para quem é dono.
- Todos veem **quantas** cartas cada jogador tem, mas não **quais**. *(decisão do Claude)*

### As 7 cartas
| Carta | Alvo | Efeito |
|---|---|---|
| ❄️ **Congelar** | adversário vivo, não congelado | O alvo perde a **próxima vez** dele. Não acumula. |
| ☄️ **Bola de fogo** | — | Quando chega a sua vez e você está congelado, pode usá-la para quebrar o gelo e jogar normalmente (pode usar 1 carta ativa + chutar). Aviso com prazo de **10 s**: "Usar ☄️ Bola de fogo?" / "Passar a vez"; sem resposta = passa. Sem Bola de fogo, a vez é pulada automaticamente com aviso público "Mariana está congelada e perdeu a vez". |
| 🃏 **Coringa: trocar número** | você | Você escolhe um número novo (diferente do atual), em qualquer modo de partida. Todos veem "Fulano trocou de número" (sem o número). |
| 🔍 **Coringa de margem** | adversário vivo | Revela **só para você** uma faixa de **11 números** que contém o número do alvo, em posição sorteada e limitada à faixa da partida (ex.: "Mariana: entre 45 e 55"). Os outros veem só que a carta foi usada. |
| ⚡ **Raio** | adversário vivo | Na próxima vez **jogada** do alvo (uma vez pulada por congelamento não conta), ele ainda escolhe em quem chutar, mas o número do chute é **sorteado** pelo servidor (1 até a faixa) **só depois** que ele confirma o alvo — ele não vê o número antes de escolher. Ele ainda pode usar 1 carta nessa vez. |
| 🔄 **Change** | adversário vivo | Você e o alvo recebem **números novos sorteados** (não é troca entre os dois — evita que um elimine o outro na hora). Cada um vê o próprio número novo; todos veem o aviso. |
| 🛡️ **Escudo** | reação | Ver abaixo. |

### 🛡️ Escudo (confirmado com o usuário)
1. Max chuta 47 no número da Mariana, que é 50. Esse é o chute normal da vez dele — a **1ª
   chance** — e ele recebe a dica "maior/menor" normalmente. *(decisão do Claude: com a dica,
   o chute extra acerta cerca de 1 vez em 6; sem ela, cerca de 1 em 12)*
2. O chute errou por **6 ou menos** e a Mariana tem Escudo: a partida pausa e a Mariana vê
   "Usar Escudo?" com prazo de **10 s** (sem resposta, ou Mariana offline = não usa).
3. Se ela usar, todos veem "🛡️ Mariana ativou o Escudo contra Max" e o Max ganha **1 chute
   extra na hora** naquele alvo — a **2ª chance**. (Se o Max estiver sob ⚡ Raio, o chute extra
   também é sorteado.)
4. Max acertou → Mariana é eliminada (pode terminar a partida). Max errou → Mariana escolhe um
   número novo (prazo de **20 s**; sem resposta, o servidor sorteia) e todos veem "Mariana
   trocou de número". O Escudo é gasto nos dois casos.
5. Depois disso a vez passa para o próximo jogador depois do Max, como num chute normal.
- O chute extra não dispara outro Escudo. *(decisão do Claude)*
- O Escudo vale para qualquer chute que erre por 1 a 6, inclusive chute sorteado pelo Raio.

### Pausas e pistas *(decisão do Claude)*
- Só há pausa real quando o jogador **tem** a carta (Escudo ao levar um chute perto; Bola de
  fogo ao começar uma vez congelado). Uma pausa pode dar pistas — por exemplo, se a partida
  para depois do chute do Max, ele percebe que chegou perto mesmo que a Mariana recuse o
  Escudo. Isso é aceito como parte do jogo (como um "blefe"); não haverá esperas falsas.
- Os **dados** enviados ao navegador continuam sem revelar cartas, números ou faixas alheias.

### Outros detalhes *(decisões do Claude)*
- Carta ganha no começo de uma vez congelada pode ser usada na hora — se for Bola de fogo, já
  quebra o gelo.
- Cartas de quem é eliminado são descartadas; efeitos pendentes sobre ele (❄️/⚡) somem.
- A distância do Escudo e do bônus de 60% é medida em relação ao número **atual** do alvo.

### Dicas que ficam velhas
Quando o número de alguém muda (Coringa trocar, Change, Escudo), as dicas e faixas antigas
sobre esse jogador continuam no histórico, mas o app as mostra como **antigas** (apagadas) a
partir do aviso de troca. *(decisão do Claude)*

### Opção Ligadas / Desligadas
- Multiplayer: na sala, o host liga/desliga junto com modo e faixa (`create_lobby` /
  `update_lobby_config`). Single Player: na tela de criar partida (`POST /matches/single`).
- Padrão: **ligadas**. Desligadas: jogo idêntico ao de hoje (sem bandeja, sem avisos).

### Bot (Single Player)
- Ganha cartas pelas mesmas regras e usa com regras simples. Sempre usa o Escudo quando pode e
  sorteia o número novo; usa Bola de fogo quando congelado.
- **Nunca** usa informação que um jogador não teria: decide só pelas próprias dicas, pelas
  faixas que revelou e pelos avisos públicos. Quando o número do humano muda, o Bot esquece as
  dicas antigas (`BotAi` reinicia os limites daquela partida).
- Cartas ativas: no máximo 1 por vez, com heurística simples e um pouco de sorte (ex.: usar o
  Coringa de margem quando o intervalo que ele conhece é maior que 11; trocar de número quando o
  humano chegou perto). Detalhes ficam com quem implementa.

### Reconexão
O estado das cartas faz parte do estado da partida filtrado por jogador: mão própria,
contagem dos outros, congelado/Raio pendente, avisos e qualquer pergunta pendente (Escudo,
Bola de fogo, número novo) com o tempo restante. `resync` restaura tudo isso. Prazos correm no
servidor mesmo com o jogador fora.

## O que muda (visão geral)
- **Backend:** modelo da partida (mão de cartas, efeitos pendentes, pausa do Escudo, linha do
  tempo de avisos públicos/privados, `cardsEnabled`); `MatchEngine` (sorteio, uso, efeitos,
  pausa, prazos); `WsHandler` (novas ações, por exemplo `use_card`, `respond_shield`,
  `shield_guess`, `respond_fireball`, `choose_new_secret`); criação de sala/single com a opção;
  `BotAi` (cartas e limites que reiniciam).
- **App:** opção na sala e no Single Player; na tela de jogo, bandeja com 3 espaços, escolha de
  alvo, chute sorteado do Raio, avisos com contagem regressiva (Escudo, Bola de fogo, número
  novo), contagem de cartas e ícones de estado (❄️/⚡) nos adversários, avisos no histórico e
  dicas antigas apagadas.

## Fica com quem implementa
- Visual da bandeja, dos avisos e dos ícones (seguindo o estilo atual da tela de jogo).
- Estrutura de dados e nomes exatos das ações/eventos do protocolo.
- Heurísticas exatas do Bot.
- Como os prazos são implementados no servidor (desde que sobrevivam a reconexões).
