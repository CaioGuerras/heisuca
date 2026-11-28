---
name: rust-review
description: Revisão de segurança do código Rust do Heisuca, com foco no app desktop Tauri (fronteira do IPC, comandos, capabilities, CSP, unsafe Win32, FFI do mpv, threads e panic). Usar quando pedirem "revisar Rust", "auditar o desktop Tauri", "segurança do Rust", "revisar unsafe/FFI" ou antes de publicar versão do app desktop com mudança no Rust.
---

# Revisão de segurança em Rust (desktop Tauri)

Adaptada da skill `rust-review` da Trail of Bits (CC-BY-SA-4.0; ver `FONTE.md` e `LICENSE`). Esta pasta inteira está
sob CC-BY-SA-4.0.

A revisão é feita **nesta conversa**, lendo o código. Nada é compilado, instalado ou executado de forma automática.
Ferramentas como `cargo clippy`, `cargo audit`, `cargo deny` e `miri` aparecem só como **sugestão ao humano**, no fim
do relatório.

## Quando usar

- Mudança no Rust do app desktop (`desktop/`, com `src-tauri/` e o núcleo em `nucleo/`): comando novo, mudança de
  capability ou CSP, código `unsafe`, FFI, thread nova.
- Pedido de auditoria do desktop antes de uma versão.

## Quando não usar

- C ou C++, contrato inteligente, driver de kernel.
- Zeroização de segredo na memória (é outra análise).
- Código Dart, JavaScript ou TypeScript do app: use a skill da plataforma.

## Passo 1 — Delimitar

Escreva, antes de ler a fundo, um bloco curto de contexto:

- **Propósito:** o que o app faz (player de mídia de servidores Jellyfin/Plex, pedidos pelo Seerr).
- **Escopo:** pastas revisadas (por padrão `desktop/src-tauri/src/` e `desktop/nucleo/src/`) e o que fica de fora.
- **Pontos de entrada:** cada `#[tauri::command]`, cada callback de janela ou de FFI, cada thread.
- **Fronteiras de confiança:** quem manda dado para onde (abaixo).
- **Defesas que já existem:** capability, CSP, listas do que é permitido, validação.

Se o pedido trouxer um caminho, revise só ele.

## Passo 2 — Modelo de ameaça do desktop

O atacante é a **webview**. Ela pode estar comprometida por XSS ou por conteúdo vindo de um servidor de mídia ou de
pedidos malicioso (título, sinopse, imagem, URL de stream, resposta de API). A fronteira é o **IPC**: tudo que chega a
um `#[tauri::command]` é entrada do atacante.

Também são entrada não confiável: respostas HTTP dos servidores, URLs e cabeçalhos repassados ao player, e eventos que
o sistema entrega ao procedimento de janela.

Fica **fora do modelo** (salvo pedido): quem já tem a conta do Windows da pessoa, arquivo de configuração local, variável
de ambiente e argumento de linha de comando. Isso vira `OUT_OF_SCOPE`, não achado.

## Passo 3 — Sondas (grep)

Use `grep -rnE` na pasta do escopo, sem `--include=*.rs` (o glob falha em alguns shells; filtre pelo nome do arquivo
na saída). Sondas que decidem quais blocos da checklist abrir:

| Sonda | Padrão | Abre |
| --- | --- | --- |
| unsafe | `unsafe` | memória, unsafe |
| FFI | `extern "(C\|system)"`, `CString`, `c_void`, `#\[repr\(C` | FFI |
| concorrência | `thread::spawn`, `Mutex`, `RwLock`, `mpsc`, `Atomic`, `static mut` | concorrência |
| async | `async fn`, `\.await`, `tokio::` | async |
| disco | `File::`, `fs::`, `\.join\(`, `PathBuf` | entrada e SO |
| comandos | `tauri::command`, `invoke_handler`, `generate_handler` | Tauri |

`unsafe` ausente **não** dispensa a revisão: panic por entrada, corrida em atômico e panic dentro de `Drop` existem em
código seguro.

## Passo 4 — Checklist do Tauri (sempre)

1. **Capabilities** (`src-tauri/capabilities/`): só as permissões que a janela usa; sem `*:default` de plugin que não é
   usado; cada comando com permissão própria; janela nova não herda tudo.
2. **CSP** (`tauri.conf.json`): sem `unsafe-eval`; `script-src` só `'self'`; conferir se `http:` em `connect-src`,
   `img-src` ou `media-src` é necessário ou pode virar lista de hosts ou `https:`; `frame-src` e `object-src` `'none'`.
3. **Argumentos de comando** — para cada comando, o que a webview pode mandar e o que o Rust faz com isso:
   - URL aberta no navegador externo: só `http`/`https`, nunca `file:`, `ms-*:` ou esquema de aplicativo.
   - Comando que faz requisição HTTP com base, caminho ou método vindos da webview: host travado no servidor
     configurado (sem SSRF para `127.0.0.1`, rede local ou outro host), token nunca enviado para host diferente,
     método numa lista fechada.
   - Comando que repassa comando, propriedade ou opção ao player (mpv): lista fechada do que é permitido. Comandos do
     mpv como `run`, `subprocess`, `load-script`, `script-message`, mudar `input-conf`/`scripts`/`config-dir`, ou
     carregar URL com protocolo arbitrário (`file:`, `lavfi:`, `av:`) dão execução ou leitura de arquivo local.
   - Cabeçalhos repassados ao player: sem quebra de linha (injeção de cabeçalho), lista do que é permitido.
   - Tamanho, posição e região de janela: limites conferidos, sem conta que transborda.
4. **Segredos** (keyring): nunca no log, nunca no erro devolvido à webview; ler segredo só quando o comando precisa;
   a webview não deve conseguir ler segredo de outra chave que não a dela.
5. **Log** (comando que grava log vindo da webview): sem segredo, sem quebra de linha forjando entrada, com tamanho
   limitado e rotação.
6. **Erro devolvido à webview:** sem caminho local, ponteiro ou detalhe interno.

## Passo 5 — Checklist das classes de bug

Abra os blocos que as sondas indicaram; os blocos "sempre" vão em toda revisão. Lista completa e como separar uma
classe da outra: `references/classes.md`.

- **Fronteira do unsafe (sempre):** função segura que alcança UB; `transmute`; aritmética e cast de ponteiro; layout
  `repr(C)`; discriminante de enum; falta de `// SAFETY:`; `debug_assert!(…)` como única guarda.
- **Memória (se há unsafe):** leitura não inicializada, `set_len`, free inválido, uso depois de liberar, free duplo,
  estouro de buffer, union, panic no meio de estado inconsistente.
- **Panic e negação de serviço (sempre):** `unwrap`/`expect`/índice/fatia de `str` com dado de fora, conta que
  transborda, `assert!(…)` alcançável, `RefCell` emprestado duas vezes, alocação pelo tamanho que o atacante manda,
  recursão sem limite em dado aninhado.
- **Win32 e callbacks (desktop):** procedimento de janela (`extern "system" fn`) **não pode deixar panic escapar**
  (unwind atravessando FFI é UB ou aborta): o corpo precisa de `catch_unwind` ou de código que não entra em panic;
  `GWLP_USERDATA` e ponteiros guardados na janela vivem até o `WM_NCDESTROY`; handle (`HWND`, `HRGN`, `HANDLE`)
  liberado uma vez só e pela função certa.
- **FFI (libmpv):** `CString` vivo durante a chamada (nada de `CString::new(..).unwrap().as_ptr()` em temporário);
  handle do mpv não usado depois de destruído; callback de evento sem panic; quem aloca libera (memória do mpv com a
  função do mpv).
- **Concorrência (se há threads):** lock duplo, ordem de locks invertida (ABBA), lock segurado durante chamada que
  bloqueia ou durante `send`, canal sem leitor, `Atomic` com `Ordering` fraco demais para o que protege, `unsafe impl
  Send/Sync`, `static mut`. Thread que dá panic com lock segurado envenena o `Mutex`: o `lock().unwrap()` seguinte
  derruba outra thread.
- **Async (se há async):** chamada bloqueante (`std::fs`, `thread::sleep`, `std::sync::Mutex` segurado no `.await`)
  dentro de tarefa async; cancelamento no meio de `select! { … }` perdendo dado.
- **Tratamento de erro:** `Result` descartado com `let _ =` em operação que importa, panic em `Drop`, conversão que
  perde dado (`as` que trunca, `from_utf8_lossy` em dado que é comparado), `BufWriter` sem `flush`.
- **Lógica:** `Ord`/`Eq`/`Hash` incoerentes, comparação de texto sensível a maiúscula onde não deveria, float com
  `NaN`, chave de coleção mudada depois de inserida.
- **Entrada e SO:** `join` com caminho vindo de fora (componente absoluto troca a base, `..` sai da pasta),
  verificação e uso do mesmo caminho em momentos diferentes (TOCTOU).
- **Vazamento:** endereço de ponteiro (`{:p}`, `as usize`) indo para log ou para a webview.
- **Higiene:** `[lints]` no `Cargo.toml`, `rust-version` coerente, API depreciada, dependência fixada (`=x.y.z`) sem
  motivo anotado.

## Passo 6 — Julgar cada achado

Para cada achado, confira o fluxo de verdade: de onde vem o dado, se a entrada do atacante chega lá, o que já barra.

**Veredito:**

- `TRUE_POSITIVE`: o caminho existe e o dado do atacante chega.
- `LIKELY_TP`: o caminho parece existir, falta uma prova. **Na dúvida entre TP e FP, fique com `LIKELY_TP`.**
- `LIKELY_FP`: há uma defesa provável que você não confirmou toda.
- `FALSE_POSITIVE`: a defesa existe e cobre o caso.
- `OUT_OF_SCOPE`: só dispara fora do modelo de ameaça (configuração local, linha de comando, ambiente).

Falta de endurecimento sem caminho de ataque (sem `// SAFETY:`, sem `[lints]`) é TP de severidade **baixa**.

**Severidade** (modelo: a webview é o atacante):

| Nível | Exemplos |
| --- | --- |
| Crítica | execução de código (comando do player que roda programa, URL que abre executável), fuga da sandbox da webview, segredo do keyring lido pela webview |
| Alta | SSRF ou token enviado a outro host, leitura de arquivo local, panic com entrada do atacante que derruba o app, transmute ou ponteiro alcançável pela webview |
| Média | negação de serviço em condição estreita, `Result` descartado que deixa estado errado, injeção no log, cancelamento sem segurança |
| Baixa | UB só teórico, falta de `// SAFETY:` ou de `[lints]`, endurecimento de CSP |

Ajustes:

- **Desce um nível:** há `// SAFETY:` que se sustenta; o ataque precisa vencer uma corrida; só dispara com
  configuração fora do padrão.
- **Sobe um nível:** toca autenticação, segredo ou deserialização de bytes do atacante; o comando é chamável por
  qualquer página da webview.
- **Panic dentro de `Drop` ou de callback FFI:** no mínimo média.

Erros a evitar: chamar todo `unsafe` de crítico; esquecer o modelo de ameaça; rebaixar `unwrap` só porque "Rust é
seguro".

**Racionalizações a recusar:**

- "Compilou, então está certo": o compilador não prova nada sobre `unsafe`, panic, deadlock nem ABI de FFI.
- "O `unwrap` nunca falha, está comentado": registre como baixa e mostre a prova ou a falta dela.
- "Não tem `unsafe`, posso pular": panic por entrada, corrida em atômico e panic em `Drop` continuam.
- "Não achei nada, não preciso julgar": zero achados também se confere (releia o passo 4).

## Passo 7 — Achado e relatório

Cada achado, em português:

```markdown
### RR-<n> — <título curto>

- Classe: <classe, ex.: panic-dos/unwrap-on-untrusted, tauri/argumento-de-comando>
- Local: `caminho/arquivo.rs:<linha>` — função `<nome>`
- Veredito: TRUE_POSITIVE | LIKELY_TP | LIKELY_FP | FALSE_POSITIVE | OUT_OF_SCOPE
- Severidade: crítica | alta | média | baixa
- Confiança: alta | média | baixa

**Descrição.** O que está errado.
**Código.** O trecho (poucas linhas).
**Fluxo do dado.** Da entrada do atacante até aqui.
**Impacto.** O que o atacante ganha.
**Recomendação.** A mudança mínima.
```

Relatório: contexto do passo 1, sondas e blocos abertos, achados por severidade (só TP e LIKELY_TP na lista
principal; os outros num apêndice curto, com o motivo), e por fim **sugestões ao humano**:

- `cargo clippy --all-targets -- -W clippy::unwrap_used -W clippy::undocumented_unsafe_blocks`
- `cargo audit` e `cargo deny check` (dependências com aviso de segurança e licenças)
- `cargo miri test` no núcleo, se houver teste sem FFI

Não rode nenhum desses comandos por conta própria, não instale ferramenta e não compile. Se o humano rodar e colar a
saída, use-a como mais uma evidência.

Revisão não é correção: não mude o código sem pedido. Quem escreveu o código não valida a própria revisão.
