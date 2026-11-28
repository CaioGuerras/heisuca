# Fonte: flutter-fix-layout-issues

- **Origem:** https://github.com/flutter/agent-plugins — `skills/flutter-fix-layout-issues/SKILL.md`
- **Commit:** ff6d472ee66dbed566c4500edee460c94fde0a02
- **Licença:** BSD-3-Clause (The Flutter Authors). Texto completo da licença em `LICENSE` nesta pasta (cópia sem mudança). Obra derivada; mudanças abaixo.
  https://github.com/flutter/agent-plugins/blob/ff6d472ee66dbed566c4500edee460c94fde0a02/LICENSE
- **Conferido:** 28/11/2026, leitura linha a linha (SKILL.md, 130 linhas; blob conferido contra a árvore do commit).
  Só texto e exemplos Dart: sem rede, sem processo, sem eval. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido para o português do Brasil; mensagens de erro, código e nomes de API ficam em inglês, como a fonte.
2. `description` reescrita com gatilhos em português; tirada a menção a ferramentas MCP do Dart/Flutter (não usamos).
3. Tirado o bloco `metadata` (modelo usado e data de edição da fonte).
4. Primeiro passo novo: reproduzir em teste antes de corrigir (regra do projeto), com ponteiro para
   `flutter-add-widget-test`.
5. Acrescentado `maxLines`/`overflow` na correção do estouro.
6. Seção nova "Casos que toda correção de layout passa": letra 200 %, tela pequena, texto longo e vazio, TV com anel
   de foco; e o aviso contra remendo (`ClipRect`, rolagem em volta da tela, tamanho fixo).
7. Textos dos exemplos traduzidos; a lógica dos exemplos é a mesma.
