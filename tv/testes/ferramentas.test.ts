import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { INTERVALO_MS, TOQUES, contarToque, novaSequencia, soltar } from '../src/nucleo/ferramentas.ts';

// Toque = desce a tecla (contarToque) e sobe (soltar), como no controle.
function tocar(s: ReturnType<typeof novaSequencia>, agora: number) { const r = contarToque(s, agora); soltar(s); return r; }

test('ferramentas: → 7 vezes seguidas liga; antes disso nada', () => {
  const s = novaSequencia();
  const r = Array.from({ length: TOQUES }, (_, k) => tocar(s, 1000 + k * 250));
  assert.deepEqual(r, [false, false, false, false, false, false, true]);
  assert.equal(s.n, 0, 'zera depois de ligar');
  assert.equal(tocar(s, 3000), false, 'o 8º toque começa outra contagem');
});

test('ferramentas: pausa maior que o intervalo recomeça a contagem', () => {
  const s = novaSequencia();
  for (let k = 0; k < TOQUES - 1; k++) tocar(s, k * 200);
  assert.equal(tocar(s, (TOQUES - 2) * 200 + INTERVALO_MS + 1), false);
  assert.equal(s.n, 1);
});

test('ferramentas: segurar → (repetição da tecla, sem soltar) não liga', () => {
  const s = novaSequencia();
  const r = Array.from({ length: 30 }, (_, k) => contarToque(s, k * 100));
  assert.ok(!r.includes(true));
  assert.equal(s.n, 1, 'só o primeiro desce conta');
});

test('nenhuma tela mostra "Beta": uma versão pública só', () => {
  const pasta = new URL('../src/telas/', import.meta.url);
  for (const n of readdirSync(pasta).filter(f => f.endsWith('.tsx'))) {
    const fonte = readFileSync(new URL(n, pasta), 'utf8').replace(/\/\*[\s\S]*?\*\/|\/\/.*$/gm, '');
    assert.ok(!/\bBeta\b/.test(fonte), `${n} ainda escreve Beta`);
  }
});

test('Estável: Teste completo, amarela e ?roteiro=1 dependem das ferramentas ligadas, não do canal', () => {
  const ler = (n: string) => readFileSync(new URL('../src/' + n, import.meta.url), 'utf8');
  assert.match(ler('roteiro.ts'), /if \(!ferramentas\.ligadas\) return;/);
  const inicio = ler('telas/inicio.tsx');
  assert.match(inicio, /t === 'amarela' && ferramentas\.ligadas/);
  assert.ok(!/__HS_TV_CANAL__/.test(inicio), 'o Início não decide pelo canal');
});
