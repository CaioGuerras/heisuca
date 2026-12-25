import test from 'node:test';
import assert from 'node:assert/strict';
import { rumos } from '../src/nucleo/rumo.ts';
const c = (left: number, top: number, w = 100, h = 100) => ({ left, top, right: left + w, bottom: top + h });

test('ponteiro: primeiro a linha, depois a coluna', () => {
  assert.deepEqual(rumos(c(0, 0), c(300, 300)), ['baixo', 'direita']);
  assert.deepEqual(rumos(c(300, 300), c(0, 0)), ['cima', 'esquerda']);
  assert.deepEqual(rumos(c(0, 0), c(300, 10)), ['direita']);
  assert.deepEqual(rumos(c(0, 0), c(20, 300)), ['baixo']);
});
test('ponteiro: para entrar no menu lateral ou sair dele, o lado vem antes', () => {
  assert.deepEqual(rumos(c(500, 700), c(32, 300), true), ['esquerda', 'cima']);
});
test('ponteiro: programa comprido do guia conta como a mesma coluna; o próprio item não pede seta', () => {
  assert.deepEqual(rumos(c(400, 0, 80), c(300, 200, 900)), ['baixo']);
  assert.deepEqual(rumos(c(5, 5), c(5, 5)), []);
});
