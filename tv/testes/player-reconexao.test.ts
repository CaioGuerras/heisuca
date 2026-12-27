import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import * as reconexao from '../src/nucleo/reconexao.ts';

// Executa os trechos de produção (abrir, erro do AVPlay e relógio) com servidor, AVPlay e tempo controlados.
const fonte = readFileSync(new URL('../src/telas/player.tsx', import.meta.url), 'utf8');
const trecho = (de: string, ate: string) => {
  const a = fonte.indexOf(de), b = fonte.indexOf(ate, a);
  assert.ok(a >= 0 && b > a, `trecho não achado: ${de}`);
  return fonte.slice(a, b);
};
const js = ts.transpileModule(`(function() {
  let geracao = 0, geracaoLegenda = 0, plano = null, ultimoPlano = null, ultimoPedido = {}, retomarEm = 0, terminou = false, bufferizando = false;
  let audioSel = -1, legendaSel = -1, escolhido = false, fonteEscolhida, inicioAbertura = -1, abriuMs = -1, pediuProx = true, prox = null;
  let ultimaAtividade = 0, reaberturas = 0, voltarAudio = null, textoAv = null, falas = null, falaAv = null, ultimoErro = '', atrasoMs = 0, leg = null;
  let alvoMs = -1, saltando = false, tiqueAnterior = 0, assistiuS = 0, saltos = 0, esperaBusca = 0;
  const arraste = { alvo: -1 };
  const SEM_CONEXAO = 'A conexão com o servidor caiu e não voltou.';
  const cancelarSalto = () => { alvoMs = -1; saltando = false; if (vr.current.alvo >= 0) mudar({ alvo: -1 }); };
  const posicao = () => ({ segundos: relogio.segundos(), pausado: false });
  const voltarAoAudio = () => false;
  ${trecho('    const semResposta = ', '    let apagarAviso')}
  ${trecho('    const ouvintes = {', '    /* ---------- legenda ---------- */')}
  ${trecho('    /* ---------- abrir e reabrir', '    /* ---------- escolhas do painel')}
  ${trecho('    function fazerSalto()', '    /* ---------- pulo e próximo')}
  ${trecho('    const relogioOsd = window.setInterval', '    // legenda em texto: a fala do momento')}
  return { iniciar, reabrir, tocar: () => tocar(), buffer: () => ouvintes.onbufferingstart(), erro: e => ouvintes.onerror(e), audio: n => { audioSel = n; }, legenda: n => { legendaSel = n; },
    salto: s => { saltando = true; mudar({ alvo: s }); }, pular: s => { alvoMs = s * 1000; mudar({ alvo: s }); fazerSalto(); }, tentar: () => reabrir(ultimoPedido, retomarEm) };
})()`, { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;

class LimiteTelas extends Error {}
const QUEDA = 'PLAYER_ERROR_CONNECTION_FAILED';
const semRede = () => { throw new TypeError('Failed to fetch'); };

function bancada() {
  let agora = 0, numero = 0;
  const timers = new Map<number, { fn: () => void; hora: number; cada: number }>();
  const marcar = (cada: boolean) => (fn: () => void, ms: number) => { const id = ++numero; timers.set(id, { fn, hora: agora + ms, cada: cada ? ms : 0 }); return id; };
  const av = { estado: 'NONE', tempo: 0 };
  const b = {
    vr: { current: { estado: 'carregando', erro: '', alvo: -1, painel: false, info: false, pausaInfo: false, visivel: true, pulo: null, religando: false } as Record<string, unknown> },
    pedidos: [] as { em: number; pedido: { audio?: number; gravar?: number; semDireto?: boolean } }[], seeks: [] as number[], legendas: [] as number[], fins: [] as number[], pausou: 0,
    servidor: (() => ({})) as () => unknown, abrir: (() => undefined) as () => unknown,
    tocar: (() => undefined) as () => unknown, chegou: (() => true) as () => boolean | Promise<boolean>, saltar: ((s: number) => { av.tempo = s; return true; }) as (s: number) => boolean,
    ouvintes: [] as { onerror(e: string): void; onbufferingstart(): void; onstreamcompleted(): void }[], atrasado: undefined as undefined | ((p: unknown) => void),
  };
  const vazio = () => {};
  const c = runInNewContext(js, {
    ...reconexao, comPrazo: (p: Promise<unknown>, _ms: number, tarde?: (p: unknown) => void) => { if (tarde) b.atrasado = tarde; return p; }, LimiteTelas, vr: b.vr, vivo: true, sessao: {}, alvoId: '1', canalAtual: undefined, aoVivo: undefined,
    mudar: (p: object) => { b.vr.current = { ...b.vr.current, ...p }; },
    planejar: async (_s: unknown, _id: string, pedido: object) => {
      b.pedidos.push({ em: agora, pedido });
      await b.servidor();
      return { url: 'http://x/v', tipo: 'direto', metodo: 'DirectPlay', como: '', item: { Type: 'Movie' }, fluxos: [], gravada: -1, duracao: 5000, fonteId: 'a' };
    },
    abrir: async (_av: unknown, _url: string, o: typeof b.ouvintes[0]) => { b.ouvintes.push(o); await b.abrir(); av.estado = 'READY'; av.tempo = 0; },
    av: { play: () => { b.tocar(); av.estado = 'PLAYING'; }, pause: () => { b.pausou++; av.estado = 'PAUSED'; }, seekTo: (ms: number, ok?: () => void) => { b.seeks.push(ms / 1000); if (b.saltar(ms / 1000) && ok) ok(); }, setSelectTrack: vazio },
    fechar: () => { av.estado = 'NONE'; av.tempo = 0; },
    encerrar: async (_s: unknown, _p: unknown, pos: { segundos: number }) => { b.fins.push(pos.segundos); return b.chegou(); },
    relogio: { segundos: () => av.tempo }, estadoAv: () => av.estado, faixas: () => [], faixaAtual: () => -1, opcoesAudio: () => [], opcoesLegenda: () => [],
    apresentarFaixas: (x: unknown) => x, rotular: vazio, tituloDe: () => ['T', ''], logo: () => '', audioPreferido: () => 1, legendaPreferida: () => 3,
    audioDireto: () => true, videoSemDecodificador: () => false, preferencias: () => ({}), ligarLegenda: (n: number) => b.legendas.push(n), soltarLegenda: vazio,
    relatar: vazio, relatarJa: vazio, chaveRitmo: () => '', ritmo: { deve: () => false }, anotar: vazio, avisar: vazio, mascarar: String, descreverErro: String,
    mostrarOsd: vazio, fecharPainel: vazio, fecharInfo: vazio, pararContagem: vazio, comecarContagem: vazio, limparFalaAv: String, dadosTitulo: async () => ({ titulo: {} }), modoTeste: { ativo: true }, lembrarCanal: vazio,
    totalMs: () => 5e6, hms: String, hora: String, tempoRestante: String, terminaAs: String, mostrarPausa: () => false, puloEm: () => null, mesmoPulo: () => true,
    ...Object.fromEntries(['tempoDom', 'casaLegenda', 'totalDom', 'horaDom', 'fimDom', 'barraDom', 'cursorDom'].map(n => [n, { current: null }])),
    document: { hidden: false }, performance: { now: () => agora },
    window: { setTimeout: marcar(false), setInterval: marcar(true) }, clearTimeout: (id: number) => timers.delete(id),
  });
  const assentar = async () => { for (let i = 0; i < 12; i++) await Promise.resolve(); };
  /** Passa `s` segundos; o vídeo anda enquanto está tocando. */
  const passar = async (s: number) => {
    const fim = agora + s * 1000;
    await assentar();
    while (true) {
      const prox = [...timers.entries()].sort((x, y) => x[1].hora - y[1].hora)[0];
      if (!prox || prox[1].hora > fim) break;
      if (av.estado === 'PLAYING') av.tempo += (prox[1].hora - agora) / 1000;
      agora = prox[1].hora;
      if (prox[1].cada) prox[1].hora += prox[1].cada; else timers.delete(prox[0]);
      prox[1].fn();
      await assentar();
    }
    agora = fim;
  };
  const estado = () => b.vr.current.estado;
  return { ...b, b, c, av, passar, estado, agora: () => agora / 1000, espera: () => b.vr.current.religando };
}

async function tocando(desde = 600) {
  const t = bancada();
  void t.c.iniciar({}, desde);
  await t.passar(20);
  assert.equal(t.estado(), 'tocando');
  return t;
}
/** O player nativo perde o relógio junto com a conexão. */
const cair = (t: Awaited<ReturnType<typeof tocando>>, e = QUEDA) => { t.av.tempo = 0; t.av.estado = 'IDLE'; t.c.erro(e); };

test('queda curta: volta sozinho em 2 s, no mesmo ponto, com o mesmo áudio e a mesma legenda', async () => {
  const t = await tocando();
  t.c.audio(2); t.c.legenda(5);
  t.c.buffer();   // o buffer esvazia antes do erro, e o player antigo nunca avisa que terminou
  cair(t);
  assert.equal(t.estado(), 'carregando');
  assert.equal(t.espera(), true);
  await t.passar(1.9);
  assert.equal(t.b.pedidos.length, 1);
  await t.passar(1);
  assert.equal(t.b.pedidos.length, 2);
  assert.equal(t.estado(), 'tocando');
  assert.equal(t.espera(), false);
  assert.ok(Math.abs(t.b.seeks[1] - 620) <= 1, String(t.b.seeks));
  assert.equal(t.b.legendas[1], 5);
  assert.ok(Math.abs(t.b.fins[0] - 620) <= 1, 'o servidor recebe o ponto real, não zero');
});

test('38 s sem internet (caso da TV do dono): religa sem tela de erro', async () => {
  const t = await tocando();
  const volta = t.agora() + 38;
  t.b.servidor = () => { if (t.agora() < volta) semRede(); };
  cair(t);
  await t.passar(40);
  assert.equal(t.estado(), 'carregando');
  assert.equal(t.espera(), true);
  assert.equal(t.b.pedidos.length, 5, 'tentou em 2, 7, 17 e 37 s');
  await t.passar(28);
  assert.equal(t.estado(), 'tocando');
  assert.ok(Math.abs(t.b.seeks[1] - 620) <= 1, String(t.b.seeks));
});

test('sem volta: cinco tentativas, tela de erro e Tentar de novo no mesmo ponto', async () => {
  const t = await tocando();
  t.b.servidor = semRede;
  cair(t);
  await t.passar(66);
  assert.equal(t.estado(), 'carregando');
  await t.passar(2);
  assert.equal(t.estado(), 'erro');
  assert.equal(t.espera(), false);
  assert.equal(t.b.pedidos.length, 6);
  await t.passar(300);
  assert.equal(t.b.pedidos.length, 6, 'não martela o servidor depois do erro');
  t.b.servidor = () => ({});
  t.c.tentar();
  await t.passar(1);
  assert.equal(t.estado(), 'tocando');
  assert.ok(Math.abs(t.b.seeks[1] - 620) <= 1, String(t.b.seeks));
});

test('a rede volta mas o vídeo ainda não abre: segue tentando, sem pedir conversão ao servidor', async () => {
  const t = await tocando();
  let falhas = 2;
  t.b.abrir = () => { if (falhas-- > 0) throw new Error('prepareAsync: ' + QUEDA); };
  cair(t);
  await t.passar(18);
  assert.equal(t.estado(), 'tocando');
  assert.equal(t.b.pedidos.length, 4);
  assert.ok(t.b.pedidos.every(p => !p.pedido.semDireto));
});

test('arquivo que a TV não toca e resposta definitiva vão direto para o erro', async () => {
  const a = await tocando();
  cair(a, 'PLAYER_ERROR_NOT_SUPPORTED_FORMAT');
  assert.equal(a.estado(), 'erro');
  const n = await tocando();
  n.b.servidor = () => { throw new Error('/Items/1/PlaybackInfo: 404'); };
  cair(n);
  await n.passar(3);
  assert.equal(n.estado(), 'erro');
  assert.equal(n.b.pedidos.length, 2);
});

test('servidor cheio (429) espera 30 s; limite de telas da sessão que caiu também espera', async () => {
  const t = await tocando();
  const erros = [new Error('/Items/1/PlaybackInfo: 429'), new LimiteTelas('x')];
  t.b.servidor = () => { const e = erros.shift(); if (e) throw e; };
  cair(t);
  await t.passar(3);
  await t.passar(28);
  assert.equal(t.b.pedidos.length, 2);
  await t.passar(3);
  assert.equal(t.b.pedidos.length, 3);
  assert.equal(t.estado(), 'carregando');
  await t.passar(11);
  assert.equal(t.estado(), 'tocando');
});

test('pausado volta pausado; queda no meio do salto volta no destino', async () => {
  const t = await tocando();
  t.av.estado = 'PAUSED';
  await t.passar(1);
  cair(t);
  await t.passar(3);
  assert.equal(t.estado(), 'pausado');
  assert.equal(t.b.pausou, 1);
  // a volta também pode cair, agora pelo onerror com a tela em "Reconectando…": ninguém deu play, segue pausado
  const p = await tocando();
  p.av.estado = 'PAUSED';
  await p.passar(1);
  p.b.abrir = () => { p.b.abrir = () => undefined; p.c.erro(QUEDA); };
  cair(p);
  await p.passar(12);
  assert.equal(p.estado(), 'pausado');
  const s = await tocando();
  s.c.salto(1500);
  cair(s);
  await s.passar(3);
  assert.equal(s.b.seeks[1], 1500);
});

test('pausa longa: o play encontra a conexão morta e o vídeo volta tocando', async () => {
  const t = await tocando();
  t.av.estado = 'PAUSED';
  await t.passar(900);
  t.c.tocar();
  cair(t);
  await t.passar(3);
  assert.equal(t.estado(), 'tocando');
  assert.equal(t.b.pausou, 0);
});

test('erro ao abrir pela primeira vez continua sem reconexão; outra escolha da pessoa cancela a espera', async () => {
  const t = bancada();
  t.b.servidor = semRede;
  void t.c.iniciar({}, 0);
  await t.passar(1);
  assert.equal(t.estado(), 'erro');
  assert.equal(t.b.pedidos.length, 1);
  const o = await tocando();
  cair(o);
  o.c.reabrir({ audio: 4 }, 100);
  await o.passar(60);
  assert.equal(o.b.pedidos.length, 2);
  assert.equal(o.estado(), 'tocando');
  assert.equal(o.b.seeks[1], 100);
});

/* ---------- achados da revisão de 26/12 ---------- */

test('conexão que congela sem avisar: 45 s parado religa no mesmo ponto', async () => {
  const t = await tocando();
  t.av.estado = 'PLAYING';
  const parar = t.av.tempo;
  const congelar = async (s: number) => { for (let i = 0; i < s * 4; i++) { t.av.tempo = parar; await t.passar(0.25); if (t.b.pedidos.length > 1) return; t.av.tempo = parar; } };
  await congelar(44);
  assert.equal(t.b.pedidos.length, 1, 'uma demora comum não derruba o vídeo');
  assert.equal(t.espera(), false);
  await congelar(6);
  await t.passar(3);
  assert.equal(t.b.pedidos.length, 2);
  assert.equal(t.estado(), 'tocando');
  assert.ok(Math.abs(t.b.seeks[1] - parar) <= 1, String(t.b.seeks));
});

test('salto que nunca responde também religa, no destino; pausado e fim do vídeo não contam como travado', async () => {
  const s = await tocando();
  s.b.saltar = () => false;
  s.c.pular(1500);
  s.av.estado = 'IDLE';
  await s.passar(44);
  assert.equal(s.b.pedidos.length, 1);
  s.b.saltar = v => { s.av.tempo = v; return true; };
  await s.passar(6);
  assert.equal(s.b.pedidos.length, 2);
  assert.equal(s.b.seeks[2], 1500);
  const p = await tocando();
  p.av.estado = 'PAUSED';
  await p.passar(1200);
  assert.equal(p.estado(), 'pausado');
  assert.equal(p.b.pedidos.length, 1);
  const f = await tocando(4977);
  f.av.estado = 'IDLE';
  await f.passar(120);
  assert.equal(f.b.pedidos.length, 1);
});

test('aviso atrasado da conexão antiga não derruba a nova', async () => {
  const t = await tocando();
  const antigo = t.b.ouvintes[0];
  cair(t);
  await t.passar(3);
  assert.equal(t.estado(), 'tocando');
  antigo.onerror(QUEDA); antigo.onbufferingstart(); antigo.onstreamcompleted();
  await t.passar(1);
  assert.equal(t.estado(), 'tocando');
  assert.equal(t.b.pedidos.length, 2);
  t.b.ouvintes[1].onerror(QUEDA);
  assert.equal(t.estado(), 'carregando', 'a conexão atual continua avisando');
});

test('queda logo depois de um salto volta no destino, para a frente e para trás, mesmo com o relógio atrasado', async () => {
  for (const destino of [1500, 100]) {
    const t = await tocando();
    t.b.saltar = () => true;   // o salto terminou, mas o relógio ainda mostra o ponto antigo
    t.c.pular(destino);
    t.b.saltar = v => { t.av.tempo = v; return true; };
    await t.passar(1);
    cair(t);
    await t.passar(3);
    assert.equal(t.b.seeks[2], destino);
  }
});

test('salto que falhou não muda o ponto de volta', async () => {
  const t = await tocando();
  t.b.saltar = () => { throw new Error('SEEK_FAILED'); };
  t.c.pular(1500);
  t.b.saltar = v => { t.av.tempo = v; return true; };
  await t.passar(1);
  cair(t);
  await t.passar(3);
  assert.ok(Math.abs(t.b.seeks[2] - 621) <= 1, String(t.b.seeks));
});

test('pausado não renova as tentativas: a conta só recomeça com vídeo andando', async () => {
  const t = await tocando();
  for (let i = 0; i < 5; i++) { cair(t); await t.passar(31); if (i < 4) t.av.estado = 'PAUSED'; await t.passar(i ? 0 : 1); }
  assert.equal(t.b.pedidos.length, 6);
  t.av.estado = 'PAUSED';
  await t.passar(120);
  cair(t);
  assert.equal(t.estado(), 'erro');
});

test('fim da sessão que não chegou ao servidor vai de novo quando ele responde, uma vez só', async () => {
  for (const perdido of [() => false, () => new Promise<boolean>(() => {})]) {
    const t = await tocando();
    t.b.chegou = perdido;
    cair(t);
    await t.passar(1);
    assert.equal(t.b.fins.length, 1);
    t.b.chegou = () => true;
    await t.passar(2);
    assert.equal(t.b.fins.length, 2);
    assert.equal(t.b.fins[0], t.b.fins[1], 'com o mesmo ponto');
    cair(t);
    await t.passar(6);
    assert.equal(t.b.fins.length, 3);
  }
  const ok = await tocando();
  cair(ok);
  await ok.passar(3);
  assert.equal(ok.b.fins.length, 1);
});

test('player que morreu calado na pausa: segue pausado e o play religa tocando', async () => {
  const t = await tocando();
  t.av.estado = 'PAUSED';
  await t.passar(1);
  t.av.estado = 'IDLE'; t.av.tempo = 0;
  await t.passar(60);
  assert.equal(t.estado(), 'pausado');
  t.c.tocar();
  await t.passar(3);
  assert.equal(t.estado(), 'tocando');
  assert.ok(Math.abs(t.b.seeks[1] - 620) <= 1, String(t.b.seeks));
  const r = await tocando();
  r.av.estado = 'PAUSED';
  await r.passar(1);
  r.b.tocar = () => { r.b.tocar = () => undefined; throw new Error('InvalidStateError'); };
  r.c.tocar();
  await r.passar(3);
  assert.equal(r.estado(), 'tocando');
  assert.equal(r.b.pedidos.length, 2);
});

test('plano que chega atrasado é encerrado sem apagar o ponto de continuar', async () => {
  const t = await tocando();
  let soltar: (v: unknown) => void = () => {};
  t.b.servidor = () => new Promise(r => { soltar = r; });
  cair(t);
  await t.passar(3);
  t.b.servidor = () => ({});
  t.c.reabrir({}, 900);
  soltar({});
  await t.passar(1);
  assert.ok(t.b.fins.length === 2 && t.b.fins.every(s => Math.abs(s - 620) <= 1), String(t.b.fins));
  t.b.atrasado?.({});
  assert.ok(Math.abs(t.b.fins[2] - 620) <= 1, String(t.b.fins));
});

test('na reconexão, arquivo que a TV recusa vai para o erro sem pedir conversão', async () => {
  const t = await tocando();
  t.b.abrir = () => { throw new Error('PLAYER_ERROR_NOT_SUPPORTED_FORMAT'); };
  cair(t);
  await t.passar(30);
  assert.equal(t.estado(), 'erro');
  assert.equal(t.b.pedidos.length, 2);
  assert.ok(t.b.pedidos.every(p => !p.pedido.semDireto));
});

test('LG: sem o <video> (abrindo ou reconectando) o fundo é preto; na Samsung a página segue transparente', () => {
  const css = readFileSync(new URL('../src/estilo/app.css', import.meta.url), 'utf8');
  assert.match(css, /html\.modo-player, html\.modo-player body \{ background: transparent; \}/);
  assert.match(css, /html\.modo-player\.sem-plano \{ background: #000; \}/);
  assert.match(fonte, /if \(LG\) raiz\.classList\.add\('sem-plano'\);/);
  assert.match(fonte, /raiz\.classList\.remove\('modo-player', 'sem-plano'\)/);
});
