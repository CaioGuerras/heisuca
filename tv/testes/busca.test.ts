import { test } from 'node:test';
import assert from 'node:assert/strict';
import { COLS_RES, MAX_TEXTO, TECLADO, criarFocoBusca, digitar, moverBusca, teclaEm, teclaFocada, termoBusca } from '../src/nucleo/busca.ts';

test('teclado: toda linha cobre as 7 colunas sem buraco', () => {
  for (const l of TECLADO) {
    let x = 0;
    for (const t of l) { assert.equal(t.x, x); x += t.l; }
    assert.equal(x, 7);
  }
});

test('teclado: anda por tecla e lembra a coluna ao passar pelo Espaço', () => {
  const e = criarFocoBusca();
  assert.equal(teclaFocada(e).v, 'a');
  assert.equal(moverBusca(e, 'esquerda', 0), false);
  moverBusca(e, 'direita', 0); moverBusca(e, 'direita', 0); moverBusca(e, 'direita', 0); moverBusca(e, 'direita', 0);
  assert.equal(teclaFocada(e).v, 'e');
  for (let i = 0; i < 5; i++) moverBusca(e, 'baixo', 0);
  assert.equal(teclaFocada(e).v, 'apagar'); // Apagar cobre as colunas 3 e 4
  moverBusca(e, 'baixo', 0);
  assert.equal(teclaFocada(e).v, ' ');
  assert.equal(moverBusca(e, 'baixo', 0), false);
  moverBusca(e, 'cima', 0); moverBusca(e, 'cima', 0);
  assert.equal(teclaFocada(e).v, '5'); // voltou à coluna 4
  assert.equal(teclaEm(5, 6), 4);
});

test('teclado → resultados → teclado', () => {
  const e = criarFocoBusca();
  e.x = 6; // g
  assert.equal(moverBusca(e, 'direita', 0), false); // sem resultados, fica
  assert.equal(moverBusca(e, 'direita', 12), true);
  assert.equal(e.zona, 'resultados'); assert.equal(e.res, 0);
  moverBusca(e, 'direita', 10); moverBusca(e, 'baixo', 10);
  assert.equal(e.res, 1 + COLS_RES);
  moverBusca(e, 'baixo', 10); // terceira linha tem dois itens (8 e 9)
  assert.equal(e.res, 9);
  assert.equal(moverBusca(e, 'baixo', 10), false);
  assert.equal(moverBusca(e, 'direita', 10), false);
  moverBusca(e, 'esquerda', 10); assert.equal(e.res, 8);
  moverBusca(e, 'esquerda', 10); assert.equal(e.zona, 'teclado');
  // a volta aos resultados lembra o item, limitado a uma lista nova menor
  moverBusca(e, 'direita', 3);
  assert.equal(e.zona, 'resultados'); assert.equal(e.res, 2);
  assert.equal(moverBusca(e, 'cima', 3), false);
});

test('texto: apagar, limpar, espaço e teto', () => {
  assert.equal(digitar('', ' '), '');
  assert.equal(digitar('ab', ' '), 'ab ');
  assert.equal(digitar('ab ', ' '), 'ab ');
  assert.equal(digitar('ab', 'apagar'), 'a');
  assert.equal(digitar('', 'apagar'), '');
  assert.equal(digitar('abc', 'limpar'), '');
  assert.equal(digitar('x'.repeat(MAX_TEXTO), 'y').length, MAX_TEXTO);
  assert.equal(termoBusca(' a '), '');
  assert.equal(termoBusca('ab '), 'ab');
});
