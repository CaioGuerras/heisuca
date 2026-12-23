# Fonte: identidade-heisuca

Skill escrita para o Heisuca a partir do código do ramo de produção `claude/producao-3034` (tokens, temas, TV, foco), conferido em 28/11/2026. A primeira versão tinha sido escrita a partir do `master`, que estava 202 commits atrás; foi refeita. Algumas regras foram
**parafraseadas** de referências externas, listadas abaixo. Nenhum arquivo das referências foi copiado inteiro, nenhum
script delas foi executado e nada delas é instalado; as licenças estão em `licencas/` (cópias sem mudança, conferidas
byte a byte). Conferido em 28/11/2026. Scanner: APPROVE (nota no relatório da entrega). Aprovado pelo mantenedor em
28/11/2026.

O que é próprio do projeto (sem fonte externa): seções 1, 2, 6 e 8 da SKILL.md, `references/tokens.md` e
`references/tv.md`, todos tirados do código do repositório.

## Referências

### 1. hallmark — piso de acabamento (seção 3)

- **Origem:** https://github.com/Nutlope/hallmark — `skills/hallmark/SKILL.md`
- **Commit:** 04977e15f3dfd6ee4b74c887dac3eb52665d6c92
- **Licença:** MIT, "Copyright (c) 2026 Hallmark contributors" — `licencas/MIT-hallmark.txt`.
  https://github.com/Nutlope/hallmark/blob/04977e15f3dfd6ee4b74c887dac3eb52665d6c92/LICENSE
- **Lido:** trecho das linhas 16–37 (a lista "Floor") do arquivo de 154 linhas.
- **Mudanças:** traduzido e parafraseado; contraste, raio, sombra, medida de linha, tracking, algarismos tabulares e
  estados levados para os tokens do app; tirados o carimbo no CSS e o verificador automático.

### 2. impeccable — piso de acabamento (seção 3)

- **Origem:** https://github.com/pbakaus/impeccable — `skill/reference/craft-floor.md`
- **Commit:** 2fc5e1459efbbf06d92c7306517c286bf12490cf
- **Licença:** Apache-2.0 — `licencas/Apache-2.0-impeccable.txt`. O NOTICE.md do repositório trata de outros arquivos
  e não se aplica a este trecho.
  https://github.com/pbakaus/impeccable/blob/2fc5e1459efbbf06d92c7306517c286bf12490cf/LICENSE
- **Lido:** o arquivo inteiro (52 linhas).
- **Mudanças (Apache-2.0, seção 4b):** este texto foi modificado. Traduzido, parafraseado e juntado ao item 1 numa
  lista só; acrescentados TV, tema infantil e os nomes dos tokens do app. O modo `live` e qualquer CLI do impeccable
  ficam de fora e nunca são executados.

### 3. Emil Kowalski — curvas e regras de movimento (seção 5)

- **Origem:** https://github.com/emilkowalski/skills — `skills/animate/SKILL.md` e `ui-cheatsheet.md`
- **Commit:** 64eb3deb9a5fbfa041faf783e0bc3fd635872e9c
- **Licença:** MIT, "Copyright (c) 2026 Emil Kowalski" — `licencas/MIT-emilkowalski.txt`.
  https://github.com/emilkowalski/skills/blob/64eb3deb9a5fbfa041faf783e0bc3fd635872e9c/LICENSE
- **Lido:** `skills/animate/SKILL.md` (209 linhas) por busca dos trechos de curva, duração e `:active`;
  `ui-cheatsheet.md` (16 linhas) inteiro.
- **Mudanças:** só as regras de curva (desacelerar na entrada e no toque, nunca ease-in na resposta), as três curvas de
  referência para o site, `scale(0.97)` no `:active` e `transform-origin`; ligadas a `HeisucaMotion` e aos tokens.

### 4. LottieFiles motion-design — faixas de duração (seção 5)

- **Origem:** https://github.com/LottieFiles/motion-design-skill —
  `skills/motion-design/reference/timing-easing-tables.md` e `skills/motion-design/patterns/entrance-exit.md`
- **Commit:** d77a9fc8cb371cab1ba5420df5bfd232cd14c9bb
- **Licença:** MIT, "Copyright (c) 2025 LottieFiles" — `licencas/MIT-lottiefiles.txt`.
  https://github.com/LottieFiles/motion-design-skill/blob/d77a9fc8cb371cab1ba5420df5bfd232cd14c9bb/LICENSE
- **Lido:** `timing-easing-tables.md` (106 linhas) e `entrance-exit.md` (82 linhas), inteiros.
- **Mudanças:** tabela de faixas resumida em cinco linhas, regra da entrada 30–50 % mais longa que a saída, limite de
  escalonamento. **Fica de fora** a regra das três camadas de movimento. Os tokens do app vêm antes das faixas.

### 5. unslop — teste do modelo pronto (seção 4)

- **Origem:** https://github.com/heydamir/unslop — `skills/unslop/SKILL.md`, `skills/unslop/references/signs.md` e
  `skills/unslop/references/tokens.md`
- **Commit:** 620163eedb3529d9cd23a3994ed8d287d06f760d
- **Licença:** CC BY 4.0 — `licencas/CC-BY-4.0-unslop.txt` (o repositório também traz `CITATION.cff`).
  https://github.com/heydamir/unslop/blob/620163eedb3529d9cd23a3994ed8d287d06f760d/LICENSE
- **Crédito exigido:** Part of unslop by Damir Sokolovsky (@heydamir), CC BY 4.0.
- **Lido:** `SKILL.md` (236 linhas), `signs.md` (122 linhas) e `tokens.md` (137 linhas), inteiros.
- **Mudanças (CC BY 4.0, seção 3a):** material adaptado. Traduzido para o português, reduzido a seis perguntas e
  aplicado ao Heisuca (acervo como protagonista, neutros com matiz, Sora nos títulos). Sem endosso do autor.
- **Acréscimo (10/12/2026):** o item 6 da seção 4 (sem ponto de exclamação) vem de `skills/unslop/references/signs.md`,
  seção Copy, commit 8091f22aaf303843caf45528541f746b4767e3de, mesma licença CC BY 4.0. Traduzido e parafraseado; o
  crédito exigido já está na seção 4 da SKILL.md. Aprovado pelo mantenedor em 10/12/2026.

### 6. awesome-design-md — estrutura do documento de tela (seção 7)

- **Origem:** https://github.com/VoltAgent/awesome-design-md — `README.md` e `design-md/vercel/DESIGN.md`
- **Commit:** fcc70284932276d085f01ef9f83edde90b1258cb
- **Licença:** MIT, "Copyright (c) 2026 VoltAgent" — `licencas/MIT-awesome-design-md.txt`.
  https://github.com/VoltAgent/awesome-design-md/blob/fcc70284932276d085f01ef9f83edde90b1258cb/LICENSE
- **Lido:** `README.md` (248 linhas) e, de `design-md/vercel/DESIGN.md` (736 linhas), só os títulos das seções.
- **Mudanças:** aproveitada só a ordem das seções (visão geral, cores, tipografia, layout, profundidade, formas,
  componentes); acrescentadas movimento, texto, TV, infantil, aparelho fraco e pendências. Nenhum valor de marca de
  terceiro foi trazido.
