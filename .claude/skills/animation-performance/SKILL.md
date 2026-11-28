---
name: animation-performance
description: Diagnostica animação que trava ou perde quadros no Heisuca (site, TV Enact, desktop Tauri e app Flutter) e aponta a causa antes de mexer no código — propriedade cara, thread principal ocupada, re-render por quadro, blur/filtro, variável CSS herdada, `will-change`. Usar quando disserem "a animação engasga", "trava", "está pesado", "perde quadro", "jank", "lento na TV", "lento no aparelho fraco", ou ao escolher qual propriedade animar e se vale CSS ou JS. Curva e duração ficam na skill `identidade-heisuca`.
license: MIT (texto completo em LICENSE)
---

# Desempenho de animação

Skill de diagnóstico. Faz uma coisa só: fazer o movimento caber em cada quadro. Não escolhe curva nem duração (isso é
da `identidade-heisuca`) nem julga se o movimento deve existir (isso é da `frontend-design`). A pergunta aqui nunca é
"está bonito?", e sim "cada quadro termina a tempo?".

## Por que importa

A mesma animação, com a mesma curva e a mesma duração, a 30 quadros por segundo não passa a sensação que deveria.
Desempenho não é polimento de última hora; é o que deixa o movimento bom ser percebido.

## Postura

Trabalhe como quem já levou gaveta, aviso e grade de pôsteres para aparelho real e já caiu em cada armadilha abaixo. O
computador de quem desenvolve é o aparelho menos representativo em que a animação vai rodar. No Heisuca a régua é o
**aparelho fraco**: TV (Tizen/webOS), Android TV de entrada, celular intermediário.

Dois erros, e o primeiro é pior:

1. **"No meu computador está liso."** Máquina rápida esconde quase tudo desta skill. Em tela de 120 Hz o orçamento é
   metade do que parece.
2. **Espalhar `will-change` (ou `RepaintBoundary`) e chamar de resolvido.** É o último passo, não o primeiro. Quase
   todo travamento é propriedade errada ou thread ocupada, e nenhum dos dois se resolve assim.

## Regras fixas

1. **Diagnóstico antes de editar.** Primeiro liste o que anima e nomeie a causa provável; só depois proponha mudança.
   Cada correção diz qual das causas abaixo ela ataca. "Pus `will-change`, parece melhor" não é diagnóstico.
2. **`transform` e `opacity` por padrão** (no Flutter, `Transform`/`FadeTransition`/`ScaleTransition`/
   `SlideTransition`). Qualquer outra coisa precisa de motivo.
3. **Nunca concluir "está bom" a partir de máquina rápida.** Diga o que foi conferido no código e o que precisa de
   gravação em aparelho real. Nenhuma correção daqui é garantia; é a causa mais provável até a medição confirmar.
4. **Nunca `transition: all`.** Liste as propriedades. `all` anima o que mudar depois, inclusive layout.
5. **Correção antes de otimização incerta.** Aceleração por hardware é algo que o navegador *pode* conceder; qual
   propriedade se anima é algo que você controla. Gaste o esforço no segundo.
6. **Não atualizar dependência por conta própria.** Se a causa for versão de biblioteca, aponte a versão e o ganho
   esperado no relatório como sugestão; atualizar é decisão de quem mantém (o lockfile não muda nesta skill).
7. **TV é estática por padrão.** Blur, `backdrop-filter`, `filter`, sombra animada, paralaxe e animação contínua de
   fundo são risco na TV mesmo quando parecem leves no computador. O que se mexe na TV é o foco (escala e borda) e a
   troca de tela.

## Tabela de sintomas

Comece por aqui. Ache o que a pessoa está vendo e leia a seção correspondente.

| Sintoma | Primeira suspeita |
| --- | --- |
| Animação engasga | Animar `transform`/`opacity`, não `width`/`height`/`top`/`margin` |
| Sombra animada picota | Não animar `box-shadow`; esmaecer uma camada de sombra pronta (opacity) ou `drop-shadow()` medido |
| Trava só ao navegar ou carregar | Tirar a animação da thread principal (CSS ou WAAPI) |
| Animação feita à mão perde quadro (React) | Escrever em `ref.current.style`, não em estado |
| Arrastar piora quando a lista cresce | Parar de animar variável CSS herdada; aplicar `transform` direto |
| Blur pesa (Safari, TV) | Na TV, tirar; na web, manter o blur animado abaixo de 20 px (2–5 px bastam) |
| Propriedades inesperadas animam | Trocar `transition: all` por propriedades explícitas |
| Elemento pula 1 px no início ou fim | `will-change: transform`, só depois de ver o pulo |
| Flutter: grade rola mal com pôster | Imagem decodificada no tamanho do cartão (`cacheWidth`), `BackdropFilter` dentro do item |
| Flutter: animação refaz a árvore toda | `setState` no topo; usar `AnimatedBuilder` com `child` fixo |

## O orçamento do quadro

60 quadros por segundo dão **16,7 ms** por quadro; em 120 Hz, **8 ms**. Projete para o número menor. Um recálculo de
layout numa página complexa pode passar de 100 ms: não é um quadro perdido, é uma dúzia.

Duas coisas decidem se cabe:

1. **O que se anima**: quanto trabalho cada quadro custa.
2. **Onde roda**: se esse trabalho pode ser bloqueado pelo resto da página.

## O que se anima (web, TV, desktop)

O navegador faz até três etapas: **layout** (tamanho e posição), **pintura** (desenhar em camadas) e **composição**
(juntar as camadas na tela). Cada propriedade entra numa delas, e o custo muda uma ordem de grandeza:

| Nível | Propriedades | Custo |
| --- | --- | --- |
| Só composição | `transform`, `opacity` | O mais barato; vira camada própria |
| Pintura + composição | `box-shadow`, `border-radius`, `color`, `background`, `filter` (fora do Chrome) | Redesenha a cada quadro |
| Layout + pintura + composição | `width`, `height`, `padding`, `margin`, `top`, `left`, `border-width` | O mais caro; um elemento que cresce move os vizinhos |

**Descer de nível:**

| Em vez de | Anime |
| --- | --- |
| `width` / `height` / `padding` para crescer | `scale()` |
| `top` / `left` / `margin` para mover | `translate()` (porcentagem é relativa ao próprio elemento) |
| trocar `display` / `visibility` | `opacity`, e `visibility: hidden` ao terminar, para parar de receber clique |
| `box-shadow` | uma camada com a sombra pronta, esmaecida por `opacity` (ou `drop-shadow()`, medindo) |

Duas consequências:

- **Animação de layout nem sempre perde quadro** (elemento absoluto, poucos filhos). Mas quando `scale()` dá o mesmo
  visual, só ele não regride num aparelho mais lento. Prefira.
- **Layout move o que não devia.** Animar o `margin-left` de uma barra lateral empurra o conteúdo ao lado a cada
  quadro; `translateX` não.

## Onde roda

**JavaScript roda sempre na thread principal.** Animação por `requestAnimationFrame` disputa com tudo o que a página
faz; com a thread ocupada, o quadro atrasa.

| Motor | Thread |
| --- | --- |
| JS + `requestAnimationFrame` (GSAP, animação de layout do Motion) | Principal, sempre |
| Web Animations API (`element.animate()`) | Pode ser acelerada |
| Transição e keyframes de CSS | Pode ser acelerada |

Aceleradas com confiança: `transform` e `opacity`. Ganhando suporte: `filter`, `clip-path`, `background-color` — e na
TV, com motor de navegador antigo, conte só com as duas primeiras.

**O padrão a vigiar é movimento que toca enquanto a página trabalha pesado**: troca de rota, indicador de aba durante a
navegação, qualquer coisa junto de busca de dados ou hidratação. Passar essa animação para CSS costuma resolver.

**Aceleração é melhoria progressiva.** O navegador pode recusá-la em silêncio, e as condições mudam entre versões. Isso
não é motivo para abandonar `translateY(100%)`: porcentagem é a escolha certa para elemento de tamanho desconhecido
(gaveta, aviso), e correção vale mais que otimização incerta.

**Biblioteca de animação (Motion/Framer Motion).** Os atalhos `x`/`y`/`scale` só são acelerados a partir de certa
versão; em versão antiga, a forma `transform: "translateX(...)"` é acelerada. Confira a versão no `package.json` do
alvo e anote no relatório; não atualize (regra 6). Em qualquer versão ficam na thread principal: animação de layout
(`layout`, `layoutId`), `onUpdate`, inércia e valores movidos a cada quadro (arrasto, `useTransform`).

## React: não animar por estado

Biblioteca de animação anima por fora do ciclo de render. A armadilha é a animação feita à mão que chama `setState` a
cada quadro: o componente renderiza a cada 16,7 ms e só o render estoura o orçamento.

```jsx
// Perde quadro: um re-render por quadro
setY(proximoY);

// Liso: sem re-render
ref.current.style.transform = `translateY(${proximoY}px)`;
```

Procure atualização de estado dentro de `requestAnimationFrame`, `pointermove`, `scroll` ou arrasto. Na TV Enact vale
o mesmo para o estado que acompanha o foco: mudar o foco não deve re-renderizar a fileira inteira.

## Duas armadilhas que parecem certas

Ambas usam `transform` e ainda assim perdem quadro.

**Variável CSS herdada.** Escrever a distância do arrasto numa variável CSS que o `translateY()` lê força o recálculo
de estilo de todos os descendentes, a cada quadro. Quanto mais conteúdo, pior.

```js
// Recalcula o estilo de cada descendente, a cada quadro
const style = { "--distancia": `${arrasto}px` };

// Só mexe neste elemento
const style = { transform: `translateY(${arrasto}px)` };
```

Suspeite disso sempre que uma animação de `transform` piora conforme o conteúdo cresce.

**Blur.** `filter: blur()` e `backdrop-filter` ficam caros rápido, sobretudo no Safari e na TV. Na web, blur animado
abaixo de 20 px; 2–5 px bastam para suavizar uma transição. Na TV, sem blur (regra 7).

## `will-change`

O navegador pode passar a animação da CPU para a GPU no meio do caminho, e essa passagem pode deslocar o elemento em
1 px no início ou no fim. `will-change` promove o elemento antes, e a passagem não acontece:

```css
.gaveta {
  will-change: transform;
}
```

**Só depois de ver o pulo ou medir quadro perdido.** O navegador já promove o que anima `transform`/`opacity`; no
caminho comum não faz nada, e cada camada promovida gasta memória de GPU (escassa na TV). Ponha no elemento que anima,
nunca em `*` nem em contêiner grande. Onde vale é pintura cara (elemento grande com blur ou filtro): promova e mantenha
a camada pequena.

## Flutter (app em `apps/app`)

O mesmo raciocínio, com outros nomes. O Flutter tem a thread de UI (build, layout, pintura em Dart) e a de raster
(GPU); quadro perdido aparece numa das duas.

- **Movimento reduzido e aparelho fraco.** `HeisucaMotion.reduced(context)` (em `lib/heisuca/heisuca_motion.dart`)
  junta `DevicePerformance.isReduced` (em `lib/services/device_performance.dart`) com a preferência de acessibilidade.
  Animação nova consulta isso; no modo reduzido, troque por corte ou esmaecimento curto, e desligue paralaxe e blur.
- **Propriedade barata.** `FadeTransition`, `ScaleTransition`, `SlideTransition` e `Transform` não refazem layout.
  `AnimatedContainer` mudando largura, altura ou padding, e `AnimatedSize`, refazem layout a cada quadro — mesmo
  raciocínio do `width` da web.
- **`Opacity` e `ClipRRect` animados** podem forçar camada extra (`saveLayer`). Prefira `FadeTransition` e recorte
  fixo.
- **Rebuild por quadro.** `setState` no topo da tela dentro de um `AnimationController.addListener` refaz a árvore toda.
  Use `AnimatedBuilder`/`*Transition` com o `child` que não muda passado por fora.
- **Blur.** `BackdropFilter` e `ImageFilter.blur` dentro de item de lista ou de grade custam por item e por quadro.
  Vários widgets do app já usam (cartão de mídia, cartão de episódio, menus): ao mexer neles, confira se o blur some no
  modo reduzido e na TV.
- **Imagem.** Pôster decodificado no tamanho original e reduzido na tela pesa na rolagem. Decodifique perto do tamanho
  do cartão (`cacheWidth`/`ResizeImage`).
- **`RepaintBoundary`** isola a repintura de algo que anima muito ao lado de algo estático. Como o `will-change`: só
  depois de medir, e não em cada item.
- **Medir.** `flutter run --profile` no aparelho real, o *Performance overlay* e a aba Performance do DevTools mostram
  qual thread estoura. Modo debug não serve para medir. Sugira o comando; quem roda decide.

## Fluxo

### Fase 1: achar o que anima

Liste toda animação no escopo com motor e propriedades:

| Elemento | Motor | Propriedades | Toca durante |
| --- | --- | --- | --- |
| Indicador da aba | `motion/react` `layoutId` | layout | troca de rota |
| Gaveta | transição CSS | `transform` | arrasto |
| Cartão em foco (TV) | transição CSS | `all` | navegação por setas |
| Cabeçalho da série (app) | `AnimatedContainer` | altura | rolagem |

Expanda `transition: all` e os atalhos da biblioteca no que de fato animam.

### Fase 2: diagnosticar

Desça esta lista, ordenada pela frequência de cada causa:

1. **Quais propriedades animam?** Tudo que não é `transform`/`opacity` é o primeiro suspeito: layout primeiro, depois
   `box-shadow`, `border-radius` e `filter`, que não parecem layout e passam despercebidos.
2. **O travamento coincide com a página ocupada?** Navegação, busca, hidratação, tarefa longa. Passe para CSS ou WAAPI.
3. **Há re-render por quadro?** Estado em rAF, ponteiro, rolagem ou foco; no Flutter, `setState` no topo.
4. **Piora conforme o conteúdo cresce?** Variável CSS herdada, ou nós demais animando juntos.
5. **Há blur ou filtro animado?** Acima de 20 px na web; qualquer um na TV; `BackdropFilter` em item de lista.
6. **Versão da biblioteca de animação** explica o caso? Anote como sugestão (regra 6).
7. **Ainda pula ou engasga?** Só agora `will-change: transform` (ou `RepaintBoundary`) no elemento que anima.

Confirme com gravação, não com impressão: na web, o painel Performance do DevTools (quadros perdidos, tarefas longas) e
o painel Animations para desacelerar; na TV e no celular, depuração remota no aparelho. Limitar a CPU no computador
imita CPU lenta, não GPU fraca nem pouca memória.

### Fase 3: relatório

Para cada achado:

```
**[Elemento]**: `caminho/arquivo:42`
Causa: [qual das causas acima]
Antes: `transition: all 200ms` (anima `padding`, dispara layout)
Depois: `transition: transform 200ms` com `scale(0.97)`
Conferido: no código / precisa de gravação no aparelho
```

Ordene pelo custo: layout antes de pintura, thread ocupada antes de ociosa. Então pare. Aplique as correções só quando
pedirem.
