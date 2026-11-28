---
name: webapp-testing
description: Testa no navegador, com Playwright, um app web local do Heisuca (site, TV Enact rodando no navegador, build web do Flutter) - conferir a tela, achar o seletor, clicar, navegar por setas, ler o console e tirar captura. Usar quando pedirem "testa no navegador", "tira um print da tela", "abre o site local", "confere o console", "testa com o controle no navegador" ou para reproduzir bug visual do site.
---
# Testar app web local

## Antes de começar

- **Use o Playwright que já existe na máquina.** Pode ser o do Node (pacote `playwright` no `node_modules` de um
  projeto, com os navegadores no cache do Playwright) ou o do Python, se o ambiente tiver. Se não houver nenhum,
  diga isso e pare: a skill não instala Playwright, navegador nem pacote.
- Teste só app **local** (`localhost`/`127.0.0.1`) ou página de teste. Não automatize site de terceiros.
- Use conta de teste. Captura e log ficam numa pasta temporária fora do repositório (o repositório é público):
  nunca grave captura com nome de usuário real, token ou endereço privado dentro dele.
- Um navegador por vez e sempre fechado no fim. Feche também os servidores que você subiu.

## Qual caminho seguir

```
Tarefa → é HTML estático?
    ├─ Sim → leia o HTML para achar os seletores
    │         ├─ Achou → script do Playwright com esses seletores (file://)
    │         └─ Não deu → trate como dinâmico (abaixo)
    │
    └─ Não (app dinâmico) → o servidor já está no ar?
        ├─ Não → suba com scripts/with_server.py (abaixo) e escreva só a automação
        │
        └─ Sim → reconhecer, depois agir:
            1. Navegar e esperar a página ficar pronta
            2. Captura ou leitura do DOM renderizado
            3. Achar os seletores no estado renderizado
            4. Agir com esses seletores
```

## Subir o servidor: `scripts/with_server.py`

Script nosso, revisado (a origem e as mudanças estão no cabeçalho dele). Roda o servidor **sem shell**, espera ele
responder HTTP na porta, roda o comando depois de `--` e encerra tudo no fim. A saída do servidor vai para um log, não para a tela.
Veja as opções com `python3 scripts/with_server.py --help`.

Um servidor:
```bash
python3 scripts/with_server.py --server "npm run dev" --cwd <pasta-do-site> --port 5173 -- node teste.mjs
```

Dois servidores (por exemplo, API falsa + site):
```bash
python3 scripts/with_server.py \
  --server "python3 -m http.server 8000 --bind 127.0.0.1" --cwd <pasta-dos-dados> --port 8000 \
  --server "npm run dev" --cwd <pasta-do-site> --port 5173 \
  -- node teste.mjs
```

O script recusa porta já ocupada (senão "pronto" seria outro processo). Se ele falhar, leia o log que ele indica.

## Esperar a página ficar pronta

- App comum: `wait_for_load_state('networkidle')` antes de ler o DOM. Ler antes disso pega a página pela metade.
- **Player, prévia de vídeo, HLS ou qualquer tela que fica baixando:** `networkidle` nunca chega. Espere um elemento
  (`wait_for_selector('[data-testid=player]')`) ou um estado da página.
- Evite `wait_for_timeout()` como espera principal; use só para dar tempo a uma animação curta antes da captura.

## Casos do Heisuca

- **TV Enact no navegador:** o controle remoto vira teclado. Setas = D-pad, `Enter` = OK, `Escape` ou `Backspace` =
  Voltar (confira qual o app trata). Teste foco inicial, foco depois de Voltar e que nenhuma ação depende de hover.
  Viewport 1920 × 1080.
- **Build web do Flutter:** a tela é desenhada em canvas e o DOM normal não tem os botões. Use a árvore de semântica
  (elementos `flt-semantics`, `aria-label`) ou prefira o teste de widget (`flutter-add-widget-test`).
- **Site:** confira em largura de celular (390 × 844), tablet e desktop, e com zoom de texto 200 %.

## Exemplos (Python)

Automação mínima:
```python
from playwright.sync_api import sync_playwright

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)  # sempre headless
    page = browser.new_page(viewport={'width': 1920, 'height': 1080})
    page.goto('http://localhost:5173')
    page.wait_for_load_state('networkidle')
    # ... automação
    browser.close()
```

Descobrir botões, links e campos:
```python
buttons = page.locator('button').all()
for i, b in enumerate(buttons):
    print(i, b.inner_text() if b.is_visible() else '[oculto]')
for link in page.locator('a[href]').all()[:5]:
    print(link.inner_text().strip(), '->', link.get_attribute('href'))
for campo in page.locator('input, textarea, select').all():
    print(campo.get_attribute('name') or campo.get_attribute('id') or '[sem nome]',
          campo.get_attribute('type') or 'text')
page.screenshot(path=f'{saida}/descoberta.png', full_page=True)
```

Ler o console:
```python
logs = []
page.on('console', lambda msg: logs.append(f'[{msg.type}] {msg.text}'))
page.goto(url)
page.wait_for_load_state('networkidle')
page.click('text=Início')
```

HTML estático:
```python
import os
page.goto('file://' + os.path.abspath('caminho/do/arquivo.html'))
page.fill('#nome', 'Teste')
page.click('button[type="submit"]')
```

Navegar como controle remoto:
```python
page.keyboard.press('ArrowRight')
page.keyboard.press('Enter')
print(page.evaluate('document.activeElement && document.activeElement.outerHTML.slice(0, 200)'))
```

`saida` é uma pasta temporária criada por você fora do repositório.

## Mesmo exemplo em Node

Rode de dentro de uma pasta que já tem `playwright` no `node_modules`.

```js
import { chromium } from 'playwright';

const saida = process.env.SAIDA;  // pasta temporária fora do repositório
const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
page.on('console', (m) => console.log(`[${m.type()}] ${m.text()}`));
await page.goto('http://localhost:5173');
await page.waitForLoadState('networkidle');
await page.keyboard.press('ArrowDown');
await page.screenshot({ path: `${saida}/tela.png`, fullPage: true });
await browser.close();
```

## Boas práticas

- Seletores descritivos: `text=`, `role=`, `data-testid`, CSS ou id. Evite seletor por posição (`nth-child`).
- Esperas explícitas: `wait_for_selector()`; `wait_for_timeout()` só como último recurso.
- Captura antes e depois da ação quando o bug é visual.
- Feche o navegador no fim, mesmo em erro (`try`/`finally` ou o `with`).
