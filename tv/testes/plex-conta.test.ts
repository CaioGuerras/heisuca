import { test } from 'node:test';
import assert from 'node:assert/strict';

// localStorage mínimo (o node não tem)
const mem = new Map<string, string>();
(globalThis as { localStorage?: unknown }).localStorage = {
  getItem: (k: string) => mem.get(k) ?? null, setItem: (k: string, v: string) => void mem.set(k, v),
  removeItem: (k: string) => void mem.delete(k),
};
const { guardarContaPlex, tokenContaPlex, esquecerContaPlex, contasPlexGuardadas } = await import('../src/plex-conta.ts');

test('token da conta Plex: guarda por conta, esquece só a dela e apaga a chave quando esvazia', () => {
  assert.equal(tokenContaPlex('1'), '');
  guardarContaPlex('1', 'aaa'); guardarContaPlex('2', 'bbb');
  assert.equal(tokenContaPlex('1'), 'aaa');
  assert.deepEqual(contasPlexGuardadas(), ['1', '2']);
  esquecerContaPlex('1');
  assert.equal(tokenContaPlex('1'), '');
  assert.equal(tokenContaPlex('2'), 'bbb');
  assert.deepEqual(contasPlexGuardadas(), ['2']);
  esquecerContaPlex('2');
  assert.equal(mem.has('heisuca.tv.plexconta'), false);
  guardarContaPlex('', 'x'); guardarContaPlex('3', '');
  assert.equal(mem.size, 0);
  mem.set('heisuca.tv.plexconta', '[1,2]');   // lixo: lê como vazio
  assert.equal(tokenContaPlex('0'), '');
});
