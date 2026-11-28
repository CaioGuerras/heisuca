# Fonte: webapp-testing

- **Origem:** https://github.com/anthropics/skills — `skills/webapp-testing/`
- **Commit:** e4bb5d960d87126ff3b3a8af1a104b7db67560ba
- **Licença:** Apache-2.0 (Copyright 2026 Anthropic, PBC; `skills/webapp-testing/LICENSE.txt` da fonte). Obra
  derivada; licença completa em `LICENSE.txt` nesta pasta (cópia sem mudança); mudanças abaixo. O arquivo de script modificado traz o aviso de mudança no cabeçalho (Apache-2.0, 4b).
  https://github.com/anthropics/skills/blob/e4bb5d960d87126ff3b3a8af1a104b7db67560ba/skills/webapp-testing/LICENSE.txt
- **Conferido:** 28/11/2026, leitura linha a linha dos 6 arquivos (SKILL.md 96 linhas, scripts/with_server.py 106,
  examples/console_logging.py 35, element_discovery.py 40, static_html_automation.py 33, LICENSE.txt); blobs
  conferidos contra a árvore do commit. Nada da fonte foi executado. Processo: o script sobe servidor local
  (`subprocess`); rede: só `localhost` (`HEAD /` para saber se o servidor está pronto); sem eval. Scanner: APPROVE (nota no relatório da entrega).
  Aprovado pelo mantenedor em 28/11/2026.

## Mudanças

1. SKILL.md traduzido e reescrito em português do Brasil; `description` com gatilhos em português e alvos do Heisuca
   (site, TV Enact no navegador, build web do Flutter).
2. Tirada a ordem de usar o script "como caixa-preta, sem ler o código": nosso script é curto e revisado, e a regra da
   casa é ler antes de rodar.
3. Nada de instalar Playwright: usa o que já existe (Node ou Python) e para se não houver. Exemplo em Node acrescentado.
4. `scripts/with_server.py` reescrito: sem `shell=True` (argv por `shlex.split`, `--cwd` no lugar de `cd x &&`),
   saída do servidor em arquivo de log (o `PIPE` sem leitura do original podia travar o servidor quando o buffer
   enchesse), "pronto" passa a ser resposta HTTP (`http.client`) no lugar do socket cru, recusa porta já ocupada, falha logo se o servidor morrer, encerra o grupo de processos, `--log-dir`,
   mensagens em português. Testado em 28/11/2026 com `python3 -m http.server` (sucesso, servidor que morre, servidor
   que não abre a porta).
5. Os 3 exemplos `.py` viraram trechos curtos no SKILL.md; os caminhos fixos de saída do ambiente original
   (pasta de saídas do sandbox e `/tmp`) viraram uma pasta temporária fora do repositório.
6. Acrescentados: só app local e conta de teste; espera por elemento em tela de vídeo (onde `networkidle` nunca
   chega); casos do Heisuca (controle remoto por teclado, canvas do Flutter web, larguras e zoom do site).
