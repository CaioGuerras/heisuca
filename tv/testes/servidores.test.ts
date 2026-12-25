import { test } from 'node:test';
import assert from 'node:assert/strict';
import { listarServidores, moverServidor, rolagemServidor } from '../src/nucleo/servidores.ts';
import { prepararTroca } from '../src/trocar-servidor.ts';
import { incluirPerfil, perfisDoServidor, MAX_PERFIS } from '../src/nucleo/perfis.ts';
import type { Sessao } from '../comum/api/tipos.ts';

const perfil = (id: string, tipo: 'plex' | 'jellyfin' = 'jellyfin', usuarioId = 'u'): Sessao =>
  ({ tipo, servidor: 'https://' + id, servidorId: id, usuarioId, nome: usuarioId, nomeServidor: id, token: 'teste' });
const recurso = (id: string, contaId = 'conta') => ({ contaId,
  recurso: { clientIdentifier: id, name: id, accessToken: 'teste', connections: [] } });

test('lista põe o atual primeiro, depois último uso; escolhe o perfil mais recente e não altera as entradas', () => {
  const atual = perfil('jf');
  const recente = perfil('p', 'plex', 'mais-recente');
  const perfis = [recente, perfil('outro'), perfil('p', 'plex', 'antigo'), atual];
  const copia = JSON.stringify(perfis);
  const lista = listarServidores(perfis, atual, []);
  assert.deepEqual(lista.map(x => x.nome), ['jf', 'p', 'outro']);
  assert.equal(lista[0].emUso, true);
  assert.equal(lista[1].emUso, false);
  assert.equal(lista[1].perfil, recente);
  assert.equal(JSON.stringify(perfis), copia);
});

test('deduplica endereço alternativo e recursos Plex pelo clientIdentifier, inclusive entre contas', () => {
  const atual = perfil('jf');
  const p = perfil('p', 'plex');
  const lista = listarServidores([p, { ...p, servidor: 'https://alternativo' }], atual,
    [recurso('p'), recurso('novo'), recurso('novo', 'segunda'), recurso('novo')]);
  assert.deepEqual(lista.map(x => x.chave), ['jellyfin:jf', 'plex:p', 'plex:novo']);
  assert.equal(lista[1].contas.length, 1);
  assert.equal(lista[2].contas.length, 2);
  assert.equal(lista[2].perfil, undefined);
  assert.equal(lista[2].tipo, 'plex');
});

test('sem servidorId, deduplica os perfis pelo endereço', () => {
  const atual = { ...perfil('jf'), servidorId: undefined };
  assert.equal(listarServidores([atual, { ...atual, usuarioId: 'outro' }], atual, []).length, 1);
});

test('guarda 24 no total e exibe só 8 perfis do servidor atual', () => {
  assert.equal(MAX_PERFIS, 24);
  const jf = perfil('jf');
  let lista = [jf];
  for (let n = 0; n < 15; n++) lista = incluirPerfil(lista, perfil('plex' + n, 'plex'));
  assert.ok(lista.includes(jf));
  for (let n = 0; n < 12; n++) lista = incluirPerfil(lista, perfil('jf', 'jellyfin', 'u' + n));
  assert.equal(lista.length, 24);
  assert.equal(perfisDoServidor(lista, jf).length, 8);
});

test('navega verticalmente com Adicionar no fim e mantém o foco dentro das seis linhas', () => {
  assert.equal(moverServidor(0, 'cima', 15), 0);
  assert.equal(moverServidor(0, 'baixo', 15), 1);
  assert.equal(moverServidor(14, 'baixo', 15), 14);
  assert.equal(moverServidor(2, 'direita', 15), 2);
  for (let i = 0; i < 30; i++) {
    const y = i * 76 - rolagemServidor(i);
    assert.ok(y >= 0 && y <= 380);
  }
});

test('perfil válido troca sem conectar pela conta nem esquecer o perfil', async () => {
  const s = perfil('p', 'plex');
  const alvo = listarServidores([s], perfil('jf'), [])[1];
  const resultado = await prepararTroca(alvo, new AbortController().signal, {
    perfilVale: async p => { assert.equal(p, s); return true; },
    esquecerPerfil: () => assert.fail('não deve esquecer'), conectar: async () => assert.fail('não deve conectar'),
    restaurar: () => assert.fail('não deve restaurar'),
  });
  assert.deepEqual(resultado, { sessao: s, origem: 'perfil' });
});

test('perfil vencido é esquecido antes da reconexão; sem conta devolve falha', async () => {
  const s = perfil('p', 'plex');
  const alvo = listarServidores([s], perfil('jf'), [])[1];
  const passos: string[] = [];
  const acesso = { perfilVale: async () => false,
    esquecerPerfil: () => { passos.push('esqueceu'); },
    conectar: async () => { passos.push('conectou'); return s; }, restaurar: () => assert.fail() };
  assert.deepEqual(await prepararTroca(alvo, new AbortController().signal, acesso), { sessao: s, origem: 'conta' });
  assert.deepEqual(passos, ['esqueceu', 'conectou']);
  assert.equal(await prepararTroca(alvo, new AbortController().signal, { ...acesso, conectar: async () => null }), null);
});

test('Voltar durante a validação não esquece nem troca', async () => {
  const ctl = new AbortController();
  const alvo = listarServidores([perfil('p', 'plex')], perfil('jf'), [])[1];
  const resultado = await prepararTroca(alvo, ctl.signal, {
    perfilVale: async () => { ctl.abort(); return false; },
    esquecerPerfil: () => assert.fail(), conectar: async () => assert.fail(), restaurar: () => assert.fail(),
  });
  assert.equal(resultado, null);
});

test('Voltar no último instante da conexão restaura a sessão anterior sem trocar', async () => {
  const ctl = new AbortController();
  const alvo = listarServidores([], perfil('jf'), [recurso('p')])[1];
  const s = perfil('p', 'plex');
  let restaurada = false;
  assert.equal(await prepararTroca(alvo, ctl.signal, {
    perfilVale: async () => assert.fail(), esquecerPerfil: () => assert.fail(),
    conectar: async () => { ctl.abort(); return s; },
    restaurar: p => { assert.equal(p, s); restaurada = true; },
  }), null);
  assert.equal(restaurada, true);
});
