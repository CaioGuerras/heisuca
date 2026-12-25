import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { Checagem } from '../src/nucleo/roteiro.ts';
import { ajustarEpisodios, criarFocoTitulo, janelaTitulo, moverTitulo, type Seta, type ZonaTitulo } from '../src/nucleo/titulo.ts';
import { deslocX } from '../src/nucleo/rolagem.ts';

// Passo real do roteiro + foco e janela reais do app; DOM e relógio simulados, sem rede.
const fonte = readFileSync(new URL('../src/roteiro.ts', import.meta.url), 'utf8');
const ini = fonte.indexOf("{ nome: 'Série: episódios e temporadas'");
const fim = fonte.indexOf("  { nome: 'Busca pelo teclado", ini);
const corpo = fonte.slice(ini, fim).split('async fazer(c) {')[1].replace(/\}\s*\},\s*$/, '');
const js = ts.transpileModule(`(async function(c: any) { ${corpo} })`, { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;

async function executar(op: { temporada?: number; episodio?: number; zona?: ZonaTitulo; unico?: boolean; trava?: boolean; semEps?: boolean } = {}) {
  const f = criarFocoTitulo(op.temporada ?? 2, op.episodio ?? 4);
  f.zona = op.zona ?? 'botoes';
  f.memoria[f.temporada] = f.episodio;
  let agora = 0, aberto = false;
  const teclas: string[] = [];
  const totais = [12, 12, op.unico ? 1 : 6];
  const total = () => op.semEps ? 0 : totais[f.temporada];
  const elemento = (attrs: Record<string, string> = {}) => ({ getAttribute: (k: string) => attrs[k] ?? null });
  const q = (sel: string) => {
    if (!aberto) return null;
    const s = sel.slice(sel.lastIndexOf(' ') + 1);
    if (s === '.titulo-botoes' || s === '.titulo-temps') return elemento({ 'data-total': '3' });
    if (s === '.temp.escolhida' || s === '.temp.foco' && f.zona === 'temporadas') return elemento({ 'data-temp': String(f.temporada) });
    if ((s === '.botao.foco' || sel.endsWith('.titulo-botoes .foco')) && f.zona === 'botoes') return elemento();
    if (s === '.ep.foco') return total() && f.zona === 'episodios' ? elemento({ 'data-ep': String(f.episodio) }) : null;
    if (s === '.ep') return total() ? elemento() : null;
    const m = /^\.ep\[data-ep="(\d+)"\]$/.exec(s);
    if (m) {
      const passo = 400, vis = 1728;
      const [a, b] = janelaTitulo(Math.round(deslocX(f.episodio, passo, total(), 32, vis)), passo, total(), vis);
      return +m[1] >= a && +m[1] <= b ? elemento() : null;
    }
    return null;
  };
  const tecla = async (t: string, n = 1, pausa = 450) => {
    for (let i = 0; i < n; i++) {
      teclas.push(t); agora += pausa;
      assert.ok(teclas.length < 100, 'roteiro deve ter limite de teclas');
      if (t === 'ok') { aberto = true; continue; }
      if (op.trava) continue;
      const m = moverTitulo(f, t as Seta, { botoes: 4, temporadas: 3, episodios: total(), elenco: 8, similares: 6 });
      if (m === 'temporada') ajustarEpisodios(f, total());
    }
  };
  const c = new Checagem();
  await runInNewContext(js, {
    q, tx: () => `Temporada ${f.temporada}`, tecla, TITULO: '.tela.titulo:not(.oculto)',
    irAoCartao00: async () => {}, acao: () => {},
    dorme: async (ms: number) => { agora += ms; },
    esperar: async (cond: () => unknown) => !!cond(), Date: { now: () => agora },
  })(c);
  return { c, f, teclas };
}

test('regressão: próximo episódio perto do fim da última temporada; troca e lembra episódio', async () => {
  const r = await executar({ temporada: 2, episodio: 4 });
  assert.deepEqual(r.c.falhas, []);
  assert.ok(r.c.notas.includes('abriu na última temporada'));
});

test('roteiro funciona na primeira e última temporada, cartões/lista e foco já lembrado em outras zonas', async () => {
  for (const temporada of [0, 1, 2]) {
    for (const zona of ['botoes', 'temporadas', 'episodios', 'elenco', 'similares'] as const) {
      const r = await executar({ temporada, episodio: temporada === 2 ? 0 : 4, zona });
      assert.deepEqual(r.c.falhas, [], JSON.stringify({ temporada, zona }));
      if (temporada === 2) assert.ok(r.c.notas.includes('abriu na última temporada'));
    }
  }
  assert.deepEqual((await executar({ temporada: 2, episodio: 0, unico: true })).c.falhas, []);
});

test('foco travado falha com limite de teclas; episódios ausentes interrompem o passo', async () => {
  const r = await executar({ trava: true });
  assert.deepEqual(r.c.falhas, ['foco num episódio']);
  assert.ok(r.teclas.length <= 9); // OK + no máximo 8 setas
  assert.deepEqual((await executar({ semEps: true })).c.falhas, ['episódios carregaram']);
});
