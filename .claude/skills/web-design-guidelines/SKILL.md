---
name: web-design-guidelines
description: Revisa código de interface web do Heisuca (site, TV Enact, desktop Tauri) contra as Diretrizes de Interface Web (acessibilidade, foco, formulários, animação, tipografia, conteúdo, desempenho, toque, tema, idioma) e lista os achados no formato arquivo:linha. Usar quando pedirem "revisa minha interface", "confere a acessibilidade", "audita o design", "revisa a UX", "confere o site contra boas práticas" ou antes de entregar tela nova do site.
argument-hint: <arquivo-ou-padrão>
---
# Diretrizes de interface web

Revisa arquivos de interface web contra as regras de [references/regras.md](references/regras.md).

## Como funciona

1. Ler [references/regras.md](references/regras.md) antes de cada revisão.
2. Ler os arquivos pedidos. Se o pedido não diz quais, perguntar ao usuário quais arquivos ou padrão revisar.
3. Conferir todas as regras.
4. Entregar os achados no formato `arquivo:linha` descrito no fim das regras.

## Fonte das regras

As regras são uma **cópia fixa**, traduzida e adaptada, guardada junto com a skill. Não buscar regras na rede nem
atualizar a cópia durante a revisão. Atualizar para uma versão nova é decisão do mantenedor: baixar à parte, ler o
diff inteiro e registrar o novo commit e o SHA-256 no `FONTE.md`.

## O que vale para cada alvo

- **Site e desktop Tauri:** todas as seções.
- **TV Enact (React):** todas, menos "Toque e interação". Na TV, o foco é a única forma de navegar: o anel de foco tem
  de aparecer sempre (também no foco por código, não só no `:focus-visible`), e nenhuma ação pode depender de hover.
- **Hidratação** só vale se a página tiver renderização no servidor (SSR).
- O app Flutter em `apps/app` não é HTML. Use as skills `flutter-fix-layout-issues` e `flutter-add-widget-test`.
  Os princípios de conteúdo, texto e acessibilidade continuam valendo como referência.
