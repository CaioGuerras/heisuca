# Fonte: animation-performance

- **Origem:** https://github.com/emilkowalski/skills — `skills/animation-performance/`
- **Commit:** 64eb3deb9a5fbfa041faf783e0bc3fd635872e9c
- **Licença:** MIT (Copyright 2026 Emil Kowalski; `LICENSE` na raiz da fonte). Obra derivada; texto completo da
  licença em `LICENSE` nesta pasta (cópia sem mudança); mudanças abaixo.
  https://github.com/emilkowalski/skills/blob/64eb3deb9a5fbfa041faf783e0bc3fd635872e9c/LICENSE
- **Conferido:** 28/11/2026, leitura linha a linha de `skills/animation-performance/SKILL.md` (222 linhas),
  `performance-cheatsheet.md` (15 linhas, da raiz) e LICENSE. Só texto: sem script, sem rede, sem comando. Scanner:
  APPROVE (nota no relatório da entrega). Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido e reescrito em português do Brasil; `description` com gatilhos em português e os alvos do Heisuca (site,
   TV Enact, desktop Tauri, app Flutter).
2. Tirada a "resposta inicial" obrigatória em inglês (frase fixa que citava a autora e mandava não dizer mais nada) e
   os exemplos de produtos da autora usados como prova.
3. Regra nova "diagnóstico antes de editar" em primeiro lugar, e a ressalva de que nenhuma correção é garantia até a
   medição no aparelho confirmar (a fonte tinha frases absolutas do tipo "só isto não regride").
4. Tirado o "atualize a biblioteca de animação" como correção: vira sugestão no relatório, sem mexer em dependência
   nem lockfile (regra 6).
5. Regra nova de TV: blur, `backdrop-filter`, `filter`, sombra animada, paralaxe e animação contínua de fundo são risco
   na TV; o que se mexe é o foco e a troca de tela. A régua de aparelho passa a ser o aparelho fraco (TV, Android TV
   de entrada), não o celular intermediário.
6. Seção nova de Flutter: `HeisucaMotion.reduced` e `DevicePerformance` (caminhos relativos do app), transições
   baratas × `AnimatedContainer`/`AnimatedSize`, `Opacity`/`ClipRRect` animados, rebuild por quadro, `BackdropFilter`
   em item de lista, `cacheWidth`, `RepaintBoundary` só depois de medir, `flutter run --profile` como sugestão.
7. Sombra: em vez de só `drop-shadow()`, também a camada de sombra pronta esmaecida por `opacity`. Linhas da tabela de
   sintomas para Flutter; exemplos de Fase 1 e de relatório com casos do Heisuca. Skills da fonte que não foram trazidas
   (`animate`, `review-animations`, `animate-expo`) trocadas por `identidade-heisuca` e `frontend-design`.
