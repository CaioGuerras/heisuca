import { test } from 'node:test';
import assert from 'node:assert/strict';
import { incluirPerfil, inicial, MAX_PERFIS, MAX_PERFIS_SERVIDOR, moverPerfil, perfisDoServidor, tirarPerfil } from '../src/nucleo/perfis.ts';

const p = (usuarioId: string, servidor = 'https://a', servidorId?: string) =>
  ({ servidor, servidorId, usuarioId, token: 't' + usuarioId + servidor, nome: usuarioId });

test('incluir põe no começo sem repetir o mesmo usuário do mesmo servidor', () => {
  let l = incluirPerfil([], p('u1'));
  l = incluirPerfil(l, p('u2'));
  l = incluirPerfil(l, { ...p('u1'), token: 'novo' });
  assert.deepEqual(l.map(x => x.usuarioId), ['u1', 'u2']);
  assert.equal(l[0].token, 'novo');
  // mesmo usuarioId em outro servidor é outro perfil
  l = incluirPerfil(l, p('u1', 'https://b'));
  assert.equal(l.length, 3);
});

test('incluir guarda até 24 no total; Perfis exibe até 8 por servidor', () => {
  assert.equal(MAX_PERFIS, 24);
  assert.equal(MAX_PERFIS_SERVIDOR, 8);
  let l: ReturnType<typeof p>[] = [];
  for (let i = 0; i < MAX_PERFIS + 3; i++) l = incluirPerfil(l, p('u' + i));
  assert.equal(l.length, MAX_PERFIS);
  assert.equal(l[0].usuarioId, 'u' + (MAX_PERFIS + 2));
  assert.equal(perfisDoServidor(l, l[0]).length, MAX_PERFIS_SERVIDOR);
});

test('servidorId vale mais que o endereço (o mesmo servidor por outro endereço)', () => {
  const l = incluirPerfil([p('u1', 'https://a', 'S')], p('u1', 'http://lan', 'S'));
  assert.equal(l.length, 1);
});

test('tirar e perfis do servidor (o atual primeiro)', () => {
  const l = [p('u1'), p('u2'), p('u3', 'https://b'), p('u4')];
  assert.deepEqual(tirarPerfil(l, p('u2')).map(x => x.usuarioId), ['u1', 'u3', 'u4']);
  assert.deepEqual(perfisDoServidor(l, p('u4')).map(x => x.usuarioId), ['u4', 'u1', 'u2']);
  assert.deepEqual(perfisDoServidor([], p('u9')).map(x => x.usuarioId), ['u9']);
});

test('moverPerfil em grade de 5 colunas', () => {
  assert.equal(moverPerfil(0, 'esquerda', 3), 0);
  assert.equal(moverPerfil(0, 'direita', 3), 1);
  assert.equal(moverPerfil(2, 'direita', 3), 2);
  assert.equal(moverPerfil(4, 'direita', 9), 4);   // fim da linha
  assert.equal(moverPerfil(1, 'baixo', 9), 6);
  assert.equal(moverPerfil(4, 'baixo', 7), 6);     // linha de baixo mais curta: vai ao último
  assert.equal(moverPerfil(6, 'cima', 7), 1);
  assert.equal(moverPerfil(2, 'baixo', 3), 2);     // sem linha abaixo
});

test('inicial', () => {
  assert.equal(inicial(' ana'), 'A');
  assert.equal(inicial(''), '?');
});
