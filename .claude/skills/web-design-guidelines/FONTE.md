# Fonte: web-design-guidelines

- **Origem da skill:** https://github.com/vercel-labs/agent-skills — `skills/web-design-guidelines/`, commit
  5a37a6329fbad3666c3207392a6a7c0110e92efb. Licença MIT, declarada no README do repositório (seção "License"; a
  árvore não tem arquivo LICENSE).
- **Origem das regras:** https://github.com/vercel-labs/web-interface-guidelines — `command.md`, commit
  434b7f91364665f2f733b310ec54809bf8f37937, SHA-256
  `d246b026f4f29b5823a9cc857f9edf3d2507002e055e32040cadeaf3b38e0234` (o mesmo que a skill da fonte fixa). Licença
  MIT, Copyright (c) 2025 Vercel Labs:
  https://github.com/vercel-labs/web-interface-guidelines/blob/434b7f91364665f2f733b310ec54809bf8f37937/LICENSE
- **Aviso MIT:** o texto completo da licença (aviso de copyright e de permissão) está em `LICENSE` nesta pasta, cópia
  sem mudança da LICENSE da web-interface-guidelines, e vale para `references/regras.md`.
- **Conferido:** 28/11/2026, leitura linha a linha (SKILL.md 51 linhas, `references/command.md` 191 linhas, SHA-256
  conferido). Só texto: sem rede, sem processo, sem eval. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. SKILL.md e regras traduzidos para português do Brasil; `references/command.md` virou `references/regras.md`.
2. Tirada a seção de atualizar a cópia (buscar o commit novo com `gh api` e baixar com `curl`): atualizar é decisão do
   mantenedor, feita à parte, com leitura do diff.
3. Tirado o `metadata` (autor, versão) do cabeçalho; `argument-hint` mantido.
4. "Title Case (estilo Chicago)" virou a regra do português: maiúscula só na primeira palavra e em nome próprio.
   "`&` no lugar de 'and'" virou "abreviar só onde falta espaço". Exemplos de texto trocados por exemplos em português.
5. Acrescentado "O que vale para cada alvo" (site, TV Enact, desktop Tauri; app Flutter fica com as skills de Flutter)
   e duas notas de TV (anel de foco sempre visível; retorno do hover vem do foco). Hidratação marcada como "só com SSR".
6. `$ARGUMENTS` trocado por "os arquivos pedidos"; o exemplo do formato de saída traduzido.
