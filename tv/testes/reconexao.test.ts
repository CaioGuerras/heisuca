import { test } from 'node:test';
import assert from 'node:assert/strict';
import { codigoHttp, comPrazo, enquantoValer, erroDoArquivo, ESPERAS, ESTAVEL_S, pedidoPassageiro, Ponto, PrazoEstourado, Reconexao } from '../src/nucleo/reconexao.ts';

test('cinco tentativas com espera crescente, cerca de um minuto no total', () => {
  const r = new Reconexao();
  assert.deepEqual(ESPERAS.map(() => r.proxima()), [2, 5, 10, 20, 30]);
  assert.equal(r.proxima(), -1);
  assert.equal(ESPERAS.reduce((a, b) => a + b), 67);
});

test('429 espera pelo menos 30 s, mesmo na primeira tentativa', () => {
  const r = new Reconexao();
  assert.equal(r.proxima(new Error('/Items/1/PlaybackInfo: 429')), 30);
  assert.equal(r.proxima(new Error('/Items/1/PlaybackInfo: 503')), 5);
});

test('tocar bem zera a contagem; voltar por pouco tempo não', () => {
  const r = new Reconexao();
  r.tocou(1); r.proxima(); r.proxima();
  r.tocou(ESTAVEL_S - 1);
  assert.equal(r.tentativa, 2);
  assert.equal(r.proxima(), 10);
  r.tocou(ESTAVEL_S - 1);   // a queda no meio recomeça os 30 s
  assert.equal(r.tentativa, 3);
  r.tocou(1);
  assert.equal(r.tentativa, 0);
  assert.equal(r.proxima(), 2);
});

test('só reconecta depois de o vídeo ter andado', () => {
  const r = new Reconexao();
  assert.equal(r.cabe, false);
  r.tocou(0.25);
  assert.equal(r.cabe, true);
  r.zerar();
  assert.equal(r.cabe, false);
  r.tocou(1); r.proxima();
  assert.equal(r.cabe, true);
});

test('erro de rede e servidor ocupado são passageiros; resposta definitiva não', () => {
  for (const e of [new TypeError('Failed to fetch'), new PrazoEstourado(), new Error('/x: 503'), new Error('/x: 429'), new Error('/x: 408'),
    Object.assign(new Error('Plex: 502'), { status: 502 }), new DOMException('x', 'AbortError')]) assert.equal(pedidoPassageiro(e), true, String(e));
  for (const e of [new Error('/x: 404'), new Error('/x: 403'), new Error('sessão vencida'), new Error('sem mídia para tocar'), new Error('PlaybackInfo: NoCompatibleStream'),
    Object.assign(new Error('Plex: 401'), { status: 401 })]) assert.equal(pedidoPassageiro(e), false, String(e));
  assert.equal(codigoHttp(new Error('nada')), 0);
});

test('formato que a TV não toca vai direto para o erro; queda não', () => {
  for (const e of ['PLAYER_ERROR_NOT_SUPPORTED_FILE', 'PLAYER_ERROR_NOT_SUPPORTED_FORMAT', 'PLAYER_ERROR_NO_SUCH_FILE', 'DECODE falhou',
    new Error('prepareAsync: PLAYER_ERROR_NOT_SUPPORTED_FILE')]) assert.equal(erroDoArquivo(e), true, String(e));
  for (const e of ['PLAYER_ERROR_CONNECTION_FAILED', 'PLAYER_ERROR_GENEREIC', 'NETWORK x', 'SRC_NOT_SUPPORTED x', new Error('prepareAsync: UnknownError')])
    assert.equal(erroDoArquivo(e), false, String(e));
});

test('ponto de volta: ignora o zero da abertura e o da queda; o salto para trás vale', () => {
  const p = new Ponto();
  p.abriu(600);
  p.viu(0); p.viu(0.4);
  assert.equal(p.segundos, 600);
  p.viu(598); p.viu(612.5); p.viu(0);
  assert.equal(p.segundos, 612.5);
  p.saltou(30);
  p.viu(612.7);   // o relógio ainda não acompanhou o salto
  assert.equal(p.segundos, 30);
  p.viu(31);
  assert.equal(p.segundos, 31);
  p.abriu(600); p.saltou(12); p.viu(12);
  assert.equal(p.segundos, 12);
  p.abriu(0); p.viu(0.5);
  assert.equal(p.segundos, 0.5);
});

test('prazo: o que chega tarde é entregue para ser encerrado', async () => {
  assert.equal(await comPrazo(Promise.resolve(3), 50), 3);
  await assert.rejects(comPrazo(Promise.reject(new Error('a')), 50), /a/);
  let tarde = 0;
  await assert.rejects(comPrazo(new Promise<number>(r => setTimeout(() => r(7), 30)), 5, v => { tarde = v; }), PrazoEstourado);
  await new Promise(r => setTimeout(r, 40));
  assert.equal(tarde, 7);
});

test('ponto de volta: o player que não obedeceu ao ponto pedido só é seguido depois de andar 10 s por ali', () => {
  const p = new Ponto();
  p.abriu(600);
  for (let s = 1; s <= 9; s++) p.viu(s);
  assert.equal(p.segundos, 600);
  p.viu(10); p.viu(11);
  assert.equal(p.segundos, 11);
  p.abriu(600);
  for (let i = 0; i < 60; i++) p.viu(3);
  assert.equal(p.segundos, 600, 'relógio parado não conta como vídeo andando');
});

test('pedido que deixou de interessar solta a fila; o que interessa segue até o fim', async () => {
  let vale = true;
  const preso = enquantoValer(new Promise<string>(() => {}), () => vale, 5);
  setTimeout(() => { vale = false; }, 20);
  await assert.rejects(preso, PrazoEstourado);
  assert.equal(await enquantoValer(new Promise<string>(ok => setTimeout(() => ok('fala'), 20)), () => true, 5), 'fala');
  await assert.rejects(enquantoValer(Promise.reject(new Error('404')), () => true, 5), /404/);
});
