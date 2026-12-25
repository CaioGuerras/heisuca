import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Arraste } from '../src/nucleo/player-hud.ts';
import { criarFocoPainel } from '../src/nucleo/player.ts';

test('toque só confirma 500 ms depois de soltar, uma vez', () => {
  const a = new Arraste();
  assert.equal(a.mover(1, 0, 100000, 1000000), 110000);
  a.soltar(1, 80);
  assert.equal(a.confirmar(579), null);
  assert.equal(a.confirmar(580), 110000);
  assert.equal(a.confirmar(2000), null);
});
test('segurar acelera sem confirmar entre repetições; soltar aguarda', () => {
  const a = new Arraste();
  for (let n = 1; n <= 20; n++) {
    a.mover(1, n * 150, 0, 10000000);
    assert.equal(a.confirmar(n * 150 + 149), null);
  }
  assert.equal(a.alvo, 650000); // 5×10 + 10×30 + 5×60
  a.soltar(-1, 3000); // keyup de outra direção não confirma
  assert.equal(a.confirmar(3500), null);
  a.soltar(1, 3500);
  assert.equal(a.confirmar(3999), null);
  assert.equal(a.confirmar(4000), 650000);
});
test('toques próximos acumulam alvo; nova tecla adia confirmação', () => {
  const a = new Arraste();
  a.mover(1, 0, 100000, 200000);
  a.soltar(1, 50);
  a.mover(1, 400, 101000, 200000);
  assert.equal(a.confirmar(550), null);
  a.soltar(1, 450);
  assert.equal(a.confirmar(950), 120000);
});
test('sem keyup confirma após 1200 ms sem repetição; cancelar descarta', () => {
  const a = new Arraste();
  a.mover(-1, 0, 5000, 100000);
  assert.equal(a.alvo, 0);
  assert.equal(a.confirmar(1199), null);
  assert.equal(a.confirmar(1200), 0);
  a.mover(1, 1300, 90000, 100000);
  assert.equal(a.alvo, 99000);
  a.cancelar();
  assert.equal(a.alvo, -1);
  assert.equal(a.confirmar(9999), null);
});
test('painel entra no áudio marcado e preserva a legenda marcada; áudio ausente usa legenda', () => {
  assert.deepEqual(criarFocoPainel(3, 5), { coluna: 0, linha: [3, 5] });
  assert.deepEqual(criarFocoPainel(-1, 2), { coluna: 1, linha: [0, 2] });
});

test('inverter mantém prévia, reinicia aceleração e ignora keyup antigo', () => {
  const a = new Arraste();
  for (let i = 0; i < 6; i++) a.mover(1, i * 150, 100000, 1000000);
  assert.equal(a.alvo, 180000);
  assert.equal(a.mover(-1, 900, 100000, 1000000), 170000);
  assert.equal(a.soltar(1, 950), false);
  assert.equal(a.espera(1000), 1100);
  assert.equal(a.confirmar(2000), null);
  assert.equal(a.confirmar(2100), 170000);
});
