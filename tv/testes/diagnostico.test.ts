import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { CHAVE_ENVIO, CHAVE_FERRAMENTAS, envioInicial } from '../src/nucleo/diagnostico.ts';
import { ENVIOS, lerPreferencias } from '../src/nucleo/ajustes.ts';

const lerFonte = (nome: string) => readFileSync(new URL('../src/' + nome, import.meta.url), 'utf8');
function carregar(guardado: Record<string, string> = {}, canal = 'estavel', semStorage = false) {
  const imagens: { src: string }[] = [];
  const eventos: Record<string, (e: unknown) => void> = {};
  const localStorage = {
    getItem(k: string) { if (semStorage) throw Error('sem armazenamento'); return guardado[k] ?? null; },
    setItem(k: string, v: string) { guardado[k] = v; },
    removeItem(k: string) { delete guardado[k]; },
  };
  const contexto = {
    envioInicial, localStorage, URL, __HS_TV_CANAL__: canal, __HS_TV_VERSAO__: '0.10.5',
    Image: class { src = ''; constructor() { imagens.push(this); } },
    window: { addEventListener: (n: string, fn: (e: unknown) => void) => { eventos[n] = fn; } },
    console: { error() {} }, performance: { now: () => 1000 },
  };
  const fonte = lerFonte('medidas.ts').replace(/^import .*;\n/gm, '').replace(/^export /gm, '');
  const api = runInNewContext(ts.transpileModule(fonte + '\n({ enviar, permitirEnvio, envioPermitido, mascarar, servidoresConhecidos, anotar, estado, capturarErros, comecar, terminar });', {
    compilerOptions: { target: ts.ScriptTarget.ES2020 },
  }).outputText, contexto);
  return { api, imagens, contexto, eventos, guardado };
}

test('envioInicial: padrão, ajuste, ferramentas, canal teste e armazenamento indisponível', () => {
  assert.deepEqual(envioInicial(() => null, 'estavel'), { ajuste: false, ferramentas: false });
  assert.deepEqual(envioInicial(k => k === CHAVE_ENVIO ? 'sim' : null, 'estavel'), { ajuste: true, ferramentas: false });
  assert.deepEqual(envioInicial(() => null, 'teste'), { ajuste: false, ferramentas: true });
  assert.deepEqual(envioInicial(k => k === CHAVE_FERRAMENTAS ? '1' : null, 'estavel'), { ajuste: false, ferramentas: true });
  assert.deepEqual(envioInicial(() => { throw Error('bloqueado'); }, 'estavel'), { ajuste: false, ferramentas: false });
  assert.deepEqual(envioInicial(() => { throw Error('bloqueado'); }, 'teste'), { ajuste: false, ferramentas: true });
  assert.deepEqual(envioInicial(k => { if (k === CHAVE_ENVIO) throw Error('bloqueado'); return '1'; }, 'estavel'), { ajuste: false, ferramentas: true });
});

test('mascarar: endereços e credenciais sem perder caminhos, versões nem pilhas', () => {
  const { api } = carregar();
  for (const [entrada, esperado] of [
    ['https://jf.exemplo.com:8920/Items/abc?x=1', '<servidor>/Items/abc?x=1'],
    ['https://usuario:senha@jf.exemplo.com:8920/Items/abc', '<servidor>/Items/abc'],
    ['http://jf.exemplo.com/a ws://jf.exemplo.com/b wss://jf.exemplo.com/c', '<servidor>/a <servidor>/b <servidor>/c'],
    ['192.168.0.10:8096 10.0.0.1', '<ip> <ip>'],
    ['jf.exemplo.com:8096 localhost:32400', '<servidor> <servidor>'],
    ['Chrome/85.0.4183.93 Tizen 6.5', 'Chrome/85.0.4183.93 Tizen 6.5'],
    ['index-B1x.js:12:345 app.tsx:3 jassub-worker.js:1:999 a.mjs:1 a.cjs:2 a.ts:3 a.css:4 a.html:5 a.json:6 a.wasm:7', 'index-B1x.js:12:345 app.tsx:3 jassub-worker.js:1:999 a.mjs:1 a.cjs:2 a.ts:3 a.css:4 a.html:5 a.json:6 a.wasm:7'],
    ['https://heisuca.docaio.com.br:443/atualizacao heisuca.docaio.com.br:443', 'https://heisuca.docaio.com.br:443/atualizacao heisuca.docaio.com.br:443'],
    ['file:///app/index.js:12:345 app://pacote/index.js:3', 'file:///app/index.js:12:345 app://pacote/index.js:3'],
    ['api_key=senha&access_token=senha Token="senha" X-Emby-Token="senha" ' + 'a'.repeat(32), 'api_key=***&access_token=*** Token="***" X-Emby-Token="***" ***'],
    ['117cace792b243c7a427f9a0e39f695c', '117cace792b243c7a427f9a0e39f695c'],
    ['erro:3 MEDIA_ERR_DECODE:3 2026-12-25T07:00:00.000Z 12:34 x @ :0', 'erro:3 MEDIA_ERR_DECODE:3 2026-12-25T07:00:00.000Z 12:34 x @ :0'],
    ['sub.jf.exemplo.com:8920/a', '<servidor>/a'],
    ['', ''],
  ]) assert.equal(api.mascarar(entrada), esperado, entrada);
  api.servidoresConhecidos(['jf.exemplo.com', 'a+b.exemplo.com', 'heisuca.docaio.com.br']);
  assert.equal(api.mascarar('JF.EXEMPLO.COM jf.exemplo.com a+b.exemplo.com heisuca.docaio.com.br'), '<servidor> <servidor> <servidor> heisuca.docaio.com.br');
  assert.equal(api.mascarar('jf.exemplo.com '.repeat(10000)), '<servidor> '.repeat(10000));
  api.servidoresConhecidos(['nas']);
  assert.equal(api.mascarar('nas falhou; NAS. x.nas Dinastia nasal'), '<servidor> falhou; <servidor>. x.<servidor> Dinastia nasal');
});

test('enviar: nenhuma Image sem permissão; ajuste libera e mascara também o nome do evento', () => {
  const { api, imagens } = carregar();
  api.enviar('abriu', 'https://jf.exemplo.com:8920/Items/abc');
  assert.equal(imagens.length, 0);
  api.permitirEnvio('ajuste', true);
  api.enviar('https://jf.exemplo.com/evento', 'https://jf.exemplo.com:8920/Items/abc');
  assert.equal(imagens.length, 1);
  assert.doesNotMatch(decodeURIComponent(imagens[0].src), /jf\.exemplo\.com/);
  assert.match(decodeURIComponent(imagens[0].src), /<servidor>\/Items\/abc/);
  api.permitirEnvio('ferramentas', true);
  api.permitirEnvio('ajuste', false);
  assert.equal(api.envioPermitido(), true);
  api.permitirEnvio('ferramentas', false);
  api.enviar('abriu', {});
  assert.equal(imagens.length, 1);
});

for (const [guardado, canal] of [[{ [CHAVE_ENVIO]: 'sim' }, 'estavel'], [{ [CHAVE_FERRAMENTAS]: '1' }, 'estavel'], [{}, 'teste']] as const) {
  test(`envio já permitido ao carregar: ${JSON.stringify(guardado)} / ${canal}`, () => {
    const { api, imagens } = carregar({ ...guardado }, canal);
    api.enviar('abriu', {});
    assert.equal(imagens.length, 1);
  });
}

test('armazenamento indisponível bloqueia envio sem impedir medidas e erros locais', () => {
  const { api, imagens, eventos, guardado } = carregar({}, 'estavel', true);
  api.anotar('player', { tempo: 1 });
  api.capturarErros();
  eventos.error({ message: 'falhou https://jf.exemplo.com/a', filename: 'app.js', lineno: 3 });
  api.comecar('prova'); api.terminar();
  assert.equal(api.estado.extra.player.tempo, 1);
  assert.equal(api.estado.erros.length, 1);
  assert.doesNotMatch(api.estado.erros[0], /jf\.exemplo\.com/);
  assert.equal(api.estado.resultados.length, 1);
  assert.equal(JSON.parse(guardado['hstv0.medidas']).length, 1);
  assert.equal(imagens.length, 0);
});

test('hosts dos cadastros protegidos na carga e após mudança das listas', () => {
  for (const [chave, valor] of [
    ['heisuca.tv.perfis', [{ servidor: 'https://perfil.exemplo.com' }]],
    ['heisuca.servidores', [{ url: 'https://salvo.exemplo.com' }]],
    ['heisuca.sessoes', { abc: { servidor: 'https://sessao.exemplo.com' } }],
    ['heisuca.sessao', { servidor: 'https://atual.exemplo.com' }],
  ] as const) {
    const { api, guardado, imagens } = carregar({ [chave]: JSON.stringify(valor), [CHAVE_ENVIO]: 'sim' });
    const host = JSON.stringify(valor).match(/https:\/\/([a-z.]+)/)![1];
    assert.equal(api.mascarar(host), '<servidor>');
    guardado[chave] = JSON.stringify([{ servidor: 'http://novo.exemplo.com' }]);
    api.enviar('erro', 'novo.exemplo.com ' + host);
    assert.doesNotMatch(decodeURIComponent(imagens[0].src), /(?:novo|perfil|salvo|sessao|atual)\.exemplo\.com/);
  }
  const { api } = carregar({ 'heisuca.tv.perfis': '[null,12,{}, {"servidor": 1}]', 'heisuca.servidores': '{inválido' });
  assert.equal(api.mascarar('normal'), 'normal');
});

test('lerPreferencias: envio desligado por padrão e valores inválidos, ligado somente com sim', () => {
  for (const v of [null, 'nao', '1', 'true', 'SIM', '']) assert.equal(lerPreferencias(k => k === CHAVE_ENVIO ? v : null).envio, 'nao');
  assert.equal(lerPreferencias(k => k === CHAVE_ENVIO ? 'sim' : null).envio, 'sim');
  assert.equal(lerPreferencias(() => { throw Error('sem armazenamento'); }).envio, 'nao');
  assert.deepEqual(ENVIOS.map(o => o.valor), ['nao', 'sim']);
});

function carregarDom(nome: string, contexto: object) {
  const fonte = lerFonte(nome).replace(/^import .*;\n/gm, '').replace(/^export /gm, '');
  return runInNewContext(ts.transpileModule(fonte + (nome === 'ferramentas.ts' ? '\n({ alternarFerramentas });' : '\n({ mudarPreferencia });'), {
    compilerOptions: { target: ts.ScriptTarget.ES2020 },
  }).outputText, contexto);
}

test('ferramentas ligam antes do aviso e desligam depois; ajuste permanece independente', () => {
  const { api, imagens, contexto } = carregar();
  const ferramentas = carregarDom('ferramentas.ts', { ...contexto, ...api, CHAVE: CHAVE_FERRAMENTAS });
  ferramentas.alternarFerramentas();
  assert.equal(imagens.length, 1);
  assert.equal(api.envioPermitido(), true);
  ferramentas.alternarFerramentas();
  assert.equal(imagens.length, 2);
  assert.equal(api.envioPermitido(), false);
  api.permitirEnvio('ajuste', true);
  ferramentas.alternarFerramentas(); ferramentas.alternarFerramentas();
  assert.equal(api.envioPermitido(), true);
});

test('preferência liga antes do aviso e desliga depois; ferramentas permanecem independentes', async () => {
  const { CHAVES } = await import('../src/nucleo/ajustes.ts');
  const { api, imagens, contexto } = carregar();
  const pref = carregarDom('preferencias.ts', { ...contexto, ...api, CHAVES, lerPreferencias });
  pref.mudarPreferencia('envio', 'sim');
  assert.equal(imagens.length, 1);
  assert.match(decodeURIComponent(imagens[0].src), /"ligado":true/);
  pref.mudarPreferencia('envio', 'nao');
  assert.equal(imagens.length, 2);
  assert.match(decodeURIComponent(imagens[1].src), /"ligado":false/);
  assert.equal(api.envioPermitido(), false);
  api.permitirEnvio('ferramentas', true);
  pref.mudarPreferencia('envio', 'sim'); pref.mudarPreferencia('envio', 'nao');
  assert.equal(api.envioPermitido(), true);
});
