import { test } from 'node:test';
import assert from 'node:assert/strict';
import { compararVersao, escolherNovidade, feedsDoCanal, lerFeed, pastaDoCanal } from '../src/nucleo/versao.ts';

test('versão: compara por número, não por texto', () => {
  assert.equal(compararVersao('0.4.10', '0.4.9'), 1);
  assert.equal(compararVersao('0.4.9', '0.4.10'), -1);
  assert.equal(compararVersao('1.0', '1.0.0'), 0);
  assert.equal(compararVersao('0.5.0-beta', '0.5.0'), 0);
  assert.equal(compararVersao('dev', '0.0.1'), -1);
});

test('versão: feed válido, lixo e arquivo fora do padrão', () => {
  assert.deepEqual(lerFeed({ versao: '0.5.0', arquivo: 'heisuca-tv-beta-0.5.0.wgt', notas: 'x' }, 'beta'),
    { versao: '0.5.0', arquivo: 'heisuca-tv-beta-0.5.0.wgt', notas: 'x', canal: 'beta' });
  assert.equal(lerFeed(null, 'beta'), null);
  assert.equal(lerFeed('0.5.0', 'beta'), null);
  assert.equal(lerFeed({ versao: '0.5', arquivo: '../x.wgt' }, 'beta'), null);
  assert.equal(lerFeed({ versao: '0.5.0<script>', arquivo: 'a.wgt' }, 'beta'), null);
  assert.equal(lerFeed({ versao: '0.5.0', arquivo: 'a.apk' }, 'beta'), null);
  assert.equal(lerFeed({ versao: '0.5.0', arquivo: 'a.wgt', notas: 'n'.repeat(900) }, 'beta')!.notas.length, 600);
});

test('versão: a LG lê a pasta própria e só aceita .ipk; a Samsung só .wgt', () => {
  assert.equal(pastaDoCanal('beta', true), 'lg-beta');
  assert.equal(pastaDoCanal('estavel', true), 'lg-estavel');
  assert.equal(pastaDoCanal('beta'), 'beta');
  const lg = { versao: '0.10.3', arquivo: 'heisuca-tv-lg-beta-0.10.3.ipk', notas: '' };
  assert.equal(lerFeed(lg, 'beta', true)!.arquivo, lg.arquivo);
  assert.equal(lerFeed(lg, 'beta'), null);
  assert.equal(lerFeed({ versao: '0.10.3', arquivo: 'a.wgt' }, 'beta', true), null);
  assert.equal(lerFeed({ versao: '0.10.3', arquivo: '../a.ipk' }, 'beta', true), null);
});

test('versão: o Beta lê Beta e Estável; o teste não lê nada', () => {
  assert.deepEqual(feedsDoCanal('beta'), ['beta', 'estavel']);
  assert.deepEqual(feedsDoCanal('estavel'), ['estavel']);
  assert.deepEqual(feedsDoCanal('teste'), []);
});

test('versão: avisa só a mais nova e só se passar da instalada', () => {
  const b = { versao: '0.5.1', arquivo: 'b.wgt', notas: '', canal: 'beta' as const };
  const e = { versao: '0.5.0', arquivo: 'e.wgt', notas: '', canal: 'estavel' as const };
  assert.equal(escolherNovidade('0.5.1', [b, e]), null);
  assert.equal(escolherNovidade('0.5.0', [b, e]), b);
  assert.equal(escolherNovidade('0.4.9', [null, e]), e);
  assert.equal(escolherNovidade('0.4.9', [null, null]), null);
});
