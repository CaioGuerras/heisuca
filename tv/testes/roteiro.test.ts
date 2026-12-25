import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Checagem, estadoDoPasso, fecharPasso, linhaDoPasso, MAO, posCartao, resumoRoteiro, segundosDe, telemetriaDoPasso, tituloDoResumo } from '../src/nucleo/roteiro.ts';

test('Checagem junta só as falhas e as notas', () => {
  const c = new Checagem();
  assert.equal(c.confere(true, 'a'), true);
  assert.equal(c.confere(0, 'b'), false);
  c.nota('3 botões');
  const r = fecharPasso('Grade', c, 1234.6);
  assert.deepEqual(r, { nome: 'Grade', ok: false, falhas: ['b'], notas: ['3 botões'], ms: 1235 });
});

test('erro no passo vira falha; sem falha o passo passa', () => {
  assert.equal(fecharPasso('X', new Checagem(), 10).ok, true);
  const r = fecharPasso('X', new Checagem(), 10, 'quebrou');
  assert.equal(r.ok, false);
  assert.deepEqual(r.falhas, ['erro: quebrou']);
});

test('linha do passo mostra notas quando passa e falhas quando falha', () => {
  assert.equal(linhaDoPasso({ nome: 'A', ok: true, falhas: [], notas: ['n1', 'n2'], ms: 0 }), '✔ A — n1 · n2');
  assert.equal(linhaDoPasso({ nome: 'B', ok: false, falhas: ['f'], notas: ['n'], ms: 0 }), '✘ B — f');
  assert.equal(linhaDoPasso({ nome: 'C', ok: true, falhas: [], notas: [], ms: 0 }), '✔ C');
});

test('resumo conta OK, feitos, falhas e segundos', () => {
  const p = [
    { nome: 'A', ok: true, falhas: [], notas: [], ms: 1500 },
    { nome: 'B', ok: false, falhas: ['x'], notas: [], ms: 2600 },
  ];
  assert.deepEqual(resumoRoteiro(p, 11, true), { ok: 1, feitos: 2, total: 11, parado: true, falharam: ['B'], segundos: 4 });
});

test('telemetria do passo é curta (no máximo 6 falhas e 6 notas)', () => {
  const muitas = Array.from({ length: 9 }, (_, i) => 'f' + i);
  const t = telemetriaDoPasso(2, { nome: 'P', ok: false, falhas: muitas, notas: muitas, ms: 5 });
  assert.equal(t.p, 3);
  assert.equal(t.f.length, 6);
  assert.equal(t.d.length, 6);
  assert.ok(JSON.stringify(t).length < 1500);
});

test('posição do cartão e relógio do OSD', () => {
  assert.deepEqual(posCartao('2-5'), [2, 5]);
  assert.equal(posCartao(null), null);
  assert.equal(posCartao('x-1'), null);
  assert.equal(segundosDe('1:02:03'), 3723);
  assert.equal(segundosDe('12:34'), 754);
  assert.equal(segundosDe('—'), -1);
  assert.equal(segundosDe(''), -1);
});

test('três testes ficam à mão', () => { assert.equal(MAO.length, 3); });

test('passo pulado não conta como OK nem como falha, e aparece como pulado', () => {
  const c = new Checagem(); c.pular('sem TV ao vivo nesta conta');
  const r = fecharPasso('Canais', c, 10);
  assert.deepEqual(r, { nome: 'Canais', ok: true, falhas: [], notas: [], ms: 10, pulado: 'sem TV ao vivo nesta conta' });
  assert.equal(linhaDoPasso(r), '– Canais — pulado: sem TV ao vivo nesta conta');
  assert.equal(estadoDoPasso(r), 'pulado');
  const ok = { nome: 'A', ok: true, falhas: [], notas: [], ms: 0 };
  const res = resumoRoteiro([ok, r], 2, false);
  assert.equal(res.ok, 1); assert.deepEqual(res.falharam, []); assert.equal(res.pulados, 1);
  assert.equal(tituloDoResumo(res), '1 de 2 OK, 1 pulado');
  assert.equal(tituloDoResumo(resumoRoteiro([ok, ok], 2, false)), '2 de 2 OK');
  assert.equal(tituloDoResumo(resumoRoteiro([ok], 2, true)), '1 de 2 OK (parado pelo controle)');
  assert.equal(telemetriaDoPasso(11, r).pulado, 'sem TV ao vivo nesta conta');
  assert.equal('pulado' in telemetriaDoPasso(0, ok), false);
});
test('erro num passo pulado continua sendo falha', () => {
  const c = new Checagem(); c.pular('x');
  const r = fecharPasso('P', c, 1, 'quebrou');
  assert.equal(r.ok, false); assert.equal(estadoDoPasso(r), 'ruim');
});
