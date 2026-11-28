# Fonte: break-ui

- **Origem:** https://github.com/emilkowalski/skills — `skills/break-ui/`
- **Commit:** 64eb3deb9a5fbfa041faf783e0bc3fd635872e9c
- **Licença:** MIT (Copyright 2026 Emil Kowalski; `LICENSE` na raiz da fonte). Obra derivada; texto completo da
  licença em `LICENSE` nesta pasta (cópia sem mudança); mudanças abaixo.
  https://github.com/emilkowalski/skills/blob/64eb3deb9a5fbfa041faf783e0bc3fd635872e9c/LICENSE
- **Conferido:** 28/11/2026, leitura linha a linha de SKILL.md (178 linhas), CATALOG.md (136) e LICENSE; blobs
  conferidos contra a árvore do commit. Só texto: sem script, sem rede, sem comando. Scanner: APPROVE (nota no
  relatório da entrega). Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. Traduzido e reescrito em português do Brasil; `description` com gatilhos em português e casos do Heisuca.
2. Tirada a "resposta inicial" obrigatória em inglês (frase fixa que citava a autora e mandava não dizer mais nada).
3. Novos casos de pior caso próprios de um app de vídeo (seção "Acervo" do `CATALOGO.md`): título longo e curto,
   título original em CJK, sinopse vazia ou com HTML, sem pôster/fundo/logo, temporada 0, série com 1.000+ episódios,
   episódio duplo e absoluto, duração, progresso, todos os selos juntos, perfil infantil.
4. Ambiente: celular 390×844, TV 1920×1080 com margem de 48 px e texto ≥ 24 px, controle remoto, zoom 200 % e escala
   de texto 2,0, todos os temas (escuros, claro e infantis; na TV só escuros). RTL rebaixado a "só se o produto
   suportar".
5. Acrescentada a tabela de assinaturas de falha do Flutter (`Expanded`/`Flexible`, `maxLines`, `TextScaler`,
   `Intl.plural`, `FontFeature.tabularFigures`, `ListView.builder`, `errorBuilder`, foco do controle).
6. No Flutter a "chave" vira, de preferência, um teste de widget por estado (com golden quando a tela já tem); no
   aparelho, atrás de `kDebugMode`. A chave nunca vai para os canais Beta ou Estável. Regras novas: só local e conta
   de teste; correção roda o portão `scripts/heisuca-checar.sh`; ponteiros para `identidade-heisuca`,
   `frontend-design`, `animation-performance` e `webapp-testing` no lugar das skills da fonte que não foram trazidas.
7. Exemplos em pt-BR (separador `1.284`, plurais "episódios", `Intl.NumberFormat('pt-BR')`); `CATALOG.md` renomeado
   para `CATALOGO.md`.
8. O exemplo de emoji com ZWJ aparece como escape de pontos de código (o caractere invisível não fica no texto) e o
   exemplo de texto que tenta mandar no agente foi parafraseado, sem a frase literal.
