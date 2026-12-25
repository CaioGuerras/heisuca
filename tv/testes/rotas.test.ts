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

test('biblioteca única: corta títulos e troca a chave; teto conserva a biblioteca no fundo', () => {
  const p = new PilhaTelas<R>();
  p.abrir({tela: 'biblioteca', chave: 'a'});
  for (let i = 0; i < 6; i++) p.abrir({tela: 'titulo', chave: String(i)});
  assert.equal(p.tamanho, 6);
  assert.equal(p.lista[0].tela, 'biblioteca'); assert.equal(p.lista[0].chave, 'a');
  assert.equal(p.lista[1].chave, '1');
  p.abrir({tela: 'biblioteca', chave: 'b'});
  assert.equal(telas(p), 'biblioteca:b');
});
test('teto sem empilhável tira a tela mais funda', () => {
  const p = new PilhaTelas<R>(['titulo'], 2);
  for (const tela of ['busca', 'biblioteca', 'ajustes']) p.abrir({tela});
  assert.equal(telas(p), 'biblioteca ajustes');
  p.abrir({tela: 'titulo', chave: 'x'});
  assert.equal(telas(p), 'ajustes titulo:x');
});
