# Login (e-mail/senha e Google) e perfis no Firebase — parte 2

**Data:** 2026-12-03 · **Status:** rascunho para aprovação do usuário

## Intenção
- **Proteger o placar.** Hoje o servidor confia no que o aparelho diz: quem digita o nick de outra
  pessoa em outro aparelho recebe o perfil dela (correção feita para a Mariana), e a conexão do jogo
  aceita qualquer `playerId`. Com login, só o dono usa o próprio perfil.
- **Mesma conta em qualquer aparelho.**
- **Preparar a parte 3 (jogo online):** os perfis saem do arquivo do PC (`backend/data/players.json`)
  e vão para o Firestore.

## Objetivos
- Tela de login com **E-mail**, **Senha**, "Entrar", "Criar conta", "Esqueci minha senha" e
  "**Entrar com Google**" (campos e Google: anotação do usuário; e-mail no campo Login: escolha do
  usuário).
- **Login obrigatório para jogar** (escolha do usuário).
- No primeiro login a pessoa escolhe nick e cor (tela atual). **Nick único**, sem diferenciar
  maiúsculas: "Esse nick já está em uso".
- O aparelho lembra a sessão; botão "**Sair**" no painel.
- O servidor confere o login em toda chamada e conexão; o jogador passa a ser identificado pelo
  `uid` do Firebase.
- Perfis no **Firestore**, lidos e gravados **só pelo servidor** (abordagem A, escolhida).
- Os perfis atuais com placar não se perdem.
- Custo zero: plano **Spark**.

## Não-objetivos
- Apps nativos (Android, iPhone, Windows) com Firebase — primeiro a versão web, que é como se joga hoje.
- Hospedagem online (parte 3), tema (parte 4), sons (parte 5).
- Confirmação obrigatória de e-mail, troca de e-mail/senha dentro do app (além do "Esqueci minha
  senha") e exclusão de conta pelo app (feita manualmente, a pedido).
- Mudar regras de jogo, XP, cartas ou o protocolo das partidas além da identificação.

## Anti-objetivos (fracasso mesmo funcionando)
- Alguém jogar como outra pessoa ou mexer em placar — inclusive forjando dados pelo navegador.
- A chave secreta do servidor (conta de serviço) aparecer no GitHub, no chat ou em logs.
- Um jogador atual perder o placar.
- O app falar direto com o Firestore.
- Uma partida cair porque o login "venceu" no meio dela (o token do Firebase dura 1 hora).

## Abordagens consideradas
- **A — escolhida:** o app faz login no Firebase e envia o token; o servidor confere o token e é o
  único que acessa o Firestore. Mais seguro e deixa a parte 3 pronta. Custo: uma chave secreta no
  servidor, guardada fora do GitHub.
- **B:** o app grava o próprio perfil no Firestore e o servidor só confere o login. Descartada:
  vitórias/XP precisam vir do servidor, o que exigiria regras complicadas e duas fontes de verdade.
- **C:** só login agora, perfis no arquivo até a parte 3. Descartada: a mudança de onde os perfis
  ficam aconteceria duas vezes.

## Decisões

### Fluxo do app (web)
1. Tela inicial → "ENTRAR NO JOGO" → **sem sessão:** tela de login; **com sessão e sem perfil:**
   escolher nick e cor; **com perfil:** painel.
2. **Criar conta:** e-mail, senha e confirmação da senha (mínimo do Firebase: 6 caracteres).
3. **Esqueci minha senha:** o Firebase envia o e-mail de redefinição, em português.
4. **Entrar com Google:** janela (popup) do Firebase Auth para web — o pacote `google_sign_in` fica
   para os apps nativos.
5. **Mensagens em português** para os casos comuns. Senha errada e e-mail inexistente geram a mesma
   mensagem ("E-mail ou senha incorretos"), para não revelar quais e-mails têm conta. *(decisão do
   Claude)*
6. **Sair:** fecha a conexão do jogo e volta para a tela de login.
7. A tela de login usa o estilo atual e a fonte Lilita One nos títulos e botões.

### Servidor
- **Identidade = `uid` do token.** REST com `Authorization: Bearer <token>`; WebSocket com o token
  na conexão (formato exato: quem implementa). Sem token válido: 401 ou conexão recusada.
- O servidor **ignora** ids de jogador enviados pelo cliente para saber quem está agindo (hoje:
  `body['id']` em `/players/sync`, `body['playerId']` em `/matches/single`, `?playerId=` no `/ws`).
- **Token que vence:** a conexão já aberta continua valendo; ao reconectar, o app pede um token novo
  (o SDK renova sozinho). Partidas não caem por isso.
- **Rotas:** `/health` continua aberta (o app usa para acordar/checar o servidor); **todas as
  outras exigem login**. Ver o perfil de outro jogador e buscar jogadores online (para convidar)
  ficam liberados para qualquer pessoa logada, só com os dados públicos (nick, cor, nível, placar).
  As rotas de perfil passam a agir sobre "o meu perfil" (o `uid` do token): criar/editar nick e cor,
  e uma chamada de migração que recebe o id antigo. *(decisão do Claude)*
- **Mesma conta em dois aparelhos:** continua como hoje com o `playerId` — a conexão mais nova
  substitui a anterior, o aparelho antigo mostra "Você abriu o jogo em outra aba ou aparelho" e a
  partida segue no aparelho novo (que recebe o estado pelo `resync`). *(decisão do Claude)*
- **Armazenamento atrás de uma interface:** Firestore no jogo de verdade; uma versão em memória nos
  testes. O `JsonStore` deixa de gravar (só a migração lê o `players.json`). Como há poucos
  jogadores, o servidor pode carregar os perfis na memória ao iniciar e gravar no Firestore a cada
  mudança — detalhes com quem implementa.
- **Configuração do servidor por variáveis de ambiente:** caminho da chave da conta de serviço e id
  do projeto (o id também está dentro da chave). Para o emulador, as variáveis padrão do Firebase
  (`FIREBASE_AUTH_EMULATOR_HOST`, `FIRESTORE_EMULATOR_HOST`) — o mesmo código serve aos dois.
- **Firestore:** um documento por jogador (nick, cor, vitórias, derrotas, XP, datas) e uma reserva
  de nick que garante nick único mesmo com duas pessoas tentando ao mesmo tempo (transação).
  Esquema exato: quem implementa.
- **Regras de segurança do Firestore: negam todo acesso de clientes.** Só o servidor acessa, com a
  conta de serviço (que ignora as regras).
- **Chave da conta de serviço:** arquivo JSON fora do GitHub (pasta no `.gitignore`), caminho por
  variável de ambiente; nunca impressa em logs nem colada no chat.
- **Biblioteca:** `dart_firebase_admin` (projeto ativo; usar a versão mais nova publicada). Se
  algo essencial falhar, conferir o token "na mão" (JWT com as chaves públicas do Google) e usar o
  Firestore pelo pacote `googleapis`. *(decisão do Claude)*
- Jogadores online, convites, salas, partidas e Bot continuam em memória, como hoje.

### Migração dos perfis atuais
- Hoje: 4 perfis no `players.json`, 2 com placar; 1 é o duplicado zerado da Mariana
  (`4938a055…`), que **não** será migrado.
- **Importação inicial:** ao ligar o servidor novo pela primeira vez, os perfis antigos (menos o
  duplicado) entram no Firestore como "aguardando dono" e **os nicks deles ficam reservados**, para
  ninguém pegar o nick de quem ainda não migrou. *(decisão do Claude)*
- No primeiro login de uma conta sem perfil, o app envia o id antigo salvo no aparelho
  (`rn_player_id`). Se existir um perfil antigo com esse id, ainda não migrado, o servidor cria o
  perfil da conta com o nick, a cor e o placar dele e marca o antigo como migrado (não serve de
  novo). **Nesse caso a tela de nick e cor é pulada** e a pessoa vai direto ao painel (pode editar
  depois, como hoje). Sem perfil antigo, ela escolhe nick e cor normalmente. *(decisão do Claude)*
- Perfil antigo que nunca for reivindicado: o nick é liberado manualmente, a pedido.
- Quem trocou de aparelho: migração manual, a pedido (comando de administração no servidor).
- **Risco aceito** *(decisão do Claude)*: o id antigo de um jogador aparece para quem já jogou com
  ele, então um amigo poderia, em tese, "reivindicar" o perfil de outro no primeiro login. Num jogo
  entre amigos com 2 perfis com placar, o risco é baixo; o servidor registra cada migração para
  conferência.
- O `players.json` passa a ser só lido (migração) e fica como cópia de segurança.

### Configuração do Firebase (passos do usuário, guiados pelo Claude)
1. Criar o projeto "Guess the number" no console do Firebase (plano Spark).
2. Authentication: ativar **E-mail/senha** e **Google**.
3. Firestore: criar o banco em modo produção, região São Paulo (`southamerica-east1`).
4. Gerar a chave da conta de serviço e salvar no caminho combinado (sem colar no chat).
5. Rodar uma vez `! firebase login` (o Claude instala `firebase-tools` e `flutterfire_cli`).

### Configuração pública do app web
- O `flutterfire configure` gera `lib/firebase_options.dart` com a `apiKey` do Firebase web. Ela não
  é secreta (identifica o projeto; a proteção vem das regras e dos domínios autorizados), mas, pela
  regra "nenhum dado vazado", o arquivo **fica fora do GitHub** (`.gitignore`) e o README explica
  como gerá-lo de novo. A chave também é restrita no Google Cloud aos sites permitidos.
  *(decisão do Claude)*

### Login Google pelo IP da rede
- O Firebase provavelmente não aceita IP (ex.: `192.168.1.15`) como domínio autorizado (não
  confirmado na documentação oficial). No PC (`localhost`) o Google funciona; nos celulares pelo IP,
  só e-mail e senha **até a parte 3** dar um endereço de verdade. Se o Google falhar por domínio
  não autorizado, o app mostra: "Entrar com Google ainda não funciona neste endereço. Use e-mail e
  senha."

### Testes
- Servidor: conferência de login e repositório de perfis atrás de interfaces; testes com versões
  falsas, sem internet.
- App: serviço de login atrás de interface; testes com versão falsa.
- Ponta a ponta: **Firebase Emulator Suite** (Auth + Firestore, precisa de Java 11+; há o JDK 21 no
  PC), sem tocar no projeto real; servidor de teste na porta 8090 com pasta temporária, como sempre.
- Por último, o usuário testa no projeto real.

## Fica com quem implementa
- Layout da tela de login e da criação de conta (estilo atual, fonte Lilita One).
- Formato do token no WebSocket, esquema do Firestore, cache em memória.
- Comando de migração manual e o registro das migrações.
- Sugerir o nick a partir do nome da conta Google (opcional).

## O que muda (visão geral)
- **Backend:** rotas REST e WebSocket (token), `PlayerService` (uid, nick único, migração),
  armazenamento (Firestore no lugar do `JsonStore`), configuração (variável com o caminho da chave),
  `.gitignore`.
- **App:** `firebase_core` + `firebase_auth`, `firebase_options.dart` (gerado, fora do GitHub), tela
  de login, `ApiClient`/`WsClient` com token, `GameController` (sessão, sair, migração), painel
  com "Sair", README.
