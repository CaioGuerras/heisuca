# Fonte: dart-run-static-analysis

- **Origem:** https://github.com/dart-lang/skills — `skills/dart-run-static-analysis/SKILL.md`
- **Commit:** f84b16872b5d186f4e877511b49b93c204a1c4ef
- **Licença:** BSD-3-Clause (the Dart project authors). Texto completo da licença em `LICENSE` nesta pasta (cópia sem mudança). Obra derivada; mudanças abaixo.
  https://github.com/dart-lang/skills/blob/f84b16872b5d186f4e877511b49b93c204a1c4ef/LICENSE
- **Conferido:** 28/11/2026, leitura linha a linha (SKILL.md, 104 linhas; blob conferido contra a árvore do commit).
  A cópia em flutter/agent-plugins (ff6d472) é idêntica; usamos a do dart-lang, que é a origem. Só texto e exemplos:
  sem rede, sem processo, sem eval. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido para o português do Brasil; comandos, chaves do YAML e código ficam como na fonte.
2. `description` reescrita com gatilhos em português e foco em `apps/app`.
3. Tirado o bloco `metadata` (modelo usado e data de edição da fonte).
4. Tiradas as ferramentas MCP (`analyze_files`, `dart_fix`, `dart_format`): só a linha de comando.
5. Seção nova "Como o projeto está configurado": `analysis_options.yaml` real, DCL fora do analyzer, linha do portão,
   e mudança de configuração como decisão do mantenedor.
6. `dart fix --apply` só depois de `--dry-run` revisado, de preferência por pasta, seguido de `git diff` lido inteiro.
7. `dart format .` trocado por formatar só os arquivos alterados.
8. Regra do `ignore` com comentário (DCL `prefer-commenting-analyzer-ignores`).
9. Exemplo de `analysis_options.yaml` marcado como ilustração.
