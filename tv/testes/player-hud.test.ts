import { test } from 'node:test';
import assert from 'node:assert/strict';
import { terminaAs, proximaVersao, mostrarPausa, passoSalto, sequenciaSalto } from '../src/nucleo/player-hud.ts';

test('fim usa hora local em 24 h e cruza meia-noite', () => {
  const agora = new Date(2026, 11, 14, 23, 50, 0);
  assert.equal(terminaAs(1800, 0, agora), 'termina às 00:20');
  assert.equal(terminaAs(1800, 1200, agora), 'termina às 00:00');
  assert.equal(terminaAs(1800, 1800, agora), 'termina às 23:50');
  assert.equal(terminaAs(1800, 1900, agora), 'termina às 23:50');
});

test('fim ignora duração desconhecida e valores inválidos; tempo negativo começa em zero', () => {
  const agora = new Date(2026, 11, 14, 8, 4, 0);
  assert.equal(terminaAs(60, 0, agora), 'termina às 08:05');
  assert.equal(terminaAs(60, -20, agora), 'termina às 08:05');
  for (const total of [0, -1, NaN, Infinity]) assert.equal(terminaAs(total, 0, agora), '');
  assert.equal(terminaAs(60, NaN, agora), '');
});

test('outra versão percorre todas e retorna à primeira', () => {
  const ids = ['4k', '1080p', '720p'];
  assert.equal(proximaVersao(ids, '4k'), '1080p');
  assert.equal(proximaVersao(ids, '1080p'), '720p');
  assert.equal(proximaVersao(ids, '720p'), '4k');
  assert.equal(proximaVersao(ids), '1080p');
  assert.equal(proximaVersao(ids, 'antiga'), '1080p');
});

test('outra versão exige duas fontes distintas e ignora IDs vazios', () => {
  assert.equal(proximaVersao([]), undefined);
  assert.equal(proximaVersao(['a']), undefined);
  assert.equal(proximaVersao(['a', 'a', '']), undefined);
  assert.equal(proximaVersao(['a', '', 'a', 'b'], 'a'), 'b');
});

test('pausa informativa só após cinco segundos pausado sem interação e sem painel', () => {
  assert.equal(mostrarPausa('pausado', false, false, 4999), false);
  assert.equal(mostrarPausa('pausado', false, false, 5000), true);
  assert.equal(mostrarPausa('pausado', false, false, 0), false);
  assert.equal(mostrarPausa('pausado', true, false, 6000), false);
  assert.equal(mostrarPausa('pausado', false, true, 6000), false);
  for (const e of ['tocando', 'buscando', 'carregando', 'fim', 'erro']) {
    assert.equal(mostrarPausa(e, false, false, 6000), false);
  }
});

test('salto acelera nos limites 5/6 e 15/16', () => {
  for (let n = 1; n <= 5; n++) assert.equal(passoSalto(n), 10000);
  for (let n = 6; n <= 15; n++) assert.equal(passoSalto(n), 30000);
  for (const n of [16, 17, 100]) assert.equal(passoSalto(n), 60000);
});

test('sequência zera ao inverter ou parar, mesmo com seekTo ainda em andamento', () => {
  assert.equal(sequenciaSalto(5, 1, 1000, 1, 1449), 6);
  assert.equal(sequenciaSalto(15, -1, 1000, -1, 1100), 16);
  assert.equal(sequenciaSalto(15, 1, 1000, -1, 1100), 1);
  assert.equal(sequenciaSalto(15, -1, 1000, 1, 1100), 1);
  assert.equal(sequenciaSalto(15, 1, 1000, 1, 1450), 1);
  assert.equal(sequenciaSalto(15, 1, 1000, 1, 3000), 1);
});

test('HUD: restante nunca negativo, duração desconhecida e dados inválidos', async () => {
  const { tempoRestante } = await import('../src/nucleo/player-hud.ts');
  assert.equal(tempoRestante(1000, 599), '−6:41');
  assert.equal(tempoRestante(60, 80), '−0:00');
  assert.equal(tempoRestante(0, 0), '');
  assert.equal(tempoRestante(NaN, 0), '');
});
