# Parte 4 — Tema claro e escuro (desenho curto)

Data: 2026-12-04. Roteiro: parte 4 de 5 do Guess the number (depois da parte 3, jogo online).

## Intenção

Hoje o app só tem o visual escuro (`ThemeData.dark()` + `AppColors` fixas). O jogo passa a ter também um visual claro.
O usuário deixou a proposta comigo ("pode partir para a sua proposta"). Todas as decisões abaixo são **calls do Claude** e o usuário pode corrigir.

## Objetivos

1. **Três modos: `Sistema`, `Claro` e `Escuro`.**
   - Padrão: `Sistema`, que segue o claro ou escuro do aparelho e muda junto se o aparelho mudar com o app aberto.
2. **Troca pelo painel.**
   - Um botão de tema na barra do **painel** (`dashboard_screen.dart`, nas `actions`, antes do "Sair"), com ícone `Icons.brightness_6_rounded` e `Key('dashboard-theme')`.
   - Ele abre um menu com as 3 opções; a atual aparece marcada.
   - A troca vale na hora, em todas as telas.
3. **Escolha salva no aparelho**, em `LocalStorage` (chave `rn_theme_mode`, valores `system` | `light` | `dark`).
   - Valor ausente ou inválido vale `system`.
   - Não vai para o perfil nem para o servidor.
4. **Paleta por tema.**
   - `AppColors` (constantes fixas) vira uma `ThemeExtension` chamada `AppPalette`, com uma instância escura e uma clara.
   - As telas leem a cor por `context.palette.<nome>`.
   - Os nomes atuais se mantêm: `background`, `surface`, `surfaceLight`, `accent`, `gold`, `success`, `danger`, `textPrimary`, `textSecondary`.
5. **Paleta escura igual à de hoje**, valor por valor, para não mudar o visual de quem já joga.
6. **Paleta clara** (call do Claude, conferida por contraste):

   | nome | claro |
   |---|---|
   | background | `#F2F4FA` |
   | surface | `#FFFFFF` |
   | surfaceLight | `#E3E8F4` |
   | accent | `#0B6E99` |
   | gold | `#8A5A00` |
   | success | `#0B6B61` |
   | danger | `#C0262F` |
   | textPrimary | `#141A2E` |
   | textSecondary | `#4D5672` |

   Regra conferida em teste: no claro, `textPrimary`, `textSecondary`, `accent`, `gold`, `success` e `danger` têm contraste **≥ 4,5:1** sobre `background`, `surface` e `surfaceLight`.
7. **Cores de personagem.**
   - O preenchimento (`fromPlayerColor`: avatar, chip, fundo) é **igual nos dois temas**.
   - Onde a cor do jogador vira **texto, ícone ou borda fina sobre o fundo**, o código usa `palette.playerInk(color)`:
     - no escuro, devolve a própria cor;
     - no claro, devolve uma variante escura: blue `#1F5FCC`, red `#B3202B`, pink `#B8195A`, yellow `#7A5600`, green `#0B6B61`, purple `#6A22D6`. Todas têm ≥ 4,5:1 nos três fundos claros, conferido em teste.
   - `foregroundFor` (texto sobre o preenchimento) continua como hoje.
8. **`MaterialApp` com `theme` (claro), `darkTheme` (escuro) e `themeMode`** vindo do controlador.
   - Os dois `ThemeData` passam por `AppFonts.applyTo`.
   - Os dois levam o `AppPalette` correspondente em `extensions`.
   - O `ColorScheme` vem do `accent` com a `brightness` do tema.
9. **Animações e ilustração** (Rive, Lottie e a ilustração da tela inicial) ficam como estão.
   - Se alguma ficar ilegível no claro, ganha um fundo próprio arredondado com `surfaceLight`. O implementador confere numa captura de cada tela.
10. **Guarda contra regressão.** Um teste lê os arquivos de `lib/` e falha se `AppColors.` aparecer fora de `lib/core/theme/`.
    - O mesmo vale para `Color(0x` em `lib/features/` e `lib/core/widgets/`, exceto onde uma exceção comentada for justificada.
11. **`.firebase/`** (cache do `firebase deploy`) entra no `.gitignore`.

## Fora do escopo

- cores personalizadas;
- tema sincronizado entre aparelhos ou salvo no perfil;
- mudanças no servidor;
- sons, músicas e animações novas (parte 5);
- ajuste de contraste da paleta escura atual. Na escura, `danger` e o roxo de personagem ficam abaixo de 4,5:1 em alguns fundos; fica anotado como ponto menor.

## Anti-objetivos

- Mudar o visual escuro de hoje.
- Texto ilegível no claro, em especial o amarelo e o verde de personagem sobre fundo branco.
- Tela que pisca ou recarrega ao trocar o tema.
- Perder a partida ou a conexão ao trocar o tema.

## Abordagens consideradas

- **A — `ThemeExtension` com paleta por tema (escolhida).** É o caminho do Flutter para cores próprias. Troca sem reconstruir o estado, é testável e mantém os nomes atuais.
- **B — `AppColors` com getters estáticos lendo uma variável global de modo.** Mexe menos nas telas, mas não reage ao "Sistema" sem gambiarra e quebra testes que montam temas diferentes. Descartada.
- **C — só `ColorScheme` do Material.** Os nomes do jogo (`gold`, `surfaceLight`) não existem no `ColorScheme`, e a troca exigiria remapear tudo. Descartada.

## Testes

- **Unidade:**
  - `AppPalette` escura igual às constantes antigas;
  - contrastes do claro;
  - `playerInk`;
  - `lerp` e `copyWith`;
  - `LocalStorage` grava e lê `rn_theme_mode`, com o padrão `system`.
- **Widget:**
  - o botão do painel abre o menu com as 3 opções;
  - escolher "Claro" muda o `Theme.of(context).brightness` e grava no armazenamento;
  - abrir o app com `dark` salvo começa escuro;
  - `Sistema` segue `platformBrightness`;
  - cada tela principal monta nos dois temas sem exceção.
- **Guarda:** o teste de varredura do objetivo 10.
- **Suítes:** `flutter test` e `flutter analyze` sem avisos novos.

## Publicação

Depois de juntar (com OK do usuário): `flutter build web --release --dart-define=SERVER_URL=https://guess-the-number-server-ba0m.onrender.com` e `firebase deploy --only hosting:guess-the-number`, também com OK. O servidor não muda.
