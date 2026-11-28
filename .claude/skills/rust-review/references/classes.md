# Classes de bug (checklist completa)

Organização em blocos adaptada da `rust-review` da Trail of Bits (CC-BY-SA-4.0; ver `../FONTE.md`). Os nomes das
classes ficam em inglês, como na origem, para facilitar a busca. Cada bloco diz quando abrir.

## 1. Fronteira do unsafe — sempre

| Classe | O que procurar |
| --- | --- |
| unsafe-reaching-api | função `pub` segura que, com argumento válido, alcança UB num bloco `unsafe` |
| transmute-misuse | `transmute` entre tipos de tamanho, alinhamento ou validade diferentes; `bool`/`char`/enum de inteiro solto |
| raw-pointer-arith | `add`/`offset` sem limite conferido; ponteiro fora do objeto |
| pointer-cast | cast de `*const T` para `*mut U` que quebra alinhamento ou aliasing |
| repr-c-layout | struct que cruza FFI sem `#[repr(C)]` ou com campo de layout incerto |
| enum-discriminant | inteiro de fora convertido em enum sem conferir o valor |
| safety-doc | bloco `unsafe` sem `// SAFETY:` ou com justificativa que não se sustenta |
| debug-assert-safety | `debug_assert!(…)` como única guarda de invariante (some no build de release) |

## 2. Memória — se há `unsafe`

| Classe | O que procurar |
| --- | --- |
| uninitialized-read | `MaybeUninit`/`mem::zeroed` lido antes de escrito; `zeroed` em tipo com referência |
| vec-set-len-uninit | `set_len` antes de inicializar os itens |
| invalid-free | liberar ponteiro que não veio do alocador certo |
| use-after-free | ponteiro ou referência usada depois do dono ser liberado |
| double-free | `from_raw` duas vezes no mesmo ponteiro; `Drop` mais `free` manual |
| buffer-overflow-unsafe | cópia (`copy_nonoverlapping`, `get_unchecked`) com tamanho vindo de fora |
| union-ub | leitura do campo errado de `union` |
| panic-unwind-unsafe | panic no meio de estado inconsistente dentro de `unsafe` (deixa memória meio escrita) |

## 3. Concorrência: locks — se há threads

| Classe | O que procurar |
| --- | --- |
| double-lock | o mesmo `Mutex` pego duas vezes na mesma thread |
| lock-order (ABBA) | duas threads pegando dois locks em ordem inversa |
| condvar | `wait` sem laço de condição; aviso perdido |
| channel-starvation | `send` bloqueante em canal cheio sem leitor; lock segurado durante `send`/`recv` |
| once-reentrancy | inicialização de `Once`/`OnceLock` que chama a si mesma |
| reentrancy-unsafe | callback que reentra em código que segura lock ou `RefCell` |

## 4. Concorrência: corrida de dados — se há threads

| Classe | O que procurar |
| --- | --- |
| atomic-race | `Ordering::Relaxed` protegendo dado que outra thread lê; verificar e agir em dois passos |
| unsafe-sync-impl | `unsafe impl Send`/`Sync` em tipo com ponteiro cru ou `Cell` |
| send-sync-bounds | genérico que dispensa `Send`/`Sync` onde precisa |
| shared-memory-race | ponteiro cru compartilhado entre threads sem sincronização |
| static-mut-race | `static mut` lido ou escrito de mais de uma thread |

## 5. Panic e negação de serviço — sempre

| Classe | O que procurar |
| --- | --- |
| resource-exhaustion | `Vec::with_capacity`/`vec![..; n]`/leitura inteira com tamanho vindo de fora |
| unwrap-on-untrusted | `unwrap`/`expect` em `Result`/`Option` que depende de dado de fora |
| arithmetic-overflow | soma, subtração, multiplicação ou cast com dado de fora (em release transborda calado) |
| assertion-reachable | `assert!(…)`/`unreachable!()`/`panic!(…)` alcançável pela entrada |
| out-of-bounds-index | `v[i]` com `i` de fora |
| str-slice-boundary | `&s[a..b]` em texto UTF-8 com índice que pode cair no meio de um caractere |
| refcell-borrow-panic | `borrow_mut` com outro empréstimo vivo (callback reentrante) |

## 6. Recursão — sempre que há dado aninhado

| Classe | O que procurar |
| --- | --- |
| recursion (deserialize/format/drop) | estrutura aninhada de fora sem limite de profundidade: estoura a pilha |

## 7. Tratamento de erro — sempre

| Classe | O que procurar |
| --- | --- |
| result-discarded | `let _ =` ou `.ok();` em operação cujo erro muda o estado |
| drop-panic | panic dentro de `Drop` (durante outro panic, aborta) |
| lossy-from-into | `as` que trunca ou muda sinal; `From` que perde informação |
| lossy-str-conversion | `from_utf8_lossy`/`to_string_lossy` em texto que depois é comparado ou usado como caminho |
| bufwriter-unflushed | `BufWriter` descartado sem `flush` (erro de escrita some) |

## 8. Lógica — sempre

| Classe | O que procurar |
| --- | --- |
| ord-eq-hash | `Ord`, `Eq` e `Hash` que não concordam entre si |
| adversarial-trait | código `unsafe` que confia em `Ord`/`Hash`/`Iterator` de tipo do usuário |
| closure-panic | closure passada a código que não espera panic |
| float-edge | `NaN`, infinito, `-0.0`, comparação com `==` |
| string-comparison | comparação sensível a maiúscula ou a normalização onde não deveria |
| serialize-struct-mismatch | struct serializada e lida com campos diferentes |
| nondeterminism | ordem de `HashMap` usada como se fosse fixa |
| collection-key-mutation | chave mudada depois de inserida em `HashMap`/`BTreeMap` |

## 9. FFI — se há `extern`, `CString`, `c_void`, `repr(C)`

| Classe | O que procurar |
| --- | --- |
| cstring-dangling | `as_ptr()` de `CString` temporário, já liberado no fim da linha |
| abi-mismatch | assinatura `extern`, convenção de chamada ou largura de tipo diferente da declaração do outro lado |
| repr-c-padding | bytes de preenchimento não inicializados saindo pela FFI (vazamento) |
| opaque-pointer | handle opaco usado depois de invalidado, ou de dono incerto |
| foreign-drop | `Drop` do Rust liberando memória que é do outro lado (ou o contrário); alocador trocado |
| closure-ffi | closure registrada como callback C sem `catch_unwind` (panic atravessa a FFI) ou com vida sem limite |
| dyn-trait-ffi | `dyn Trait` (ponteiro largo) reduzido a ponteiro fino na fronteira |

Separar: preenchimento vazando é `repr-c-padding`; layout errado em geral é `repr-c-layout` (bloco 1). Handle usado
depois de invalidado é `opaque-pointer`; quem chama o `free` errado é `foreign-drop`. `Box<dyn Fn>` como callback é
`closure-ffi`; vtable cruzando a fronteira é `dyn-trait-ffi`.

## 10. Layout — se há `repr(packed)`

| Classe | O que procurar |
| --- | --- |
| packed-field-ref | referência a campo de struct `packed` (desalinhada = UB) |

## 11. Async — se há `async`/`.await`

| Classe | O que procurar |
| --- | --- |
| async-blocking | `std::fs`, `thread::sleep`, `std::net`, `recv()` bloqueante ou `std::sync::Mutex` segurado no `.await` dentro de tarefa |
| cancel-safety | `select! { … }` cancelando um futuro que já consumiu dado |
| select-bias | `select! { … }` com viés que deixa um ramo sem vez |

## 12. Higiene — sempre (baixa)

| Classe | O que procurar |
| --- | --- |
| cargo-lint-config | falta de `[lints]` (`unsafe_op_in_unsafe_fn`, `clippy::undocumented_unsafe_blocks`) |
| msrv-mismatch | `rust-version` diferente do que o código usa |
| deprecated-api | API depreciada em uso |

## 13. Recursos — sempre

| Classe | O que procurar |
| --- | --- |
| raw-fd-lifecycle | handle ou descritor fechado duas vezes, ou nunca |
| destructor-skip | `mem::forget`/`ManuallyDrop` pulando limpeza necessária |

## 14. Entrada e SO — se há disco

| Classe | O que procurar |
| --- | --- |
| path-traversal-join | `base.join(entrada)`: componente absoluto troca a base, `..` sai da pasta |
| toctou | `exists`/`metadata` e depois `open` no mesmo caminho, com janela explorável |

Separar: fuga de pasta é `path-traversal-join`; `toctou` só quando a janela entre verificar e usar é explorável por si.

## 15. Vazamento — sempre

| Classe | O que procurar |
| --- | --- |
| pointer-exposure | endereço (`{:p}`, `as usize`, `addr()`) indo para log, erro ou resposta à webview |

## 16. Tauri (próprio do Heisuca) — sempre no desktop

| Classe | O que procurar |
| --- | --- |
| capability-excess | permissão concedida que a janela não usa; plugin com `default` inteiro |
| csp-weak | `unsafe-eval`, `http:` largo, `frame-src`/`object-src` abertos |
| command-arg | argumento de comando usado sem validação (URL, host, método, comando do player, cabeçalho) |
| ssrf-token | requisição para host escolhido pela webview levando token |
| secret-exposure | segredo no log, no erro ou devolvido sem necessidade |
| log-injection | texto da webview gravado sem limite e sem tirar quebra de linha |
| wndproc-panic | panic que pode escapar de `extern "system" fn` (procedimento de janela, gancho) |
