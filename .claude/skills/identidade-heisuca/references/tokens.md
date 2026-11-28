# Tokens do Heisuca (app Flutter)

Valores copiados em 28/11/2026 do **ramo de produção** (`claude/producao-3034`), não do `master`, que está atrasado.
**O código vale**: antes de usar um valor daqui numa decisão, abra o arquivo de origem no ramo da última release e
confira. Os caminhos são relativos à raiz do repositório.

Identidade aprovada pelo mantenedor em 09/11/2026: temas **Shikkoku** (escuro, padrão), **Hisui** (claro, papel cru e
jade) e **Sumi** (preto OLED e ouro baixo); infantis **Ichigo** e **Sorairo**, cada um com versão noite. Selo 朱
vermelhão em todos. O tema Shinju foi aposentado.

No widget, a cor vem de `Theme.of(context)` (o `ColorScheme`) ou da `CgflixPalette` ativa, nunca da constante hex.
Os hex abaixo servem para conferir contraste e para o documento de tela.

## 1. Uma fonte de cor: os temas gerados

Os arquivos `apps/app/lib/heisuca/theme/temas/tema_*.dart` são **gerados** a partir dos tokens da marca (não editar à
mão; a fonte fica em `docs/marca_2026-11-09/`). Toda cor do app sai deles:

- `apps/app/lib/cgflix/cgflix_palette.dart`: as constantes `heisucaShikkoku*`, `heisucaHisui*` e `heisucaTv*` apontam
  para `TemaShikkoku.*` e `TemaHisui.*`; os `ColorScheme` e as `CgflixPalette` estáticas usam os campos `temaCor*`.
- `apps/app/lib/heisuca/heisuca_theme.dart`: `HeisucaTheme.roxo*` e `verde*` também apontam para os temas gerados
  (os nomes são antigos).

Os identificadores do enum `CgflixThemeVariant` são históricos e preservam preferências antigas; use os nomes de tema
desta página no texto e o identificador só no código.

Campos de cada tema: `temaCorFundo`, `temaCorSuperficie`, `temaCorSuperficie2`, `temaCorBorda`, `temaCorTexto`,
`temaCorTexto2`, `temaCorPrimaria`, `temaCorAcento`, `temaCorAcentoSuave`, `temaCorBotaoFundo`, `temaCorBotaoTexto`,
`temaCorFoco`, `temaCorSelo`, `temaCorSucesso`, `temaCorAviso`, `temaCorErro`, `temaFonteTitulo`.

| Campo | Shikkoku | Hisui | Sumi | Ichigo | Ichigo noite | Sorairo | Sorairo noite |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Fundo | `0F0D13` | `F8F6EF` | `000000` | `FEF3F2` | `0F0D13` | `F0F7FC` | `0F0D13` |
| Superfície | `1A181F` | `FEFDFA` | `100F0E` | `FEFDFA` | `1A181F` | `FEFDFA` | `1A181F` |
| Superfície 2 | `26242C` | `EEEBE3` | `1D1C1A` | `EEEBE3` | `26242C` | `EEEBE3` | `26242C` |
| Borda | `3E3B44` | `D1CDC5` | `343330` | `D1CDC5` | `3E3B44` | `D1CDC5` | `3E3B44` |
| Texto | `EAE8EE` | `1A201C` | `DBD9D5` | `1A201C` | `EAE8EE` | `1A201C` | `EAE8EE` |
| Texto 2 | `ABA7B2` | `545E57` | `96938E` | `545E57` | `ABA7B2` | `545E57` | `ABA7B2` |
| Primária = acento | `DCB875` | `276C4F` | `DCB875` | `BC364E` | `EE939B` | `0E6A9B` | `7FC4EC` |
| Acento suave | `392B11` | `D3EEDF` | `392B11` | `FFDFE0` | `50282B` | `D1EBFB` | `18394B` |
| Botão (fundo) | `EAE8EE` | `1A201C` | `DBD9D5` | `1A201C` | `EAE8EE` | `1A201C` | `EAE8EE` |
| Botão (texto) | `0F0D13` | `F8F6EF` | `000000` | `FEF3F2` | `0F0D13` | `F0F7FC` | `0F0D13` |
| Foco | `F1EFF5` | `1A201C` | `E0DEDA` | `1A201C` | `F1EFF5` | `1A201C` | `F1EFF5` |
| Selo 朱 | `C84127` | `C3381C` | `C84127` | `C3381C` | `C84127` | `C3381C` | `C84127` |
| Sucesso | `78C995` | `2F743D` | `75BE8F` | `2F743D` | `78C995` | `2F743D` | `78C995` |
| Aviso | `EDBB64` | `9A600B` | `E3B667` | `9A600B` | `EDBB64` | `9A600B` | `EDBB64` |
| Erro | `EE757C` | `BE2836` | `E97078` | `BE2836` | `EE757C` | `BE2836` | `EE757C` |
| Fonte do título | Inter | Inter | Inter | Fredoka | Fredoka | Fredoka | Fredoka |

Regras que saem da tabela:

- O **botão Assistir é neutro** (fundo = texto do tema). O acento fica em item pequeno: estado ativo, progresso,
  selo de situação.
- O **selo 朱 não é cor de tema**: aparece só no logotipo, no ícone e na abertura. Não use a cor do selo em botão,
  fundo ou texto.
- O foco é quase branco nos escuros e quase preto nos claros, para dar contraste em cima de qualquer pôster.

## 2. Paleta das telas — `apps/app/lib/cgflix/cgflix_palette.dart`

Campos da `CgflixPalette` que já cobrem casos comuns (use em vez de criar cor): `accentSoft`, `action`/`onAction`,
`progress`/`progressTrack`, `heroVeil`/`topVeil`/`sheetVeil` (véus sobre arte), `glass`/`glassBorder`/`onGlass`,
`chipSelected`, `pressed`/`hovered`/`focused`, `secondaryAction`, `photoButton` (botão sobre foto), `badge`/`onBadge`
(selos Dublado/Legendado e situação do pedido), `success`/`danger`, `rankStroke` (Top 10), `cardShadow`.

- `cardShadow` é transparente em todos os temas: **o cartão não tem sombra**. A profundidade vem da superfície
  (Superfície → Superfície 2) e da borda. Não crie sombra por widget.
- `glass` existe para controle **sobre foto ou vídeo**; não use vidro como enfeite em superfície lisa.
- `brandArc`/`brandPlay` (e `brandGlow`/`brandShine`) são só do emblema; nos temas atuais, `brandArc` é a cor do selo.

## 3. Tema Material e marca — `apps/app/lib/heisuca/heisuca_theme.dart`, `heisuca_brand_colors.dart`

- `HeisucaTheme.roxoSelo` = `TemaShikkoku.temaCorSelo` (o nome é antigo; o valor é o vermelhão do selo).
- `ColorMapper` da marca: palavra → texto, tinta → `onAction`, preenchimento → acento; infantil mantém o SVG original.

Raios em uso no tema do app: cartão 18, pílula 999, campo 14, ícone em squircle 16.

## 4. Tipografia em uso — `apps/app/lib/heisuca/heisuca_design_system.dart` (`HeisucaTypography`)

`fontBrand` = `HeisucaBase.fonteTitulo` (**Inter** desde 09/11; Sora ficou só no logotipo, `fonteLogotipo`).

| Estilo | Família | Peso | Tamanho / altura | Tracking |
| --- | --- | --- | --- | --- |
| `displayCinematic` | Inter | 700 | 34 / 1,15 | −0,85 |
| `titleHero` | Inter | 600 | 24 / 1,20 | −0,36 |
| `titleSection` | Inter | 500 | 18 / 1,25 | −0,18 |
| `bodySynopsis` | Inter | 400 | 15 / 1,5 | — |
| `bodyMetadata` | Inter | 500 | 13 / 1,35 | +0,13 |
| `labelBadge` | Inter | 600 | 10,5 / 1,2 | +0,74 |
| `tabularTimestamp` | Inter | 500 | 12,5 / 1,0 | algarismos tabulares |

Confira no arquivo a cor de cada estilo: num tema claro, a cor vem do tema.

## 5. Movimento — `heisuca_motion.dart` e `HeisucaBase`

Em uso nas telas antigas (`HeisucaMotion`, `apps/app/lib/heisuca/heisuca_motion.dart`):

- `duration` = `Durations.medium2` (300 ms); `curve` = `Easing.standard`.
- `sheetStyle`: abre com `Durations.medium4` (400) e `Easing.emphasizedDecelerate`; fecha com `Durations.short4`
  (200) e `Easing.emphasizedAccelerate`; sem animação quando reduzido.
- `reduced(context)` = `DevicePerformance.isReduced` (`apps/app/lib/services/device_performance.dart`) **ou**
  `MediaQuery.disableAnimationsOf(context)`. `durationFor(context)` devolve zero quando reduzido.

Tokens de movimento (use estes em tela nova): grupo `movimento*` de `HeisucaBase`, aprovado em 10/11/2026 —
toque 120, troca 180 (também o esmaecido de "reduzir movimento"), cartão 260, tela 320, longe 420 (arte do cartão vira
o fundo do título), tema 520 (troca de tema em círculo), escada 30 (atraso entre itens de lista); curvas
`movimentoCurvaEntra` Cubic(0.05, 0.7, 0.1, 1), `movimentoCurvaSai` Cubic(0.3, 0, 0.8, 0.15) e
`movimentoCurvaPadrao` Cubic(0.2, 0, 0, 1). O grupo antigo `tempo*` (120/200/320) e `curva*` segue para o que já usa.

`HeisucaMotion` (300/400/200) ainda não usa esses tokens. Não "conserte" isso de passagem numa tela: é mudança à
parte, decidida pelo mantenedor.

## 6. Foco — `apps/app/lib/focus/focus_theme.dart` (`FocusTheme`)

- Escala do foco = `HeisucaBase.focoEscalaTv` (1,06), também no cartão cheio e no controle do player.
- Borda = `HeisucaBase.focoBorda` (3); raio padrão 8.
- Brilho do foco: desfoque interno 18, externo 34, espalhamento 1,5. É o **único** brilho permitido no app: serve
  para achar o foco a 3 m na TV. Não copiar esse brilho para cartão, botão ou fundo.
- A cor do anel vem do `focusRing` da paleta (= `temaCorFoco`): opaco, ≥ 3:1 no fundo e na superfície.

## 7. Tokens base gerados — `apps/app/lib/heisuca/theme/heisuca_base.dart`

Arquivo gerado: não editar à mão.

| Grupo | Tokens |
| --- | --- |
| Espaço | `espaco1` 4, `espaco2` 8, `espaco3` 12, `espaco4` 16, `espaco6` 24, `espaco8` 32, `espaco12` 48 |
| Raio | `raioPequeno` 6, `raioMedio` 12, `raioGrande` 20, `raioTotal` 999, `raioSelo` 0,1 (fração do lado) |
| Tamanho de texto | `tamanhoLegenda` 12, `tamanhoPequeno` 14, `tamanhoTexto` 16, `tamanhoSubtitulo` 20, `tamanhoTitulo` 28, `tamanhoDestaque` 40, `tamanhoTvTexto` 24, `tamanhoTvTitulo` 48 |
| Peso | `pesoFino` 250, `pesoNormal` 400, `pesoMedio` 500, `pesoForte` 600, `pesoNegrito` 700 |
| Família | `fonteTitulo` Inter, `fonteTexto` Inter, `fonteLogotipo` Sora (só o logotipo), `fonteKids` Fredoka, `fonteKanji` Shippori Mincho (selo ≥ 48), `fonteKanjiPequeno` Noto Sans JP 900 (≤ 32) |
| Tempo (antigo) | `tempoToque` 120, `tempoCartao` 200, `tempoTela` 320; curvas `curvaPadrao` Cubic(0.2, 0, 0, 1), `curvaSaida` Cubic(0.3, 0, 1, 1) |
| Movimento | ver seção 5 |
| TV e foco | `espacoTvMargem` 48, `focoBorda` 3, `focoEscalaTv` 1,06 |
| Marca | `marcaKanjiDoSelo` `FFF8F0` (o 炳素華 sobre a cor do selo do tema) |

## 8. Abertos (decisão do mantenedor)

Registre na entrega; não resolva sozinho.

1. `HeisucaMotion` usa as durações do Material (300; 400/200), não os tokens `movimento*`.
2. `DynamicAmbientHalo` (em `heisuca_design_system.dart`) é um widget que pinta um brilho grande e colorido atrás do
   conteúdo. Não tem uso; não usar. A cor do pôster atrás do título já existe por outro caminho
   (`apps/app/lib/design/cor_poster/`).
