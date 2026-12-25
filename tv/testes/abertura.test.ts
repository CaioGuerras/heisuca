import { test } from 'node:test';
import assert from 'node:assert/strict';
import { esperaNovaTentativa, estadoDaSonda } from '../src/nucleo/abertura.ts';

test('sonda: 2xx ok, 401/403 recusado, rede offline, 5xx erro (ou offline sem rede no aparelho)', () => {
  assert.equal(estadoDaSonda(200, true), 'ok');
  assert.equal(estadoDaSonda(204, true), 'ok');
  assert.equal(estadoDaSonda(401, true), 'recusado');
  assert.equal(estadoDaSonda(403, false), 'recusado');
  assert.equal(estadoDaSonda('rede', true), 'offline');
  assert.equal(estadoDaSonda(502, true), 'erro');
  assert.equal(estadoDaSonda(500, false), 'offline');
  assert.equal(estadoDaSonda(404, true), 'erro');
});

test('novas tentativas sem conexão: 5 s, 10 s e depois 30 s', () => {
  assert.deepEqual([1, 2, 3, 4, 9].map(esperaNovaTentativa), [5000, 10000, 30000, 30000, 30000]);
});
