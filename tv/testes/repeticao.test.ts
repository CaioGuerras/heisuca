import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Repetidor } from '../src/nucleo/repeticao.ts';
import { MemoriaFoco } from '../src/nucleo/memoria-foco.ts';
import { criarFoco, mover } from '../src/nucleo/foco.ts';
import { deslocY } from '../src/nucleo/rolagem.ts';

const DIR = 39, OK = 13, VOLTAR = 10009;

/** Simula o controle: segurar `codigo` por `ms`, repetindo a cada `cada` ms; devolve quantas passaram. */
function segurar(r: Repetidor, codigo: number, t: Parameters<Repetidor['baixar']>[1], ms: number, cada = 50, inicio = 0, marcarRepeat = true) {
  let n = 0;
  for (let h = inicio; h <= inicio + ms; h += cada) if (r.baixar(codigo, t, h, h, marcarRepeat && h > inicio)) n++;
  r.soltar(codigo);
  return n;
}

test('repetição: seta segurada anda no máximo uma a cada 110 ms', () => {
  const r = new Repetidor();
  // 1 s a cada 50 ms = 21 eventos; passam o toque e uma repetição a cada 150 ms (o primeiro múltiplo de 50 ≥ 110)
  const n = segurar(r, DIR, 'direita', 1000);
  assert.equal(n, 7); // 0, 150, 300, 450, 600, 750, 900
});

test('repetição: OK e Voltar segurados valem uma vez', () => {
  const r = new Repetidor();
  assert.equal(segurar(r, OK, 'ok', 1000), 1);
  assert.equal(segurar(r, VOLTAR, 'voltar', 1000, 50, 2000), 1);
});

test('repetição: TV que não marca repeat também é freada (mesmo código sem keyup)', () => {
  const r = new Repetidor();
  for (let h = 0; h <= 1000; h += 50) r.baixar(OK, 'ok', h, h, false);
  // sem keyup, só o primeiro passou; depois do keyup o próximo toque passa
  r.soltar(OK);
  assert.equal(r.baixar(OK, 'ok', 1100, 1100), true);
  const s = new Repetidor();
  assert.equal(segurar(s, DIR, 'direita', 1000, 50, 0, false), 7);
});

test('repetição: toques rápidos com keyup no meio passam todos', () => {
  const r = new Repetidor();
  let n = 0;
  for (let h = 0; h < 600; h += 60) { if (r.baixar(DIR, 'direita', h, h)) n++; r.soltar(DIR); }
  assert.equal(n, 10);
  // dois OK seguidos, com keyup, abrem duas coisas (não é repetição)
  assert.equal(r.baixar(OK, 'ok', 1000, 1000), true); r.soltar(OK);
  assert.equal(r.baixar(OK, 'ok', 1080, 1080), true);
});

test('repetição: evento velho na fila é descartado (a grade para quando o dedo sai)', () => {
  const r = new Repetidor();
  assert.equal(r.baixar(DIR, 'direita', 0, 0), true);
  // repetições de 200 ms e 400 ms só chegam aos 900 ms (quadro longo): descartadas
  assert.equal(r.baixar(DIR, 'direita', 200, 900, true), false);
  assert.equal(r.baixar(DIR, 'direita', 400, 900, true), false);
  assert.equal(r.baixar(DIR, 'direita', 850, 900, true), true);
});

test('repetição: trocar de seta no meio é toque novo', () => {
  const r = new Repetidor();
  assert.equal(r.baixar(DIR, 'direita', 0, 0), true);
  assert.equal(r.baixar(DIR, 'direita', 50, 50, true), false);
  assert.equal(r.baixar(40, 'baixo', 60, 60), true);
});

test('rolagem vertical: segurar baixo desce fileira por fileira e para na última', () => {
  const r = new Repetidor();
  const e = criarFoco(6);
  const grade = [20, 20, 20, 20, 20, 20];
  const ys: number[] = [];
  for (let h = 0; h <= 2000; h += 50) {
    if (r.baixar(40, 'baixo', h, h, h > 0) && mover(e, 'baixo', grade, 8)) ys.push(deslocY(e.fileira, 392, 6, 912));
  }
  assert.equal(e.fileira, 5);
  assert.equal(ys.length, 5);
  for (let i = 1; i < ys.length; i++) assert.ok(ys[i] >= ys[i - 1]);
  assert.equal(ys[ys.length - 1], 6 * 392 - 912);
});

test('memória do foco: lembra por tela e esquece a mais antiga', () => {
  const m = new MemoriaFoco<number>(3);
  m.guardar('inicio', 1); m.guardar('titulo:a', 2); m.guardar('busca', 3);
  m.guardar('inicio', 4); // reusar renova
  m.guardar('ajustes', 5);
  assert.equal(m.ler('titulo:a'), undefined);
  assert.equal(m.ler('inicio'), 4);
  assert.equal(m.tamanho, 3);
  m.limpar();
  assert.equal(m.ler('busca'), undefined);
});

test('memória do foco: tela montada antes do limpar não grava depois dele', () => {
  const m = new MemoriaFoco<number>(3);
  const g = m.geracao;           // tela monta
  m.limpar();                    // troca de perfil
  m.guardar('perfis', 1, g);     // a tela desmonta depois: ignorado
  assert.equal(m.ler('perfis'), undefined);
  m.guardar('perfis', 2, m.geracao);
  assert.equal(m.ler('perfis'), 2);
});
