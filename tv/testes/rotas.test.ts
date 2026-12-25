import { test } from 'node:test';
import assert from 'node:assert/strict';
import { PilhaTelas } from '../src/nucleo/rotas.ts';

type R = { tela: string; chave?: string };
const telas = (p: PilhaTelas<R>) => p.lista.map(r => r.tela + (r.chave ? ':' + r.chave : '')).join(' ');

test('rotas: pilha vazia é o Início; fechar no Início não faz nada', () => {
  const p = new PilhaTelas<R>();
  assert.equal(p.topo, undefined);
  assert.equal(p.fechar(), false);
});

test('rotas: abrir e fechar na ordem; a mesma rota no topo não duplica', () => {
  const p = new PilhaTelas<R>();
  assert.ok(p.abrir({ tela: 'titulo', chave: 'a' }));
  assert.equal(p.abrir({ tela: 'titulo', chave: 'a' }), false);
  assert.ok(p.abrir({ tela: 'player', chave: 'a' }));
  assert.equal(telas(p), 'titulo:a player:a');
  assert.ok(p.fechar());
  assert.equal(p.topo?.tela, 'titulo');
});

test('rotas: tela única volta até ela; título empilha', () => {
  const p = new PilhaTelas<R>();
  p.abrir({ tela: 'busca' });
  p.abrir({ tela: 'titulo', chave: 'a' });
  p.abrir({ tela: 'titulo', chave: 'b' });
  assert.equal(telas(p), 'busca titulo:a titulo:b');
  p.abrir({ tela: 'busca' });
  assert.equal(telas(p), 'busca');
});

test('rotas: teto tira a mais funda; limpar volta ao Início', () => {
  const p = new PilhaTelas<R>(['titulo'], 3);
  for (const c of ['a', 'b', 'c', 'd']) p.abrir({ tela: 'titulo', chave: c });
  assert.equal(telas(p), 'titulo:b titulo:c titulo:d');
  p.limpar();
  assert.equal(p.tamanho, 0);
});
