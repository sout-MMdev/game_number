# Reconexão automática do WebSocket com tolerância de 30 s

**Data:** 2026-12-02 · **Status:** aprovado (opção 2, tolerância de 30 s)

## Intenção
Jogadores no celular perdem a conexão com frequência (Wi-Fi oscilando, tela bloqueada).
Hoje isso os elimina da partida na hora e o app nem tenta voltar. Queremos que uma queda
curta seja invisível para o jogo: o app reconecta sozinho e o jogador continua de onde parou.

## Objetivos
- O app reconecta o WebSocket automaticamente após qualquer queda não intencional.
- O servidor espera **30 s** antes de tirar do lobby / eliminar da partida quem caiu.
  Voltando nesse prazo, nada acontece com o jogador.
- Ao reconectar, o app recebe o estado atual da sala/partida (inclusive se ela terminou
  enquanto ele estava fora).
- Lobby e tela de jogo mostram "Reconectando…" enquanto não há conexão.
- Comandos enviados sem conexão avisam o jogador em vez de sumir.

## Não-objetivos
- Fila de comandos offline (reenviar palpites feitos sem conexão).
- Mudar a regra após os 30 s: continua a eliminação atual.
- Persistir partidas em disco / sobreviver a reinício do servidor.

## Anti-objetivos
- O painel abrir a tela de jogo sozinho ao iniciar o app (por estado antigo reenviado).
- Reconexão em loop agressivo travando o navegador do celular.

## Abordagens consideradas
1. **Só reconectar** (app + reenvio de estado): menor, mas quem cai de forma "limpa"
   (tela bloqueada fecha o socket) continua eliminado na hora.
2. **Reconectar + tolerância de 30 s no servidor** — **escolhida pelo usuário**.
   Cobre o caso comum do celular; custo: quem sai de verdade só é removido após 30 s.

## Desenho

### Backend (`backend_game_number`)
- `WsHandler` ganha `disconnectGracePeriod` (padrão 30 s) e `pingInterval` (padrão 10 s,
  repassado ao `webSocketHandler` para detectar conexões mortas).
- Queda da conexão atual: remove de `_connections` (fica offline para convites) e agenda a
  remoção do jogo para daqui a 30 s. Reconexão nesse prazo cancela o agendamento.
- Ao expirar sem reconexão: executa a lógica atual (`leaveLobby` + `handlePlayerDisconnect`
  + broadcasts).
- Nova ação `resync` (`{matchId?, inLobby?}`), respondida só para quem pediu:
  - em um lobby → `lobby_updated`; pediu `inLobby` mas não está em nenhum → `left_lobby`;
  - `matchId` de partida da qual participa → `match_state`; se terminada, também `match_finished`.

### Frontend (`game_number`)
- `WsClient`: reconecta sozinho com espera crescente (1 s, 2 s, 4 s, 8 s, máx. 10 s, sem
  limite de tentativas) após quedas não intencionais; `disconnect()` manual não reconecta.
  Atraso e conexão injetáveis para testes. `_send` informa se conseguiu enviar.
- `GameController`: ao receber `connected` com lobby/partida em andamento, envia `resync`;
  envio sem conexão define a mensagem "Sem conexão com o servidor. Tentando reconectar…".
- Lobby e tela de jogo: faixa "Reconectando…" quando `isConnected == false`.

### Ajustes após a revisão final
- `resync` dentro de uma sala envia o **id da sala** como `matchId`: se o host iniciou a partida
  durante a ausência, a partida tem o mesmo id e o servidor a devolve (sem `left_lobby`).
- Conexão substituída por outra do mesmo jogador é fechada com o código **4000**; o app não
  reconecta (evita duas abas se derrubando em loop) e avisa "Você abriu o jogo em outra aba ou
  aparelho. Esta tela foi desconectada."
- Sair da sala sem conexão fica pendente e o `leave_lobby` é enviado ao reconectar.
- `left_lobby` não pedido (removido após a tolerância) mostra "Você saiu da sala porque ficou
  desconectado por muito tempo." e a tela de sala volta ao painel.
- `disconnect()` não aguarda o fechamento do canal (não trava com handshake pendente).
- `resync` de partida que o servidor não conhece mais (ex.: servidor reiniciado) responde
  `match_not_found {matchId}`; o app descarta a partida e mostra "Esta partida não existe mais
  no servidor (ele pode ter sido reiniciado)." com o botão "Voltar ao Painel".

## Decisões deixadas para quem implementa
- Texto exato e visual da faixa de reconexão.
- Estrutura interna dos testes (servidor WebSocket local em `dart:io` nos testes do app).
