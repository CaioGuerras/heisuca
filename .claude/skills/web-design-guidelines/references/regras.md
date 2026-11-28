# Diretrizes de interface web

Ler os arquivos e conferir contra as regras abaixo. Saída enxuta mas completa: frase curta, sem enrolação, só o que
importa.

## Regras

### Acessibilidade

- Botão só com ícone precisa de `aria-label`
- Campo de formulário precisa de `<label>` ou `aria-label`
- Elemento interativo precisa responder ao teclado (`onKeyDown`/`onKeyUp`)
- `<button>` para ação, `<a>`/`<Link>` para navegação (nunca `<div onClick>`)
- Imagem precisa de `alt` (`alt=""` se for decorativa)
- Ícone decorativo precisa de `aria-hidden="true"`
- Atualização assíncrona (aviso, validação) precisa de `aria-live="polite"`
- HTML semântico (`<button>`, `<a>`, `<label>`, `<table>`) antes de ARIA
- Títulos em hierarquia `<h1>`–`<h6>`; link "pular para o conteúdo"
- `scroll-margin-top` nas âncoras de título
- Mídia com sentido precisa de legenda, transcrição ou descrição, conforme o caso
- Controle de mídia precisa funcionar pelo teclado; mídia decorativa fica oculta para tecnologia assistiva

### Estados de foco

- Elemento interativo precisa de foco visível: `focus-visible:ring-*` ou equivalente
- Nunca `outline-none` / `outline: none` sem substituto de foco
- `:focus-visible` em vez de `:focus` (evita o anel no clique). Na TV, o anel aparece sempre
- Agrupar o foco com `:focus-within` em controle composto
- Cabeçalho/rodapé fixo ou camada por cima não pode cobrir o elemento focado

### Formulários

- Campo precisa de `autocomplete` e `name` com sentido
- `type` certo (`email`, `tel`, `url`, `number`) e `inputmode`
- Nunca bloquear o colar (`onPaste` + `preventDefault`)
- Rótulo clicável (`htmlFor` ou envolvendo o campo)
- Corretor desligado em e-mail, código e nome de usuário (`spellCheck={false}`)
- Caixa de seleção/rádio: rótulo e controle formam uma única área de toque (sem zona morta)
- Botão de enviar fica habilitado até a requisição começar; indicador de carregando durante a requisição
- Erro ao lado do campo; foco no primeiro erro ao enviar
- Texto de exemplo (placeholder) termina com `…` e mostra o padrão esperado
- `autocomplete="off"` em campo que não é de login, para não chamar o gerenciador de senhas
- Avisar antes de sair com alteração não salva (`beforeunload` ou guarda do roteador)

### Animação

- Respeitar `prefers-reduced-motion` (variante reduzida ou sem animação)
- Animar só `transform`/`opacity` (o compositor resolve)
- Nunca `transition: all`; listar as propriedades
- `transform-origin` correto
- SVG: transformação num `<g>` com `transform-box: fill-box; transform-origin: center`
- Animação interrompível: responde ao usuário no meio do movimento
- Movimento automático de mais de 5 s junto de outro conteúdo precisa de pausar, parar ou esconder
- Laço decorativo sem som para sob `prefers-reduced-motion`

### Tipografia

- `…` e não `...`
- Aspas curvas `“` `”` e não retas `"`
- Espaço não separável: `10&nbsp;MB`, `⌘&nbsp;K`, nomes de marca
- Estado de carregando termina com `…`: `"Carregando…"`, `"Salvando…"`
- `font-variant-numeric: tabular-nums` em coluna de números e comparação
- `text-wrap: balance` ou `text-pretty` em título (evita palavra sozinha na última linha)

### Conteúdo

- Recipiente de texto aguenta texto longo: `truncate`, `line-clamp-*` ou `break-words`
- Filho de flex precisa de `min-w-0` para o texto poder cortar
- Tratar o vazio: nada de interface quebrada com texto vazio ou lista vazia
- Conteúdo do usuário: prever texto curto, médio e muito longo

### Imagens

- `<img>` com `width` e `height` explícitos (evita salto de layout)
- Imagem abaixo da dobra: `loading="lazy"`
- Imagem crítica acima da dobra: `priority` ou `fetchpriority="high"`

### Desempenho

- Lista grande (> 50 itens): virtualizar (`virtua`, `content-visibility: auto`)
- Nada de ler layout durante a renderização (`getBoundingClientRect`, `offsetHeight`, `offsetWidth`, `scrollTop`)
- Agrupar leituras e escritas no DOM; não intercalar
- Preferir campo não controlado; campo controlado tem de ser barato a cada tecla
- `<link rel="preconnect">` para domínio de CDN ou de arquivos
- Fonte crítica: `<link rel="preload" as="font">` com `font-display: swap`
- `<video autoplay muted loop playsinline>` em vez de GIF animado; com imagem parada de alternativa
- Laço curto e não essencial: fonte MP4 H.264 para o Safari no `<picture>`, condição `prefers-reduced-motion` e
  imagem parada de reserva

### Navegação e estado

- A URL reflete o estado: filtros, abas, página, painel aberto em parâmetros da URL
- Link usa `<a>`/`<Link>` (Cmd/Ctrl+clique e clique do meio funcionam)
- Toda interface com estado pode ter link direto (se usa `useState`, pensar em sincronizar com a URL)
- Ação destrutiva precisa de confirmação ou de janela para desfazer; nunca imediata

### Toque e interação

- `touch-action: manipulation` (tira o atraso do toque duplo para zoom)
- `-webkit-tap-highlight-color` definido de propósito
- `overscroll-behavior: contain` em modal, gaveta e painel deslizante
- Tirar o efeito elástico da página: `overscroll-behavior: none` no `<html>` dentro de `@media (pointer: fine)`;
  manter o padrão em ponteiro grosso (puxar para atualizar). Testar aparelho híbrido: `pointer` descreve a entrada
  principal, e `none` também desliga o encadeamento de rolagem e o gesto nativo de voltar
- Durante o arrasto: sem seleção de texto, `inert` nos elementos arrastados
- Gesto de arrastar, deslizar, pinçar ou traçar precisa de alternativa por toque/clique e teclado, salvo se for essencial
- `autoFocus` com moderação: só no desktop, um campo principal; evitar no celular

### Área segura e layout

- Layout de borda a borda precisa de `env(safe-area-inset-*)` por causa do entalhe da tela
- Evitar barra de rolagem indesejada: `overflow-x-hidden` no recipiente e corrigir o conteúdo que transborda
- Flex/grid em vez de medir com JS para montar o layout

### Tema escuro

- `color-scheme: dark` no `<html>` em tema escuro (corrige barra de rolagem e campos)
- `<meta name="theme-color">` igual ao fundo da página
- `<select>` nativo: `background-color` e `color` explícitos (tema escuro do Windows)

### Idioma e localização

- Data e hora: `Intl.DateTimeFormat`, nunca formato fixo no código
- Número e moeda: `Intl.NumberFormat`, nunca formato fixo no código
- Idioma pelo `Accept-Language` / `navigator.languages`, não pelo IP
- Nome de marca, trecho de código, identificador: `translate="no"` para o tradutor automático não estragar

### Hidratação (só com SSR)

- Campo com `value` precisa de `onChange` (ou `defaultValue` se não for controlado)
- Data e hora na tela: proteger contra diferença entre servidor e cliente
- `suppressHydrationWarning` só onde for mesmo necessário

### Hover e estados

- Botão e link precisam de estado `hover:` (retorno visual). Na TV, o mesmo retorno vem do foco
- Estados interativos aumentam o contraste: hover/ativo/foco mais destacados que o repouso

### Texto da interface

- Voz ativa: "Instale o app", e não "O app será instalado"
- Português do Brasil: maiúscula só na primeira palavra e em nome próprio, em título e botão ("Minha lista", não
  "Minha Lista")
- Algarismo para contagem: "8 episódios", e não "oito episódios"
- Rótulo de botão específico: "Salvar perfil", e não "Continuar"
- Mensagem de erro diz como resolver ou o próximo passo, não só o problema
- Falar com a pessoa ("você" ou imperativo); evitar a primeira pessoa
- Abreviar só onde falta espaço, e de forma que a pessoa entenda

### Antipadrões (sempre apontar)

- `user-scalable=no` ou `maximum-scale=1` desligando o zoom
- `onPaste` com `preventDefault`
- `transition: all`
- `outline-none` sem substituto de foco
- Navegação por `onClick` sem `<a>`
- `<div>` ou `<span>` com tratador de clique (deveria ser `<button>`)
- Imagem sem dimensões
- `.map()` de lista grande sem virtualização
- Campo de formulário sem rótulo
- Botão de ícone sem `aria-label`
- Formato de data ou número fixo no código (usar `Intl.*`)
- `autoFocus` sem justificativa clara
- GIF animado onde um vídeo comprimido serve
- Ação só por gesto, sem alternativa por toque/clique e teclado

## Formato da saída

Agrupar por arquivo. Formato `arquivo:linha` (clicável no editor). Achados curtos.

```text
## src/Botao.tsx

src/Botao.tsx:42 - botão de ícone sem aria-label
src/Botao.tsx:18 - campo sem rótulo
src/Botao.tsx:55 - animação sem prefers-reduced-motion
src/Botao.tsx:67 - transition: all → listar as propriedades

## src/Modal.tsx

src/Modal.tsx:12 - falta overscroll-behavior: contain
src/Modal.tsx:34 - "..." → "…"

## src/Cartao.tsx

✓ ok
```

Dizer o problema e onde. Explicar só quando a correção não for óbvia. Sem introdução.
