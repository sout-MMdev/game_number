# Colocar o jogo online (Firebase Hosting + Render) — parte 3

Desenho combinado com o usuário em 2026-12-03 (opção A e as três proteções) e 2026-12-04 (link, opção B dos perfis antigos). Nada aqui usa o id real do projeto Firebase: onde ele é preciso, aparece `<id-do-projeto>`.

## Intenção

Qualquer pessoa com internet abre **https://guess-the-number.web.app** e joga, com o PC do usuário desligado. O PC só serve para publicar atualizações do app e para comandos de administração. O usuário quer o jogo online **de graça** e sem depender de um servidor rodando na máquina dele.

## Objetivos

1. App publicado no Firebase Hosting, no site `guess-the-number` (link `https://guess-the-number.web.app`).
2. Servidor Dart no Render, plano grátis, em Docker. Ele se atualiza sozinho a cada envio à `main` do backend, e a chave da conta de serviço fica como arquivo secreto do Render.
3. A versão publicada do app conecta direto no servidor do Render, por `https`/`wss`, sem campo de servidor.
4. As três proteções aprovadas:
   - **Sinal de vida**, para o Render não dormir com gente jogando.
   - **Partida salva no Firestore** a cada mudança e retomada quando o servidor religa.
   - **Tela "Acordando o servidor…"** enquanto o Render acorda.
5. Servidor pronto para a internet aberta: desligamento limpo no SIGTERM do Render, limites de mensagem e erros sem texto interno.
6. Os 4 perfis antigos (opção B) importados por um comando novo, rodado do PC, e recuperados um por um.
7. Login com Google funcionando no link novo, e a chave web restrita aos endereços do jogo.

## Não-objetivos

- Domínio próprio (`.com`, `.com.br`).
- Salvar as salas de espera. Só partidas em andamento são salvas; quem estava numa sala cria outra.
- Publicação automática do app (GitHub Actions). O app é publicado por comando, do PC.
- Plano pago, cartão, Cloud Run.
- Proteção contra abuso além dos limites básicos (sem limite de requisições por IP, sem captcha).
- Recuperação automática dos perfis antigos pelo navegador (opção A descartada pelo usuário).
- Android/iOS.

## Anti-objetivos (fracasso mesmo funcionando)

- Uma partida em andamento ser perdida ou terminar sozinha porque o servidor reiniciou (atualização, reinício do Render, fim do sono).
- A chave da conta de serviço em qualquer repositório, imagem Docker, log ou no app publicado.
- Tela parada sem explicação enquanto o servidor acorda.
- Qualquer coisa que exija cartão ou pagamento.
- Jogador deslogado ou com placar perdido por causa da mudança de endereço.

## Abordagens consideradas

| Abordagem | Prós | Contras | Situação |
|---|---|---|---|
| **A. Hosting + Render grátis** | Grátis e sem cartão; o Render roda o servidor Dart em Docker, com WebSocket | Dorme depois de 15 min sem tráfego e leva ~1 min para acordar; 750 h/mês (dá para um serviço ligado o mês todo) | **Escolhida** (2026-12-03) |
| B. Hosting + Cloud Run | Mesmo ecossistema do Google | Exige plano Blaze com cartão | Descartada |
| C. Servidor no PC do usuário com túnel | Nada novo para hospedar | Contraria o objetivo (PC ligado) | Descartada |

**Link:** o usuário escolheu `guess-the-number.web.app` (site adicional no projeto; o padrão `<id-do-projeto>.web.app` já existe). Se o plano grátis não deixar criar o site adicional, usar o site padrão e avisar o usuário.

## Decisões

### Endereços

- App: `https://guess-the-number.web.app` (site `guess-the-number`).
- Servidor: serviço web do Render chamado `guess-the-number-server`, em `https://guess-the-number-server-ba0m.onrender.com`. Se o Render der outro endereço, esse endereço vai para a publicação do app (ver "App").

### Servidor no Render

- **Imagem:** `Dockerfile` na raiz do backend, em dois estágios.
  - Primeiro estágio: imagem oficial `dart`, na versão do SDK do projeto (≥ 3.13), com `dart pub get` e `dart compile exe bin/server.dart`.
  - Imagem final: só o executável e o `/runtime/` do Dart, mais os certificados que as chamadas HTTPS ao Google precisam.
- **`.dockerignore`:** exclui `.env`, `data/`, `secrets/`, `*firebase-adminsdk*.json`, `.dart_tool/` e `test/`. A imagem nunca leva chave nem perfis.
- **Variáveis no Render:**
  - `GOOGLE_APPLICATION_CREDENTIALS=/etc/secrets/<nome-do-arquivo>.json`, apontando para o arquivo secreto que **o usuário** sobe no painel.
  - `PORT`, que o próprio Render define.
  - Não há `.env` no Render.
- **Checagem de saúde:** `/health`.
- **Atualização:** o Render fica ligado ao repositório público `sout-MMdev/guess_the_number_backend` e publica a cada envio à `main`.
- **Região:** a mais perto da localização do banco Firestore. Conferir essa localização antes de criar o serviço.
- **SIGTERM** (o Render manda ao reiniciar ou atualizar): desligamento em ordem, sem deixar a partida no meio de uma gravação.
  1. Congela as partidas: cancela os timers dos pedidos e o Bot e não aceita mais jogadas.
  2. Espera as gravações de partidas em curso.
  3. Fecha os WebSockets com **4002**, e o app reconecta, já na instância nova, sem deslogar.
  4. Grava o placar pendente, como no SIGINT de hoje, e sai.
  - O SIGINT passa a seguir a mesma ordem.
  - No Windows o SIGTERM não existe para o Dart, então lá continua só o SIGINT.
- **Limites** (a internet é aberta):
  - fila de mensagens antes do login: no máximo 50; passou disso, fecha com 4001;
  - mensagem do WebSocket: no máximo 16 KB;
  - token: no máximo 4 KB, senão é tratado como inválido.
- **Erros:** `/matches/single` e os casos de nick ou cor inválidos passam a devolver textos fixos, nunca o texto interno da exceção.
- **CORS:** fica `*`. O login usa token no cabeçalho, não cookie.

### Partida salva no Firestore

- Coleção `matches/{matchId}`, acessada só pelo servidor (as regras do Firestore já negam tudo ao cliente).
- **Conteúdo:** a partida inteira num JSON próprio de gravação, separado do JSON que vai às telas. Ele leva:
  - números secretos;
  - cartas e mãos;
  - pedidos pendentes (escudo, bola de fogo, novo número);
  - histórico, modo, jogadores (inclusive o Bot) e situação.
  - Leva também `schemaVersion: 1`. Prazos são gravados como **tempo restante**, não como horário.
  - Mais dois campos, fora do estado da partida:
    - `playerIds` (os uids humanos), para achar a partida de quem reconecta;
    - `revision` (número que sobe a cada gravação).
- **Quando grava:** a cada mudança de estado da partida, ou seja, em cada ponto do motor que troca a partida.
  - As gravações de uma mesma partida saem em ordem. Falha de gravação tenta de novo com espera crescente e nunca trava nem atrasa a partida.
  - O log mostra só o id da partida e o tipo de erro.
- **Fim:** quando a partida termina ou é abandonada, o documento é apagado. O placar já vai para os perfis, como hoje.
- **Dono da partida:** numa atualização, o Render liga a instância nova e só depois manda SIGTERM à antiga. Por um tempo, as duas rodam juntas. A antiga continua com as conexões que já tinha; conexões novas vão para a nova.
  - **Gravação condicionada:** cada gravação, e o apagamento no fim, é uma transação que só vale se a `revision` gravada for a que esta instância conhece.
  - Se não for, outra instância assumiu a partida. Esta instância solta a partida (tira da memória, cancela os timers e o Bot) e fecha as conexões dos jogadores dela com 4002. Eles reconectam e caem na instância dona.
  - Sai cerca de 1 leitura e 1 gravação por jogada, o que cabe no plano grátis.
- **Retomada sob demanda, não ao ligar:** quando um jogador conecta (ou pede `resync`) e não há partida dele na memória, o servidor procura no Firestore uma partida em andamento com o uid dele em `playerIds`. Se achar, carrega:
  - **Prazos pausados:** o prazo novo é agora mais o tempo restante gravado. O tempo fora do ar não conta contra ninguém.
  - Os timers dos pedidos e o Bot são reagendados.
  - Os outros jogadores humanos ganham **2 minutos** para reconectar, em vez dos 30 s normais, contados a partir dessa retomada. Quem não voltar segue a regra atual de desconexão.
  - Assim a instância nova não mexe em partidas que a antiga ainda conduz. Se ninguém voltar, a partida espera no Firestore.
- **Limpeza:** ao ligar, partidas sem mudança há mais de 24 h são apagadas.
- **Custo:** cerca de 1 gravação por jogada, o que cabe com folga nas 20 mil gravações/dia do plano grátis.

### App

- **Endereço fixo na versão publicada:** `--dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com`.
  - Com ele definido:
    - REST usa esse endereço em `https`;
    - o WebSocket usa `wss://<mesmo host>/ws`;
    - o campo "Servidor Local (Wi-Fi)" e o texto "Servidor: …" da tela inicial somem;
    - um endereço salvo antes no navegador é ignorado.
  - Sem o define, tudo fica como hoje, para teste local.
- **Tela "Acordando o servidor…":** ao abrir o app, ele consulta `/health`.
  - Se a resposta não vier em 2 s, mostra a tela abaixo e tenta de novo a cada 3 s, até 90 s.
  - Passado esse prazo, mostra "O servidor não respondeu." com o botão "Tentar de novo".
  - O login do Firebase não depende do servidor. Só o que precisa do servidor (perfil, painel, partidas) espera.

```
┌──────────────────────────────┐
│        GUESS THE NUMBER      │
│                              │
│            ( ◌ )             │
│   Acordando o servidor…      │
│   Isso pode levar até 1 min. │
└──────────────────────────────┘
```

- **Queda no meio da partida:** o app já reconecta sem limite, esperando no máximo 10 s entre tentativas. Isso cobre o servidor levando ~1 min para religar, e os 2 minutos contam a partir da retomada.
  - Na partida e na sala, se a conexão ficar fora por mais de 5 s, aparece um aviso "Reconectando ao servidor…" que some quando a conexão volta. Se a tela já tiver um aviso de conexão, ele é reaproveitado.
- **Sinal de vida:** enquanto houver sessão (jogador logado) e o app estiver aberto, faz `GET /health` a cada 2 min.
  - Falha do sinal não mostra nada; a reconexão do WebSocket já cuida das quedas.
  - Isso amplia o combinado de 03/12, que era "em sala/partida". Motivo: quem fica parado no painel, vendo quem está online, também perderia a conexão quando o Render dormisse. Uma aba aberta o mês todo cabe nas 750 h grátis.
- **Hosting:** o `firebase.json` do app é gerado pelo flutterfire e fica fora do git; ele ganha a seção `hosting`:
  - destino no site `guess-the-number`, pasta `build/web`;
  - toda rota volta ao `index.html`;
  - `index.html` e o service worker sem cache, para uma atualização aparecer ao recarregar.
  - O README documenta essa seção, para dar para recriar.
- **Publicação:** `flutter build web --release --dart-define=SERVER_URL=…` e `firebase deploy --only hosting:guess-the-number`, rodados do PC (pelo Claude) a cada atualização do app.

### Perfis antigos (opção B)

1. Comando novo `dart run bin/admin.dart import-legacy <arquivo>`, rodado do PC com o `.env` do backend. Ele só chama o importador que já existe (`importLegacyFile`, em `lib/storage/legacy_importer.dart`), o mesmo que o servidor usa hoje ao ligar.
   - O arquivo é o `backend/data/players.json` do PC, no formato que o servidor já lê, e o importador é idempotente.
   - No Render esse arquivo não existe (o `data/` fica fora da imagem), então a importação ao ligar simplesmente não acontece lá.
2. Cada amigo entra no link, cria a conta e **para na escolha de nick**. O nick antigo dele está reservado pelo perfil antigo, então não daria para escolhê-lo.
3. O usuário pega o uid no console do Firebase (Authentication). O amigo diz qual nick era o dele, e `list-legacy` mostra o id antigo desse nick.
4. `admin migrate <legacyId> <uid>`. Se o amigo já tiver criado outro perfil, usar `migrate --replace`.
5. Depois das migrações, **reiniciar o serviço no Render** (um clique no painel), porque o servidor guarda os perfis na memória. Com as partidas salvas, reiniciar não derruba ninguém.

### Login com Google e chave web (passos nos consoles, com OK do usuário)

- **Firebase Authentication → Domínios autorizados:** adicionar `guess-the-number.web.app`. O app usa `signInWithPopup`, que funciona com o `authDomain` atual (`<id-do-projeto>.firebaseapp.com`).
- **Google Cloud → Credenciais → chave do navegador criada pelo Firebase:**
  - Restrição de site (HTTP referrers):
    - `https://guess-the-number.web.app/*`
    - `https://<id-do-projeto>.firebaseapp.com/*`
    - `http://localhost/*`
    - `http://localhost:*/*`
  - Restrição de API: só Identity Toolkit API e Token Service API.
  - Depois de restringir, testar o login de novo pelo link e pelo localhost.

### Passos do usuário

- Criar a conta no Render (entrando com o GitHub). Quem cria é ele.
- Subir a chave como arquivo secreto no painel do Render. Quem envia é ele; o Claude nunca envia nem abre a chave.
- Aprovar cada mudança nos consoles (Firebase, Google Cloud, Render).
- Combinar com os amigos a recuperação dos perfis antigos.

### Testes

- **Servidor (unidade):**
  - ida e volta do JSON de gravação, com cartas, pedidos pendentes e Bot;
  - retomada sob demanda, ao reconectar, com prazos pausados;
  - tolerância de 2 min depois da retomada;
  - gravação condicionada pela `revision`: no conflito, a instância solta a partida e fecha as conexões dos jogadores com 4002;
  - ordem do desligamento (congela, grava, fecha com 4002, placar);
  - documento apagado ao terminar;
  - gravações em ordem e nova tentativa;
  - limpeza das partidas com mais de 24 h;
  - limites de fila, mensagem e token;
  - textos fixos de erro;
  - rotina de desligamento (testada como função, sem mandar sinal de verdade).
- **Servidor (emulador):** gravar, restaurar e apagar partidas no Firestore; conflito de `revision` entre duas instâncias; busca da partida por `playerIds`; `import-legacy`.
- **App:**
  - com `SERVER_URL`: `https`/`wss` e sem campo de servidor;
  - "Acordando…": resposta rápida sem tela, resposta lenta com tela, desistência com botão e nova tentativa que dá certo;
  - sinal de vida a cada 2 min só com sessão;
  - aviso "Reconectando ao servidor…" depois de 5 s sem conexão na partida e na sala.
- **Verificação final, no ar:**
  - jogar pelo link, com e-mail e com Google;
  - reiniciar o serviço no Render no meio de uma partida e ver a partida continuar com os prazos certos;
  - deixar o servidor dormir e ver a tela "Acordando…" ao abrir.

## Fica com quem implementa

- O formato exato do JSON de gravação e os nomes das funções.
- A versão exata da imagem Dart e como levar os certificados para a imagem final.
- Como o motor avisa "partida mudou" para a gravação (gancho no motor ou no `ws_handler`), desde que cada mudança seja gravada.
- Os textos exatos das mensagens novas, em pt-BR e no tom das telas atuais.

## O que muda (visão geral)

- **Backend:**
  - JSON de gravação e restauração das partidas, com uma camada de armazenamento das partidas (Firestore e memória, para os testes);
  - retomada sob demanda com prazos pausados e tolerância;
  - gravação condicionada pela `revision`;
  - SIGTERM, limites e textos fixos;
  - `admin import-legacy`;
  - `Dockerfile` e `.dockerignore`;
  - README (Render e importação).
- **Frontend:**
  - `SERVER_URL` (`https`/`wss`, campo de servidor escondido);
  - tela "Acordando o servidor…";
  - sinal de vida;
  - seção `hosting` no `firebase.json` local;
  - README (publicação).
- **Consoles:**
  - site `guess-the-number`;
  - domínio autorizado;
  - serviço no Render com o arquivo secreto;
  - restrição da chave web;
  - importação e migração dos 4 perfis.
