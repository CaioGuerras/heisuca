---
name: frontend-design
description: Direção visual intencional ao criar tela nova ou refazer uma existente no Heisuca (app Flutter, site, TV Enact, desktop Tauri) — paleta, tipografia, layout, movimento e texto da interface, sem cara de modelo pronto. Usar quando pedirem "desenha a tela", "cria a interface", "refaz o visual", "deixa mais bonito", "proposta de layout", "nova página", "hero", ou antes de escrever o código de uma tela que ainda não tem desenho aprovado.
license: Apache-2.0 (texto completo em LICENSE.txt)
---

# Design de interface

Trabalhe como o líder de design de um estúdio conhecido por dar a cada cliente uma identidade visual própria. Faça
escolhas deliberadas de paleta, tipografia e layout para **este** pedido, e não as escolhas padrão que serviriam para
qualquer página.

## Ordem de precedência (vale antes de tudo)

1. **O pedido do mantenedor**, nas palavras dele. Se ele fixa uma direção visual, siga exatamente.
2. **A identidade do Heisuca** (skill `identidade-heisuca`): temas, tokens, fontes, selo, regras de TV. A identidade
   aprovada vale mesmo quando lembra um dos padrões genéricos listados abaixo (por exemplo, fundo quase preto com um
   acento só). Não troque um token aprovado por "ousadia".
3. **Esta skill**: só para os eixos que o pedido e a identidade deixam livres (composição de uma tela nova, hierarquia,
   ritmo, texto, o momento memorável da tela).

Ousadia que contraria os itens 1 ou 2 não é ousadia; é regressão.

## Partir do assunto

Se o pedido não diz qual é o assunto da tela, defina você: um assunto concreto, o público e a tarefa principal da tela.
**Proponha e siga**, registrando a suposição na entrega (não pare para perguntar). No Heisuca o assunto quase sempre é
o acervo: pôster, fundo, sinopse, temporada, episódio, progresso. As escolhas visuais próprias vêm do assunto — a área
infantil (temas claros, Fredoka) é muito diferente da tela de detalhes de um filme adulto. Use conteúdo real do acervo
ou de um item de exemplo plausível do começo ao fim.

## Princípios

**Abertura.** Na web, o topo (hero) é o que a pessoa vê primeiro. Abra com a coisa mais característica do assunto, na
forma mais adequada: arte do título, trailer, um número, uma ação. Número grande + rótulo pequeno + estatísticas +
gradiente é o tratamento padrão; use só se for de fato o melhor.

**Tipografia carrega a personalidade.** Uma ou duas famílias; se forem duas, bem distintas. No Heisuca as famílias já
estão decididas pela identidade; aqui a escolha é de escala, peso, largura e espaçamento, com uma escala clara (a
referência é *The Elements of Typographic Style*). Quando o texto é título ou elemento visual, o tratamento tipográfico é
parte ativa do desenho, não só um veículo neutro.

**Medida de linha** abaixo de 80 caracteres por padrão. Serifada aceita linha um pouco mais longa e pede entrelinha um
pouco maior que a sem serifa.

**Evite** estes tratamentos padrão (são os sinais mais comuns de página gerada):
- destacar uma única palavra do título em itálico, negrito ou outra cor;
- rótulo inteiro em maiúsculas;
- rótulo tipográfico desnecessário acima do conteúdo.

**Estrutura visual é informação.** Contorno, borda, numeração, sobretítulo, divisória e rótulo dizem algo sobre o
conteúdo; não são enfeite. Numeração (01 / 02 / 03) só quando o conteúdo é de fato uma sequência (passo a passo,
linha do tempo). Temporada e episódio são sequência; uma grade de categorias não é.

**Movimento que a pessoa não pediu**: pouco e deliberado, só para chamar atenção. Um momento orquestrado (uma entrada
da tela, uma revelação) funciona melhor que efeitos espalhados; esmaecer-e-subir em cada seção e transição de hover em
cada cartão é o padrão genérico. Movimento que responde a uma ação (abrir, expandir, confirmar) é bem-vindo quando
mostra o que mudou. Tempos e curvas: skill `identidade-heisuca`. Diagnóstico de travamento: skill
`animation-performance`.

**TV (Enact).** Efeito estático por padrão: sem blur, sem filtro, sem paralaxe, sem animação contínua no fundo. O que
se mexe na TV é o foco (escala e borda) e a troca de tela. Nada pode depender de hover. Só temas escuros.

**Texto.** Muitas vezes o pedido não traz o texto real e cabe a você escrevê-lo. Texto pode deixar a tela com cara de
modelo tanto quanto o desenho. Ver a seção "Texto na interface".

## Processo: planejar, conferir com o pedido, construir, criticar

Para calibrar: design gerado por IA hoje se agrupa em alguns traços.
1. fundo creme quente (perto de #F4F1EA) com serifada de alto contraste no título e acento terracota (perto de
   #D97757 — o acento da própria interface do Claude, por isso num pedido de cliente é um sinal de IA);
2. fundo quase preto com um único acento verde-ácido ou vermelhão;
3. layout de jornal: fios finos, zero raio de borda, colunas densas;
4. o kit de cartões de SaaS: conteúdo picado em cartões arredondados iguais, um raio só para tudo sem hierarquia, a
   mesma sombra cinza suave (rgba(0,0,0,.1)) em cada um e gradientes de enfeite;
5. o cromo de modelo que aparece em qualquer assunto: sobretítulo em MAIÚSCULAS espaçadas acima de todo título; metadados
   unidos por ponto médio ('A · B · C'); rótulos no formato 'PALAVRA — fragmento'; quase preto (#0B0B0B, #111) no
   lugar do preto; fonte monoespaçada em rótulo pequeno; '→' no fim de link e botão.

Todos são legítimos em algum pedido, mas são padrões e não escolhas. Onde o pedido ou a identidade do Heisuca fixam a
direção, siga — inclusive quando caem num desses traços (a linha de metadados do acervo, por exemplo, pode usar ponto
médio se a identidade usa). Onde um eixo está livre, não gaste essa liberdade num padrão.

Trabalhe em duas passadas.

**1ª — plano curto**, a partir do pedido:
- Cor: os papéis da paleta (4–6 valores com nome). No Heisuca, **use os tokens do tema** (skill `identidade-heisuca`);
  o plano diz qual token faz qual papel nesta tela.
- Tipo: famílias e papéis (já decididos pela identidade; o plano define a escala desta tela).
- Layout: um conceito em uma frase e um rascunho em ASCII; compare duas opções se houver dúvida. Diga o alinhamento
  (esquerda, centro, justificado).
- Princípios: o que torna esta tela própria; qual é o elemento memorável.

**Revisão do plano antes de codar.** Se alguma parte parece o padrão que você faria para qualquer tela parecida (teste
mentalmente um pedido semelhante e veja se chegaria ao mesmo lugar), revise essa parte e diga o que mudou e por quê. Só
depois escreva o código, seguindo o plano revisado.

**Código.** No CSS, cuide da especificidade dos seletores: é fácil gerar classes que se anulam (um seletor de tipo como
`.section` contra um de elemento como `.cta`), sobretudo em padding/margin entre seções. No Flutter, os valores vêm do
tema (`Theme.of(context)` e os tokens do app), nunca de cor ou tamanho soltos no widget.

## Contenção e autocrítica

Gaste a ousadia num lugar só. Um elemento é o memorável; o resto fica quieto e disciplinado; corte o enfeite que não
serve ao pedido. Construa até um piso de qualidade sem anunciá-lo:
- responsivo até o celular (390 px de largura) e com zoom de 200 %;
- foco de teclado e de controle remoto visível;
- movimento reduzido respeitado (no app, `HeisucaMotion.reduced`; na web, `prefers-reduced-motion`);
- contraste acessível e paleta harmônica.

Critique enquanto constrói. Se o ambiente permitir, tire capturas e olhe (skill `webapp-testing` para web; no Flutter, o
teste de widget com golden ou a bancada). O conselho atribuído a Chanel: antes de sair, olhe no espelho e tire um
acessório. Anote numa linha o que já tentou e não funcionou, para a próxima passada não repetir.

## Texto na interface

Palavras aparecem numa tela por um motivo: torná-la mais fácil de entender e usar. São conteúdo do design, não enfeite.
Antes de escrever, pergunte o que a tela precisa dizer e como dizer para ajudar a pessoa a se orientar.

- **Do ponto de vista de quem usa.** Nomeie pelo que a pessoa entende, não pelo jeito que o sistema é feito: a pessoa
  "escolhe a legenda", não "configura a faixa de texto". Descreva o que a coisa é ou faz, sem vender. Específico e
  legível vence esperto.
- **Voz ativa.** O botão diz o que acontece: "Salvar alterações", não "Enviar". A ação mantém o nome no fluxo inteiro:
  o botão "Adicionar à lista" gera o aviso "Adicionado à lista". O vocabulário da interface é a sinalização de quem
  navega; coerência é como a pessoa aprende o caminho.
- **Erro e vazio orientam.** Diga o que deu errado e como resolver, na voz da interface. Erro não pede desculpas e nunca
  é vago. Tela vazia é um convite para agir ("Nenhum título na sua lista. Toque em + num pôster para guardar.").
- **Tom de conversa.** Verbos simples, maiúscula só no início da frase e em nome próprio ("Minha lista", "Continuar
  assistindo"), sem enchimento, tom do público (adulto ou infantil). Cada texto faz um trabalho só.
- **Português do Brasil**, com acentos. Nada de texto interno (nome de ramo, versão de teste, nome de ferramenta) na
  tela de quem usa.
