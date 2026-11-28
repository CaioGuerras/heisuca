# Fonte: flutter-add-widget-test

- **Origem:** https://github.com/flutter/agent-plugins — `skills/flutter-add-widget-test/SKILL.md`
- **Commit:** ff6d472ee66dbed566c4500edee460c94fde0a02
- **Licença:** BSD-3-Clause (The Flutter Authors). Texto completo da licença em `LICENSE` nesta pasta (cópia sem mudança). Obra derivada; mudanças abaixo.
  https://github.com/flutter/agent-plugins/blob/ff6d472ee66dbed566c4500edee460c94fde0a02/LICENSE
- **Conferido:** 28/11/2026, leitura linha a linha (SKILL.md, 154 linhas; blob conferido contra a árvore do commit).
  Só texto e exemplos Dart: sem rede, sem processo, sem eval. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido para o português do Brasil; código, nomes de API e comandos ficam como na fonte.
2. `description` reescrita com gatilhos em português e foco no app `apps/app`.
3. Tirado o bloco `metadata` (modelo usado e data de edição da fonte).
4. Seção nova "Regra do projeto": bug vira teste antes do conserto, pasta `test/heisuca/`, portão
   `scripts/heisuca-checar.sh`, SDK local sem instalar nada.
5. Preparação adaptada: `flutter_test` já existe; import por `package:heisuca/...`.
6. Acrescentados: animação infinita com `pump(Duration)`, controle remoto da TV (`sendKeyEvent` e foco) e a seção
   "Casos que o Heisuca sempre testa" (letra 200 %, tela pequena, vazio/erro/carregando).
7. Exemplo TodoList traduzido para `ListaTarefas`, mesmo comportamento.
