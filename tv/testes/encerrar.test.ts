import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

/* encerrar/encerrarPlex dizem se o servidor recebeu o fim: é o que faz o player repetir o que se perdeu na queda.
   Os arquivos usam o atalho @site, que o Node não resolve: aqui roda só o trecho das duas funções. */
const ler = (f: string) => readFileSync(new URL('../src/' + f, import.meta.url), 'utf8');
function trecho(fonte: string, de: string, ate: string) {
  const i = fonte.indexOf(de), j = fonte.indexOf(ate, i);
  assert.ok(i >= 0 && j > i, de);
  return stripTypeScriptTypes(fonte.slice(i, j + ate.length)).replaceAll('export ', '');
}
type Resposta = 'ok' | 'falha';
function montar(r: { relato?: Resposta; parada?: Resposta; canal?: Resposta }, teste = false) {
  const feitos: string[] = [];
  // como nos arquivos de verdade: a falha vira undefined, nunca rejeição
  const pedido = (nome: string, x: Resposta = 'ok') => { feitos.push(nome); return Promise.resolve(x === 'ok' ? { ok: true } : undefined); };
  const c = runInNewContext(trecho(ler('reproducao.ts'), 'export function encerrar(', '\n}\n')
    + trecho(ler('reproducao-plex.ts'), 'export function encerrarPlex(', '\n}\n') + '({ encerrar })', {
    Promise, Array, modoTeste: { ativo: teste },
    relatar: (_s: unknown, p: { aoVivo?: unknown }) => teste || p.aoVivo ? Promise.resolve() : pedido('fim', r.relato),
    relatarPlex: () => teste ? Promise.resolve() : pedido('fim', r.relato).then(x => [x]),
    pararConversao: () => pedido('parar', r.parada), pararNoPms: () => pedido('parar', r.parada),
    fecharStream: () => pedido('canal', r.canal), pararExtracao: async () => {},
  }) as { encerrar(s: unknown, p: unknown, e: unknown): Promise<boolean> };
  return { feitos, fim: (tipo: string, p: object) => c.encerrar({ tipo }, { sessaoReproducao: 'x', ...p }, { segundos: 1, pausado: false }) };
}

for (const servidor of ['jellyfin', 'plex']) {
  test(servidor + ': o fim só conta como entregue quando todos os pedidos chegaram', async () => {
    const bom = montar({});
    assert.equal(await bom.fim(servidor, { tipo: 'hls' }), true);
    assert.deepEqual(bom.feitos, ['fim', 'parar']);
    assert.equal(await montar({}).fim(servidor, { tipo: 'direto' }), true);
    assert.equal(await montar({ relato: 'falha' }).fim(servidor, { tipo: 'direto' }), false);
    assert.equal(await montar({ parada: 'falha' }).fim(servidor, { tipo: 'hls' }), false);
    assert.equal(await montar({}, true).fim(servidor, { tipo: 'direto' }), true, 'no Teste completo não há relato a repetir');
  });
}

test('ao vivo: sem relato, vale o fechamento do canal', async () => {
  const vivo = { tipo: 'direto', aoVivo: { liveStreamId: 'c1' } };
  assert.equal(await montar({}).fim('jellyfin', vivo), true);
  assert.equal(await montar({ canal: 'falha' }).fim('jellyfin', vivo), false);
});
