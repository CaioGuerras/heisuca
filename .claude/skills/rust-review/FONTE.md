# Fonte: rust-review

- **Origem:** https://github.com/trailofbits/skills — pasta `plugins/rust-review/` (skill em
  `plugins/rust-review/skills/rust-review/SKILL.md`)
- **Commit:** 149d7b21f4067765b82e67029730b42d228ef4b4
- **Licença:** CC-BY-SA-4.0 (Creative Commons Attribution-ShareAlike 4.0 International), Trail of Bits. Obra derivada;
  mudanças abaixo. Cópia da licença sem mudança em `LICENSE` (conferida byte a byte; sha256
  `7abe19ec9bb73b36141b999b861d24ad855e808bafe0f81e84cce28556f6c297`).
  https://github.com/trailofbits/skills/blob/149d7b21f4067765b82e67029730b42d228ef4b4/LICENSE
- **Esta pasta inteira** (`SKILL.md`, `references/classes.md` e este arquivo) está sob CC-BY-SA-4.0, por ser obra
  derivada. Quem adaptar de novo precisa manter a mesma licença e o crédito. Sem endosso da Trail of Bits.
- **Conferido em 28/11/2026:**
  - Lidos: `skills/rust-review/SKILL.md` (406 linhas, inteiro); `prompts/clusters/manifest.json` (195 linhas); os
    cabeçalhos e as sondas dos 16 arquivos de `prompts/clusters/`; trechos de `agents/rust-review-fp-judge.md`
    (critérios de veredito, modelo de ameaça e severidade).
  - O que o código faz: a origem usa scripts Python (`build_run_plan.py`, `validate_artifacts.py`,
    `generate_sarif.py`), rodados com `uv`, e subagentes em ondas. **Nenhum script foi trazido nem executado.** A
    adaptação não roda código, não instala nada e não compila.
  - Scanner de skill: APPROVE (nota no relatório da entrega).
  - Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido e parafraseado para o português; nenhum arquivo da origem foi copiado inteiro.
2. Fluxo de dez fases com scripts, subagentes, tarefas, ondas de workers, juízes de duplicata e de falso positivo,
   SARIF e pasta de resultados reduzido a uma revisão em sete passos, numa conversa só.
3. Tirados: dependência de `uv`, busca da pasta do plugin nas configurações do usuário, `allowed-tools` largo,
   perguntas obrigatórias de parâmetro, saída SARIF e build automático.
4. `cargo clippy`, `cargo audit`, `cargo deny` e `miri` ficam só como sugestão ao humano, nunca rodados pela skill.
5. Modelo de ameaça trocado para o do app desktop Tauri do Heisuca: a webview é o atacante e a fronteira é o IPC dos
   comandos.
6. Acrescentados: checklist do Tauri (capabilities, CSP, argumentos de comando, keyring, log), bloco de Win32 e
   callbacks, bloco do libmpv e o bloco 16 (classes próprias do Tauri) em `references/classes.md`.
7. Os 16 blocos da origem viraram tabelas de checklist resumidas em `references/classes.md`; os nomes das classes
   ficaram em inglês.
8. Critérios do juiz de falso positivo (vereditos, severidade, ajustes e erros a evitar) resumidos no passo 6, com
   exemplos do desktop.
9. Sondas em `grep -rnE` sem filtro de extensão por glob, no lugar das sondas `rg`.
10. Formato do achado e do relatório traduzidos, com prefixo `RR-<n>`.
