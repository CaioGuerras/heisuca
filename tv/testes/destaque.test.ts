import { test } from 'node:test';
import assert from 'node:assert/strict';
import { duracao, legendaCartao, metaDestaque, nomeDestaque, progresso } from '../src/nucleo/destaque.ts';

const MIN = 600_000_000;

test('destaque: duração em h e min', () => {
  assert.equal(duracao(100 * MIN), '1 h 40 min');
  assert.equal(duracao(120 * MIN), '2 h');
  assert.equal(duracao(24 * MIN), '24 min');
  assert.equal(duracao(0), '');
  assert.equal(duracao(undefined), '');
});

test('destaque: meta do filme, da série e do episódio', () => {
  assert.deepEqual(metaDestaque({ Type: 'Movie', ProductionYear: 2020, RunTimeTicks: 100 * MIN, OfficialRating: 'L' }),
    { classificacao: 'L', texto: '2020 · 1 h 40 min · L' });
  assert.deepEqual(metaDestaque({ Type: 'Series', ProductionYear: 2023, RunTimeTicks: 24 * MIN }),
    { classificacao: '', texto: '2023' });
  assert.deepEqual(metaDestaque({ Type: 'Episode', Name: 'Veneno', ParentIndexNumber: 1, IndexNumber: 9, RunTimeTicks: 24 * MIN }),
    { classificacao: '', texto: '24 min' });
});

test('destaque: nome grande e legenda do cartão', () => {
  assert.equal(nomeDestaque({ Type: 'Episode', Name: 'Veneno', SeriesName: 'Diários' }), 'Diários');
  assert.equal(nomeDestaque({ Type: 'Movie', Name: 'Soul' }), 'Soul');
  assert.equal(legendaCartao({ Type: 'Episode', Name: 'Veneno', SeriesName: 'Diários', ParentIndexNumber: 1, IndexNumber: 9 }), 'Diários · T1E9');
  assert.equal(legendaCartao({ Type: 'Movie', Name: 'Soul' }), 'Soul');
});

test('destaque: barra de progresso do começado e do concluído', () => {
  assert.equal(progresso({ UserData: { PlayedPercentage: 42.4 } }), 0.42);
  assert.equal(progresso({ UserData: { PlayedPercentage: 42, Played: true } }), 0.42);
  assert.equal(progresso({ UserData: { PlayedPercentage: 100 } }), 1);
  assert.equal(progresso({}), 0);
});
