# Modelo de documento de tela

Estrutura adaptada do formato DESIGN.md (awesome-design-md; ver FONTE.md). Só a estrutura foi aproveitada: o conteúdo
é do Heisuca. Um documento por tela nova ou refeita, curto (uma ou duas páginas), escrito **antes** do código e
guardado junto da tela ou em `docs/`.

Regras do documento:
- Cite **token pelo nome** (`accent`, `surfaceHigh`, `titleHero`, `raioMedio`, `tempoCartao`), nunca hex nem número
  solto. Falta token: escreva "falta token para X (usei Y)".
- Conteúdo de exemplo plausível e marcado como exemplo; nenhum número inventado como se fosse real.
- Toda decisão que é do mantenedor fica marcada como pendência, não decidida no documento.

---

```markdown
# <Nome da tela>

## Visão geral
- Assunto e tarefa principal (uma frase): o que a pessoa vem fazer aqui.
- Público: adulto, infantil ou os dois.
- Onde existe: celular, tablet, site, desktop, TV (Flutter), TV (Enact).
- O momento memorável da tela (um só).

## Cores
| Papel nesta tela | Token |
| --- | --- |
| Fundo | `background` |
| Superfície dos blocos | `surface` / `surfaceHigh` |
| Ação principal | `action` / `onAction` |
| Acento (estado ativo) | `accent` |
| Texto secundário | `textMuted` |
| Foco | `focusRing` |
Temas conferidos: Shikkoku, Hisui, um infantil; TV se existir lá.

## Tipografia
| Elemento | Estilo |
| --- | --- |
| Título do item | `titleHero` |
| Título de seção | `titleSection` |
| Sinopse | `bodySynopsis` |
| Metadados | `bodyMetadata` |
| Tempo e progresso | `tabularTimestamp` |

## Layout
- Conceito em uma frase e rascunho em ASCII.
- Alinhamento; largura máxima (site e desktop); espaços pela escala (`espaco4`, `espaco6` …).
- Como fica em 390 px, com zoom de 200 % e em 2560 px.

## Profundidade
- Onde há sombra (`cardShadow`) e onde não há; véus sobre arte (`heroVeil`, `topVeil`).

## Formas
- Raios usados (`raioPequeno`, `raioMedio`, `raioGrande`, cartão, pílula) e onde.

## Componentes
- Lista dos componentes, cada um com os estados: normal, foco, pressionado, desabilitado, carregando, erro, vazio.
- Componentes que já existem e serão reaproveitados (caminho no código).

## Movimento
- O único momento de movimento: o que se move, token de tempo e curva.
- Com movimento reduzido: o que vira corte seco ou troca de opacidade.

## Texto
- Textos da tela (botões, vazio, erro), em português do Brasil, com o mesmo verbo do começo ao fim.

## TV
- Foco inicial, ordem do D-pad, para onde vai o Voltar, como o foco é restaurado.
- O que some ou muda (sem hover, sem blur, texto ≥ `tvTexto`, margem `espacoTvMargem`).

## Infantil
- Tema (Ichigo ou Sorairo), fonte `fonteKids`, o que fica bloqueado ou escondido.

## Aparelho fraco
- O que desliga quando `HeisucaMotion.reduced` é verdadeiro; limites de imagem e de itens montados.

## Pendências
- Decisões que são do mantenedor e tokens que faltam.
```
