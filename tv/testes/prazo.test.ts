import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dentroDoPrazo } from '../src/nucleo/prazo.ts';
const depois = <T>(ms: number, v: T) => new Promise<T>(r => setTimeout(() => r(v), ms));

test('fonte pesada não segura a legenda: as prontas saem no prazo e o resto chega depois', async () => {
  const t = Date.now();
  const r = await dentroDoPrazo([depois(1, 'a'), depois(400, 'pesada'), depois(2, 'b')], 60);
  assert.ok(Date.now() - t < 300, 'esperou a pesada');
  assert.deepEqual(r.prontas, ['a', 'b']);
  assert.equal(r.faltam, 1);
  assert.deepEqual(await r.resto, ['pesada']);
});
test('tudo pronto antes do prazo: volta na hora, sem esperar o prazo e sem resto', async () => {
  const t = Date.now();
  const r = await dentroDoPrazo([depois(1, 'a'), Promise.resolve('b')], 5000);
  assert.ok(Date.now() - t < 1000);
  assert.deepEqual(r.prontas, ['a', 'b']);
  assert.equal(r.faltam, 0);
  assert.deepEqual(await r.resto, []);
});
test('fonte que falhou (null ou erro) fica de fora e não derruba as outras', async () => {
  const r = await dentroDoPrazo<string>([Promise.resolve(null), Promise.reject(new Error('rede')), Promise.resolve('c'), depois(80, null)], 20);
  assert.deepEqual(r.prontas, ['c']);
  assert.equal(r.faltam, 1);
  assert.deepEqual(await r.resto, []);
});
test('prazo zero ainda aproveita o que já chegou; lista vazia não espera', async () => {
  const pronta = Promise.resolve('a'); await pronta;
  assert.deepEqual((await dentroDoPrazo([pronta, depois(50, 'b')], 0)).prontas, ['a']);
  assert.deepEqual((await dentroDoPrazo([], 5000)).prontas, []);
});
test('player: ASS não espera todas as fontes, avisa legenda vazia e entrega o resto depois', () => {
  const p = readFileSync(new URL('../src/telas/player.tsx', import.meta.url), 'utf8');
  assert.doesNotMatch(p, /Promise\.all\(\[legendaAss/);
  assert.match(p, /dentroDoPrazo\(/);
  assert.match(p, /acrescentarFontes\(/);
  assert.match(p, /emTexto\('vazia'/);
  assert.match(p, /Esta legenda está vazia no servidor\./);
});
