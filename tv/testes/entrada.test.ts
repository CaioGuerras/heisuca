import { test } from 'node:test';
import assert from 'node:assert/strict';
import { textoPrazoQc, moverEntrada } from '../src/nucleo/entrada.ts';

test('QC: dez minutos desde a chegada; intervalos atrasados não acumulam desvio', () => {
  const chegou = 1000000;
  assert.equal(textoPrazoQc(chegou, chegou), 'Expira em 10:00');
  assert.equal(textoPrazoQc(chegou, chegou + 1000), 'Expira em 9:59');
  assert.equal(textoPrazoQc(chegou, chegou + 123456), 'Expira em 7:57');
  assert.equal(textoPrazoQc(chegou, chegou + 599001), 'Expira em 0:01');
  assert.equal(textoPrazoQc(chegou, chegou + 600000), 'Expira em 0:00');
  assert.equal(textoPrazoQc(chegou, chegou + 900000), 'Expira em 0:00');
  assert.equal(textoPrazoQc(chegou + 900000, chegou + 900000), 'Expira em 10:00');
});

test('entrada: código alcança os dois caminhos secundários e retorna por setas', () => {
  assert.equal(moverEntrada(4, 'baixo', false), 6);
  assert.equal(moverEntrada(6, 'direita', false), 5);
  assert.equal(moverEntrada(5, 'esquerda', false), 6);
  assert.equal(moverEntrada(6, 'cima', false), 4);
  assert.equal(moverEntrada(5, 'cima', false), 4);
});

test('entrada: formulário alcança servidor, usuário, senha e Entrar, inclusive com Feito do IME', () => {
  assert.equal(moverEntrada(1, 'cima', true), 0);
  for (let n = 0; n < 3; n++) {
    assert.equal(moverEntrada(n, 'baixo', true), n + 1);
    assert.equal(moverEntrada(n, 'imeFeito', true), n + 1);
    assert.equal(moverEntrada(n + 1, 'cima', true), n);
  }
  assert.equal(moverEntrada(3, 'baixo', true), 3);
  assert.equal(moverEntrada(0, 'cima', true), 0);
});
