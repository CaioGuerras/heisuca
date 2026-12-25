import { test } from 'node:test';
import assert from 'node:assert/strict';
import { resumoBytes } from '../src/nucleo/resumo.ts';

test('resumo de bytes: mesmo conteúdo = mesmo resumo; muda um byte, muda o resumo', () => {
  const a = new Uint8Array([1, 2, 3, 4, 5]), b = new Uint8Array([1, 2, 3, 4, 5]), c = new Uint8Array([1, 2, 3, 4, 6]);
  assert.equal(resumoBytes(a), resumoBytes(b));
  assert.notEqual(resumoBytes(a), resumoBytes(c));
  assert.notEqual(resumoBytes(new Uint8Array([0])), resumoBytes(new Uint8Array([0, 0])));
  assert.equal(resumoBytes(new Uint8Array(0)), '0-811c9dc5-1505');
});

test('resumo de bytes: 8 MB em tempo de TV', () => {
  const g = new Uint8Array(8 * 1024 * 1024).map((_, i) => i * 31);
  const t = performance.now();
  resumoBytes(g);
  assert.ok(performance.now() - t < 500);
});
