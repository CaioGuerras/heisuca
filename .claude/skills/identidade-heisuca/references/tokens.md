# Tokens do Heisuca (app Flutter, `master`)

Valores copiados do código em 28/11/2026. **O código vale**: antes de usar um valor daqui numa decisão, abra o arquivo
de origem e confira. Os caminhos são relativos à raiz do repositório.

No widget, a cor vem de `Theme.of(context)` (o `ColorScheme`) ou da `CgflixPalette` ativa, nunca da constante hex.
Os hex abaixo servem para conferir contraste e para o documento de tela.

## 1. Paleta em uso — `apps/app/lib/cgflix/cgflix_palette.dart`

As constantes `heisucaShikkoku*`, `heisucaHisui*` e `heisucaTv*` alimentam os `ColorScheme` e as `CgflixPalette`
estáticas. Os identificadores de variante do enum `CgflixThemeVariant` são históricos (o comentário do arquivo diz que
eles preservam preferências antigas); use os nomes de tema abaixo no texto e o identificador só no código.

| Papel (campo) | Shikkoku (escuro) | Hisui (claro) | Ichigo (infantil) | Sorairo (infantil) | TV (`CgflixPalette.tv`) |
| --- | --- | --- | --- | --- | --- |
| `background` | `17151C` | `DAF1DE` | `FFF5F3` | `F1F7FD` | `111522` |
| `surface` | `292531` | `FFFFFF` | `FFFFFF` | `FFFFFF` | `1E263B` |
| `surfaceHigh` | `45404F` | `EBF7EE` | `FDE4E6` | `E1ECF8` | `303D59` |
| `accent` | `C7BBD4` | `235347` | `D62D45` | `1F6FC5` | `BAC6D9` |
| texto (`onSurface` do esquema) | `E2DDE7` | `051F20` | — | — | `DCE3EF` |
| `textMuted` | `AAA2B3` | `163832` | `6B4C52` | `4A5E73` | `98A9C4` |
| `focusRing` | `E2DDE7` | `235347` | `D62D45` | `1F6FC5` | `DCE3EF` |
| `divider` | `E2DDE7` a 8 % | `0B2B26` a 12 % | `F2C9CE` | `C4D6EA` | `DCE3EF` a 8 % |
| `danger` | `D96B6B` | `B53D3D` | `BA1A1A` | `BA1A1A` | `D96B6B` |

Outras constantes do arquivo: `heisucaShikkokuSurface3` `5B5465`, `heisucaHisuiDarkCanvas` `051F20`,
`heisucaHisuiDarkSurface` `0B2B26`, `heisucaHisuiDarkSurface2` `163832`, `heisucaHisuiDarkSurface3` `235347`,
`heisucaHisuiAccent` `8EB69B`, `heisucaTvSurface3` `3D4B6A`, `heisucaTvDetail` `536684`.

Campos da `CgflixPalette` que já cobrem casos comuns (use em vez de criar cor): `accentSoft`, `action`/`onAction`,
`progress`/`progressTrack`, `heroVeil`/`topVeil`/`sheetVeil` (véus sobre arte), `glass`/`glassBorder`/`onGlass`,
`chipSelected`, `pressed`/`hovered`/`focused`, `secondaryAction`, `photoButton` (botão sobre foto), `badge`/`onBadge`
(selos Dublado/Legendado e situação do pedido), `success`/`danger`, `rankStroke` (Top 10), `cardShadow`.

- `cardShadow` é a única sombra de cartão: preto a 8 %, desfoque 12, deslocamento vertical 4 (nos temas que têm
  sombra). Não crie outra.
- `glass` existe para controle **sobre foto ou vídeo**; não use vidro como enfeite em superfície lisa.
- O degradê `brandArc`/`brandPlay` e o brilho `brandGlow`/`brandShine` são só do emblema animado.

## 2. Tema Material e marca — `apps/app/lib/heisuca/heisuca_theme.dart`, `heisuca_brand_colors.dart`

- `HeisucaTheme.roxoSelo` `C82B3D`: vermelho carmim do carimbo (o nome é antigo).
- `ColorMapper` da marca: palavra → texto, tinta → `onAction`, preenchimento → acento; infantil mantém o SVG original.

Raios em uso no tema do app: cartão 18, pílula 999, campo 14, ícone em squircle 16. Erro `D96B6B` (escuro).

## 3. Tipografia em uso — `apps/app/lib/heisuca/heisuca_design_system.dart` (`HeisucaTypography`)

| Estilo | Família | Peso | Tamanho / altura | Tracking |
| --- | --- | --- | --- | --- |
| `displayCinematic` | Sora | 700 | 34 / 1,15 | −0,85 |
| `titleHero` | Sora | 600 | 24 / 1,20 | −0,36 |
| `titleSection` | Sora | 500 | 18 / 1,25 | −0,18 |
| `bodySynopsis` | Inter | 400 | 15 / 1,5 | — |
| `bodyMetadata` | Inter | 500 | 13 / 1,35 | +0,13 |
| `labelBadge` | Inter | 600 | 10,5 | +0,74 |
| `tabularTimestamp` | Inter | 500 | 12,5 | algarismos tabulares |

Confira no arquivo a cor de cada estilo: alguns trazem cor fixa do Shikkoku; num tema claro, a cor vem do tema.

## 4. Movimento em uso — `apps/app/lib/heisuca/heisuca_motion.dart` (`HeisucaMotion`)

- `duration` = `Durations.medium2` (300 ms); `curve` = `Easing.standard`.
- `sheetStyle`: abre com `Durations.medium4` (400) e `Easing.emphasizedDecelerate`; fecha com `Durations.short4`
  (200) e `Easing.emphasizedAccelerate`; sem animação quando reduzido.
- `reduced(context)` = `DevicePerformance.isReduced` (`apps/app/lib/services/device_performance.dart`) **ou**
  `MediaQuery.disableAnimationsOf(context)`. `durationFor(context)` devolve zero quando reduzido.

## 5. Foco em uso — `apps/app/lib/focus/focus_theme.dart` (`FocusTheme`)

- Escala do foco 1,02; cartão cheio 1,03; controle do player 1,12; borda 2,5; raio padrão 8.
- A cor do anel vem do `focusRing` da paleta (comentário do arquivo: opaco, ≥ 3:1 no fundo e na superfície).

## 6. Tokens base gerados — `apps/app/lib/heisuca/theme/heisuca_base.dart`

Arquivo gerado: não editar à mão.

| Grupo | Tokens |
| --- | --- |
| Espaço | `espaco1` 4, `espaco2` 8, `espaco3` 12, `espaco4` 16, `espaco6` 24, `espaco8` 32, `espaco12` 48 |
| Raio | `raioPequeno` 6, `raioMedio` 12, `raioGrande` 20, `raioTotal` 999, `raioSelo` 0,1 (fração do lado) |
| Tamanho de texto | `legenda` 12, `pequeno` 14, `texto` 16, `subtitulo` 20, `titulo` 28, `destaque` 40, `tvTexto` 24, `tvTitulo` 48 |
| Peso | 250, 400, 500, 600, 700 |
| Família | `fonteTitulo` Sora, `fonteTexto` Inter, `fonteKids` Fredoka, `fonteKanji` Shippori Mincho (selo ≥ 48), `fonteKanjiPequeno` Noto Sans JP 900 (≤ 32) |
| Tempo | `tempoToque` 120, `tempoCartao` 200, `tempoTela` 320 |
| Curva | `curvaPadrao` Cubic(0.2, 0, 0, 1), `curvaSaida` Cubic(0.3, 0, 1, 1) |
| TV e foco | `espacoTvMargem` 48, `focoBorda` 3, `focoEscalaTv` 1,06 |
| Marca | `marcaKanjiDoSelo` `FFF8F0` (o 炳素華 sobre a cor de selo do tema) |

## 7. Cores geradas por tema — `apps/app/lib/heisuca/theme/temas/tema_*.dart`

Arquivos gerados. Campos: `temaCorFundo`, `temaCorSuperficie`, `temaCorTexto`, `temaCorTexto2`, `temaCorPrimaria`,
`temaCorAcento`, `temaCorBotaoFundo`, `temaCorBotaoTexto`, `temaCorFoco`, `temaCorSelo`, `temaFonteTitulo`.

| Tema | Fundo | Superfície | Texto | Texto 2 | Primária | Acento | Botão (fundo) | Foco | Selo | Título |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Shikkoku | `0E0B14` | `1A1424` | `F4F1FA` | `A99FBB` | `9D74FF` | `C4B5FD` | `7444E0` | `9D74FF` | `8155E3` | Sora |
| Hisui | `F7F3EC` | `FFFDF8` | `1C2421` | `55625D` | `047857` | `065F46` | `047857` | `047857` | `05805C` | Sora |
| Shinju | `F6F3EE` | `FFFFFF` | `1E1B18` | `5E574E` | `7A6A55` | `856529` | `7A6A55` | `7A6A55` | `7A6A55` | Sora |
| Ichigo | `FFF5F3` | `FFFFFF` | `2B1B1E` | `6B4C52` | `D62D45` | `24803A` | `D62D45` | `D62D45` | `D62D45` | Fredoka |
| Sorairo | `F1F7FD` | `FFFFFF` | `14263A` | `4A5E73` | `1F6FC5` | `8A5F00` | `1F6FC5` | `1F6FC5` | `1F6FC5` | Fredoka |

Texto do botão: `FFFFFF` em todos.

## Pendências conhecidas (decisão do mantenedor)

Registre na entrega; não resolva sozinho.

1. **Duas fontes de cor.** Os temas gerados (seção 7) não são usados fora de `apps/app/lib/heisuca/theme/`; as telas
   usam a paleta da seção 1, com valores diferentes (o Shikkoku gerado é violeta mais saturado, o em uso é violeta
   acinzentado; o Hisui gerado é claro creme, o em uso é verde-menta claro).
2. **Shinju** existe nos gerados e tem selo e ícone em `assets/heisuca/`, mas não tem `CgflixPalette` nem variante no
   enum.
3. **TV**: a paleta em uso é azul escura (um tema só); nenhum tema gerado é azul escuro.
4. **Foco**: `FocusTheme` usa escala 1,02–1,03 e borda 2,5; os gerados dizem `focoEscalaTv` 1,06 e `focoBorda` 3.
   O `FocusTheme` também desenha brilho com desfoque grande (halo), e a seção 3 da skill recusa halo.
5. **Movimento**: `HeisucaMotion` usa as durações do Material (300; 400/200), não `tempoToque`/`tempoCartao`/
   `tempoTela`.
6. `DynamicAmbientHalo` (em `heisuca_design_system.dart`) existe mas não é usado fora do arquivo; não usar sem decisão.
