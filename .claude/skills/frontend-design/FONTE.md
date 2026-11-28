# Fonte: frontend-design

- **Origem:** https://github.com/anthropics/skills — `skills/frontend-design/` (o mesmo texto também está no plugin
  `frontend-design` do mesmo repositório; os dois arquivos são idênticos)
- **Commit:** e4bb5d960d87126ff3b3a8af1a104b7db67560ba
- **Licença:** Apache-2.0 (Copyright 2026 Anthropic, PBC; `skills/frontend-design/LICENSE.txt` da fonte). Obra
  derivada; licença completa em `LICENSE.txt` nesta pasta (cópia sem mudança); mudanças abaixo.
  https://github.com/anthropics/skills/blob/e4bb5d960d87126ff3b3a8af1a104b7db67560ba/skills/frontend-design/LICENSE.txt
- **Conferido:** 28/11/2026, leitura linha a linha de SKILL.md (71 linhas) e LICENSE.txt; blobs conferidos contra a
  árvore do commit. Só texto: sem script, sem rede, sem comando. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido e reescrito em português do Brasil; `description` com gatilhos em português e os alvos do Heisuca (app
   Flutter, site, TV Enact, desktop Tauri).
2. Nova seção "Ordem de precedência": pedido do mantenedor > identidade do Heisuca (skill `identidade-heisuca`) >
   esta skill. A identidade aprovada vale mesmo quando coincide com um dos padrões genéricos; a "ousadia" do original
   só vale nos eixos livres.
3. "Confirmar com o cliente" virou "propor e seguir, registrando a suposição na entrega" (o trabalho roda sem alguém
   acompanhando).
4. No plano, a cor sai dos tokens do tema e a tipografia das famílias já decididas; o plano só distribui papéis e define
   a escala da tela.
5. Acrescentados: regra de TV (efeito estático por padrão, nada de hover, só temas escuros); piso de qualidade com
   números (390 px, zoom 200 %, foco do controle remoto, `HeisucaMotion.reduced`/`prefers-reduced-motion`); captura
   pela skill `webapp-testing` ou por golden do Flutter; valores do tema no Flutter, nunca soltos no widget.
6. Exemplos do texto de interface trocados por casos do acervo ("Minha lista", "Adicionar à lista", tela vazia); regra
   de maiúscula do português no lugar do *sentence case*; nada de texto interno na tela.
