import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { Arraste } from '../src/nucleo/player-hud.ts';
import { PilhaVoltar } from '../src/nucleo/voltar.ts';

// Executa o trecho de produção com AVPlay e timers controlados; mede seekTo, não só o alvo otimista.
function bancada(aoVivo = false) {
  const fonte = readFileSync(new URL('../src/telas/player.tsx', import.meta.url), 'utf8');
  const trecho = fonte.slice(fonte.indexOf('    let alvoMs = -1;'), fonte.indexOf('    /* ---------- pulo e próximo'));
  const js = ts.transpileModule(`(function() { ${trecho}
    return { saltar, soltar: (d) => { if (arraste.soltar(d, performance.now())) agendarArraste(); } };
  })()`, { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;
  let agora = 0, numero = 0;
  const timers = new Map<number, { fn: () => void; hora: number }>();
  const pilha = new PilhaVoltar();
  const vista = { current: { estado: 'tocando', alvo: -1 } };
  const seeks: { ms: number; fim: () => void }[] = [];
  const c = runInNewContext(js, { aoVivo,
    ponto: { saltou() {} }, Arraste, pilhaVoltar: pilha, vr: vista, vivo: true, geracao: 1, saltos: 0, terminou: false, plano: {},
    performance: { now: () => agora },
    relogio: { segundos: () => 100 },
    av: { getDuration: () => 10000000, seekTo: (ms: number, fim: () => void) => seeks.push({ ms, fim }) },
    mudar: (p: object) => Object.assign(vista.current, p), mostrarOsd() {}, anotar() {}, avisar() {}, relatarJa() {}, descreverErro: String,
    window: { setTimeout: (fn: () => void, ms: number) => { const id = ++numero; timers.set(id, { fn, hora: agora + ms }); return id; } },
    clearTimeout: (id: number) => timers.delete(id),
  });
  const passar = (ms: number) => {
    const fim = agora + ms;
    while (true) {
      const proximo = [...timers.entries()].sort((a, b) => a[1].hora - b[1].hora)[0];
      if (!proximo || proximo[1].hora > fim) break;
      agora = proximo[1].hora; timers.delete(proximo[0]); proximo[1].fn();
    }
    agora = fim;
  };
  return { c, passar, seeks, pilha, vista };
}

test('AVPlay não faz seek durante 3 s segurando, e faz um único seek após soltar', () => {
  const b = bancada();
  for (let i = 0; i < 20; i++) { b.c.saltar(10000); b.passar(150); assert.equal(b.seeks.length, 0); }
  assert.equal(b.vista.current.alvo, 750);
  b.c.soltar(1); b.passar(500);
  assert.equal(b.seeks.length, 0);
  b.passar(2);
  assert.equal(b.seeks.length, 1);
  assert.equal(b.seeks[0].ms, 750000);
  b.seeks[0].fim(); b.passar(5000);
  assert.equal(b.seeks.length, 1);
});
test('Voltar cancela prévia sem sair; ausência de keyup confirma pela rede de segurança', () => {
  const b = bancada();
  b.c.saltar(-10000); b.pilha.voltar(); b.passar(2000);
  assert.equal(b.seeks.length, 0);
  assert.equal(b.vista.current.alvo, -1);
  b.c.saltar(10000); b.passar(1202);
  assert.equal(b.seeks.length, 1);
  assert.equal(b.seeks[0].ms, 110000);
});
test('callback de um seek anterior preserva novo arraste e espera sua confirmação', () => {
  const b = bancada();
  b.c.saltar(10000); b.c.soltar(1); b.passar(502);
  assert.equal(b.seeks.length, 1);
  b.c.saltar(10000); b.passar(150); b.c.saltar(10000);
  b.seeks[0].fim();
  assert.equal(b.vista.current.alvo, 130);
  b.passar(400);
  assert.equal(b.seeks.length, 1);
  b.c.soltar(1); b.passar(502);
  assert.equal(b.seeks.length, 2);
  assert.equal(b.seeks[1].ms, 130000);
});

test('ao vivo: setas e mídia nunca chamam seekTo nem abrem arraste', () => {
  const b = bancada(true);
  for (let i = 0; i < 20; i++) { b.c.saltar(10000); b.c.saltar(-10000); b.passar(150); }
  b.c.soltar(1); b.passar(2000);
  assert.equal(b.seeks.length, 0);
  assert.equal(b.vista.current.alvo, -1);
  assert.equal(b.pilha.voltar(), false);
});
