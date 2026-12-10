---
name: identidade-heisuca
description: Identidade visual do Heisuca — tokens de cor, raio, espaço, tipografia e movimento (com o arquivo de origem), o piso de acabamento de toda tela, o teste contra cara de modelo pronto e as regras de TV (foco, D-pad, Voltar, temas escuros). Usar antes de criar ou mudar qualquer tela do app Flutter, do site, da TV Enact ou do desktop Tauri; quando pedirem "segue a identidade", "usa os tokens", "cor do tema", "tempo da animação", "curva", "tela da TV", "foco no controle remoto", "documento da tela", "DESIGN.md", ou quando aparecer cor ou tamanho solto no código.
license: Texto próprio do projeto; trechos parafraseados de referências MIT, Apache-2.0 e CC-BY-4.0 (ver FONTE.md e licencas/)
---

# Identidade do Heisuca

Esta skill diz **com o que** se desenha no Heisuca. A skill `frontend-design` diz como compor uma tela nova; a
`animation-performance` diz como achar travamento; a `break-ui` diz como testar com dado ruim. Esta vem antes das três.

Ordem de precedência: o pedido do mantenedor > os tokens que existem no código > esta skill > as referências citadas no
FONTE.md. Se esta skill e o código discordam, **o código vale** e a divergência entra na entrega como pendência.

**Leia o código no ramo da última release** (o mais recente `claude/producao-*`), não no `master`: o `master` pode
estar semanas atrás da produção.

## 1. Regra de ouro: só token

- Tela nova usa token. **Nunca** hex, tamanho, raio, espaço, duração ou curva soltos no widget, no CSS ou no componente.
- Falta um token? Não invente um valor "parecido": use o mais próximo que existe e anote na entrega
  "falta token para X (usei Y)". Token novo é decisão do mantenedor.
- Não crie sistema paralelo (um segundo arquivo de cores, uma segunda escala de espaço, um `const Color(...)` "só aqui").
  Estenda o que existe, no mesmo arquivo e no mesmo padrão de nome.
- Arquivo com o aviso "Do not edit directly, this file was auto-generated" não se edita à mão.

Os valores e a origem de cada um estão em [references/tokens.md](references/tokens.md). Resumo (app Flutter em
`apps/app`):

| Família | Onde está |
| --- | --- |
| Cores por tema (Shikkoku, Hisui, Sumi, Ichigo, Sorairo e as versões noite) — **fonte única** | `apps/app/lib/heisuca/theme/temas/tema_*.dart` (gerados) |
| Paleta das telas, que deriva dos temas | `apps/app/lib/cgflix/cgflix_palette.dart` |
| Tema Material, cor do selo | `apps/app/lib/heisuca/heisuca_theme.dart` |
| Tipografia (Inter; Sora só no logotipo) | `apps/app/lib/heisuca/heisuca_design_system.dart` (`HeisucaTypography`) |
| Espaço, raio, tamanho, tempo, curva, movimento, TV | `apps/app/lib/heisuca/theme/heisuca_base.dart` (gerado) |
| Movimento das telas antigas | `apps/app/lib/heisuca/heisuca_motion.dart` (`HeisucaMotion`) |
| Foco | `apps/app/lib/focus/focus_theme.dart` (`FocusTheme`, que usa `focoEscalaTv` e `focoBorda`) |

## 2. Marca

- Temas com nome (aprovados em 09/11/2026): **Shikkoku** (escuro, padrão), **Hisui** (claro, papel cru e jade),
  **Sumi** (preto OLED e ouro baixo); infantis **Ichigo** e **Sorairo**, cada um com versão noite. Cada tema tem seu
  selo pequeno em `apps/app/assets/heisuca/selo_pequeno_<tema>.svg`; a marca está em `docs/marca/` e
  `docs/marca_2026-11-09/`.
- A interface quase não tem cor: a cor vem do pôster e do vídeo. O botão Assistir é neutro; o acento fica em item
  pequeno. Nenhuma área grande colorida fora da arte.
- O selo 炳 é vermelhão 朱 em todos os temas, com cantos `raioSelo` e o kanji na cor `marcaKanjiDoSelo`. Ele aparece
  **só** no logotipo, no ícone e na abertura; não é cor de tema (`HeisucaTheme.roxoSelo` tem nome antigo).
- O SVG da marca troca de cor pelo `ColorMapper` de `apps/app/lib/heisuca/heisuca_brand_colors.dart` (palavra → texto,
  tinta → texto sobre ação, preenchimento → acento). No infantil o SVG mantém as cores originais.
- Fontes: título e texto **Inter**, logotipo **Sora** (só o logotipo), infantil **Fredoka**, kanji do selo **Shippori Mincho** (≥ 48) e **Noto
  Sans JP** peso 900 (≤ 32). Não trazer terceira família de texto.
- Ícones: um conjunto só, o Material Symbols (`material_symbols_icons`) e os ícones do próprio app em `assets/`. Um
  tamanho por contexto e o mesmo traço na tela inteira. **Nenhum emoji no lugar de ícone** na interface.

## 3. Piso de acabamento (toda tela, sem anunciar)

Parafraseado do "Floor" do hallmark e do craft-floor do impeccable (ver FONTE.md). Toda tela entregue cumpre:

**Cor e contraste**
- Contraste de texto de 4,5:1 (3:1 no texto grande, ≥ 24 px ou ≥ 19 px em negrito) sobre o fundo **e** sobre a
  superfície onde ele aparece. O anel de foco tem 3:1 contra os dois.
- Neutros com o matiz do tema (o cinza do Shikkoku puxa ao violeta, o do Hisui ao verde); **um** acento, usado pouco
  (ação principal, estado ativo, foco). Nada de segundo acento "para variar".
- Sem gradiente de matiz (roxo → azul, rosa → laranja), sem texto com gradiente, sem brilho ou sombra colorida de
  enfeite. O degradê do emblema na abertura é da marca e fica só lá.

**Forma e profundidade**
- Raio pela escala (pequeno, médio, grande; pílula só em controle pequeno). Raio maior por fora, menor por dentro.
- Cartão sem sombra (a `cardShadow` da paleta é transparente): a profundidade vem da superfície e da borda. Nunca
  halo nem brilho em volta de cartão, botão ou fundo. **A única exceção é o brilho do foco** (`FocusTheme`), que
  serve para achar o foco a 3 m na TV.
- Sem cartão dentro de cartão. Sem faixa lateral colorida numa caixa arredondada.

**Texto**
- Medida de 65–75 caracteres no texto corrido (sinopse, ajuda). Mais espaço acima do título que abaixo.
- Tracking mínimo de −0,04 em nos títulos grandes; algarismos tabulares em tempo, contador e progresso (o estilo
  `tabularTimestamp` já faz isso).
- Sem sobretítulo em maiúsculas espaçadas acima do título. Sem uma palavra só do título em itálico ou outra cor.
- Numeração de seção só quando é sequência real (temporada, episódio, passo a passo).
- Texto da tela em português do Brasil, com acentos. Nada de nome interno (ramo, versão de teste, ferramenta).
- Nenhuma métrica, depoimento ou número inventado. Dado de exemplo é plausível e marcado como exemplo.
- Uma tela diz pouco: cerca de 80 palavras visíveis de interface (sem contar sinopse e títulos do acervo).

**Layout**
- Contêiner com largura máxima no site e no desktop; nada largado num lado em 2560 px.
- Na web: `overflow-x: clip` na página e `minmax(0, 1fr)` nas grades com imagem, para nada estourar a coluna.
- Responsivo até 390 px e com zoom de 200 % (escala de texto 2,0 no app).

**Estados**
- Todo componente interativo tem: normal, foco, pressionado, desabilitado, carregando, erro e vazio. Hover só na web
  e no desktop, e nunca como única forma de achar uma ação.
- `:focus-visible` (web) e o foco do app aparecem **na hora**, sem transição.
- Superfícies do navegador seguem o tema: seleção de texto, cursor, barra de rolagem, anel de foco.

**Recusar (são sinais de tela gerada)**
- Grade de cartões iguais com ícone + título + frase; o modelo "número grande no topo + três estatísticas".
- Modal por reflexo (o que cabe na tela não vai para modal).
- Vidro e blur de enfeite; fonte monoespaçada como fantasia; emoji como ícone.
- Escolher tema claro ou escuro "pela categoria". O tema é escolha do perfil; o infantil é claro, a TV é escura.

## 4. Teste do modelo pronto

Da Unslop (crédito abaixo), antes de entregar:
1. **O título serviria a outro produto?** "Tudo o que você ama em um só lugar" serviria a qualquer streaming. Troque por
   algo que só o Heisuca diria, ou tire.
2. **A tela parece de outro app?** Se trocar o selo e ela virar a de qualquer serviço, falta assunto: use a arte do
   acervo (pôster, fundo, logo do título) como protagonista, não cartões genéricos.
3. **Cinza puro + Inter + layout de painel** é o visual padrão de modelo. O Heisuca tem neutros com matiz, o selo 炳 e o
   acervo no centro.
4. **Contagem:** um acento, um conjunto de ícones, uma família de título, uma de texto, um momento de movimento.
5. **Pesos:** 400 e 500 no texto; 600 raro; 700 só no título de destaque (`displayCinematic`).
6. **Sem ponto de exclamação** no texto da tela: aviso, botão e título dizem o fato (ex.: "Chave Pix copiada").

> Parte deste teste vem de "unslop" por Damir Sokolovsky (@heydamir), CC BY 4.0. Part of unslop by Damir Sokolovsky
> (@heydamir), CC BY 4.0. Texto adaptado e traduzido; ver FONTE.md.

## 5. Movimento

**Curvas.** Não invente curva. Use as do código:
- `HeisucaMotion.curve` (`Easing.standard`) para mover e para responder a toque;
- a folha de baixo abre com `Easing.emphasizedDecelerate` e fecha com `Easing.emphasizedAccelerate`
  (`HeisucaMotion.sheetStyle`);
- tokens gerados: `curvaPadrao` Cubic(0.2, 0, 0, 1) para entrar e mover, `curvaSaida` Cubic(0.3, 0, 1, 1) **só** para
  o que sai da tela.
- Regra da Emil: o que entra e o que responde a toque **desacelera** (ease-out); o que se move de um lugar a outro usa
  ease-in-out; **nunca** curva que acelera (ease-in) para entrada ou resposta, porque parece atraso. No site, as curvas
  de referência são `cubic-bezier(0.23, 1, 0.32, 1)` (sair do lugar), `cubic-bezier(0.77, 0, 0.175, 1)` (mover) e
  `cubic-bezier(0.32, 0.72, 0, 1)` (gaveta); declare como variável CSS uma vez e reuse.

**Durações.** O token vale primeiro (`tempoToque` 120, `tempoCartao` 200, `tempoTela` 320; `HeisucaMotion.duration`
300; folha 400 abrindo e 200 fechando). As faixas abaixo (LottieFiles) servem para conferir um valor novo antes de
propor token:

| Elemento | Faixa (ms) |
| --- | --- |
| Botão, estado de toque | 120–180 |
| Ícone que muda | 150–250 |
| Cartão, item de lista | 200–350 |
| Modal, folha, gaveta | 300–400 |
| Troca de página | 400–600 |

- A entrada dura 30–50 % mais que a saída (a saída fica em 65–75 % da entrada). A folha do app já faz 400/200.
- Interface abaixo de 300 ms, salvo modal, folha, gaveta e aviso.
- Escalonamento entre itens de 30–80 ms, com o total abaixo de 500 ms. Na TV, sem escalonamento.
- Um momento de movimento por tela (a entrada da tela ou a revelação do destaque); o resto fica quieto.
- **Movimento reduzido:** no app, `HeisucaMotion.reduced(context)` (aparelho fraco ou animações desligadas no sistema)
  e `HeisucaMotion.durationFor` (devolve zero); na web, `prefers-reduced-motion`. Reduzido = sem deslocamento; troca de
  opacidade curta ou corte seco.
- Anime `transform` e `opacity`. Sem `transition: all`, sem animar largura, altura, `top` ou `left`.
- Na web, o `:active` de botão pode usar `scale(0.97)`; `transform-origin` no ponto de onde o elemento sai (o menu sai
  do botão que o abriu).
- **Fica de fora** a regra "sempre três camadas de movimento" da referência da LottieFiles: no Heisuca, menos é mais.

## 6. TV

A TV tem regras próprias, mais duras. Detalhes e onde está cada coisa no código: [references/tv.md](references/tv.md).
O essencial:
- **Só temas escuros: Shikkoku e Sumi.** No app, a TV oferece os dois (`cgflix_theme.dart`); a vaga clara do
  `MaterialApp` vira Shikkoku na TV. Na TV Enact, também só Shikkoku e Sumi.
- Texto ≥ `tvTexto` (24), título `tvTitulo` (48), margem segura `espacoTvMargem` (48).
- Tudo por D-pad, OK e Voltar. **Nada depende de hover.** Todo item que age tem foco visível.
- Foco inicial definido em toda tela e **restaurado** ao voltar.
- Um gerenciador de foco só: o do framework (Spotlight na TV Enact, o `Focus`/`FocusScope` do Flutter com os
  utilitários de `apps/app/lib/focus/`). Nunca um segundo por cima.
- Grade e fileira longas são virtualizadas.
- O comando do controle age na hora; não espera animação terminar.
- Efeito estático: sem blur, sem filtro, sem paralaxe, sem animação contínua no fundo. O que se mexe é o foco e a troca
  de tela.
- Reserva para TV Samsung (Tizen) e LG (webOS): motor web mais antigo, menos memória.

## 7. Documento de tela (DESIGN.md)

Tela nova ou refeita de verdade ganha um documento curto antes do código, no formato de
[references/modelo-documento-tela.md](references/modelo-documento-tela.md) (adaptado do formato DESIGN.md do
awesome-design-md). O documento cita **tokens pelo nome**, nunca hex, e diz o que muda na TV, no infantil e no aparelho
fraco.

## 8. Antes de entregar

- [ ] `grep` no diff por `Color(0x`, `#` de cor, `Duration(milliseconds:`, `Curves.`, `cubic-bezier(` e
      `BorderRadius.circular(` com número: cada achado é token ou tem nota "falta token".
- [ ] Piso da seção 3 conferido nos temas escuro, Hisui e um infantil, e na TV se a tela existe lá.
- [ ] Teste do modelo pronto (seção 4) respondido.
- [ ] Movimento reduzido e foco por teclado ou controle conferidos.
- [ ] Código conferido no ramo da última release, não no `master`.
- [ ] Pendências de token anotadas na entrega, sem decidir no lugar do mantenedor.

## Fica de fora

- O modo `live` do impeccable e qualquer CLI, extensão ou script das referências: **nunca** executar. Elas são só
  texto de referência.
- O carimbo no CSS e o verificador automático do hallmark.
- A regra das três camadas de movimento da LottieFiles.
