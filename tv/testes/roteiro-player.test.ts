import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { Checagem } from '../src/nucleo/roteiro.ts';

// Executa o passo de produção com controle, DOM e relógio simulados. Sem rede, vídeo ou espera real.
const fonte = readFileSync(new URL('../src/roteiro.ts', import.meta.url), 'utf8');
const ini = fonte.indexOf("{ nome: 'Player: avançar");
const fim = fonte.indexOf("  { nome: '\"Do início\"", ini);
const corpo = fonte.slice(ini, fim).split('async fazer(c) {')[1].replace(/\}\s*\},\s*$/, '');
const js = ts.transpileModule(`(async function(c: any) { ${corpo} })`, { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;

async function executar(op: { abertura?: boolean; semFala?: boolean; ass?: boolean; saltoFalha?: boolean; audioTrava?: boolean; lento?: boolean } = {}) {
  let agora = 0, tempo = 2, aberto = false, painel = false, info = false, pausado = false;
  let coluna = 0, legenda = 1, audio = 0, alvo = -1, buscaAte = 0;
  const linhas = [0, 1];
  const acoes: { texto: string; ms: number; tempo: number }[] = [];
  const teclas: string[] = [];
  const nota = new Checagem();
  const elemento = (attrs: Record<string, string> = {}) => ({
    getAttribute: (k: string) => attrs[k] ?? null,
    getBoundingClientRect: () => ({ width: 300, height: 60 }),
  });
  const andando = () => aberto && !pausado && !buscaAte && !(op.audioTrava && audio === 1);
  const fala = () => aberto && legenda > 0 && !op.semFala && !buscaAte ? 'Uma fala visível em português.' : '';
  const q = (s: string): ReturnType<typeof elemento> | null => {
    if (s === '.player') return aberto ? elemento() : null;
    if (s === '.painel-faixas') return painel ? elemento() : null;
    if (s === '.player-info') return info ? elemento() : null;
    if (s === '.osd-linha span') return elemento({ 'data-tempo': String(tempo), 'data-estado': pausado ? 'pausado' : andando() ? 'tocando' : 'buscando' });
    if (s.startsWith('.player-pulo')) return op.abertura !== false && aberto && tempo < 90 ? elemento({ 'data-ate': '90' }) : null;
    if (s === '.player-legenda-casa canvas') return op.ass && fala() ? elemento() : null;
    if (s === '.player-legenda-casa') return elemento({ 'data-evento': fala() ? '90–500 s' : '' });
    if (s.includes('.col-audio .painel-op.')) return painel ? elemento({ 'data-faixa': String(s.includes('escolhido') ? audio : linhas[0]) }) : null;
    return null;
  };
  const tx = (s: string) => {
    if (s === '.osd-estado') return pausado ? 'Pausado' : '';
    if (s === '.osd-aviso') return 'Atraso +200 ms';
    if (s === '.player-fala') return op.ass ? '' : fala();
    if (s.includes('.painel-nome')) {
      if (!painel) return '';
      if (s.includes('.col-legenda')) return legenda ? 'Português' : 'Desligada';
      return (s.includes('escolhido') ? audio : linhas[0]) ? 'Japonês' : 'Português';
    }
    return '';
  };
  const dorme = async (ms: number) => {
    agora += ms;
    if (buscaAte && agora >= buscaAte) { if (!op.saltoFalha) tempo = alvo; buscaAte = 0; alvo = -1; }
    else if (andando()) tempo += ms / 1000;
  };
  const tecla = async (t: string, n = 1, pausa = 450) => {
    for (let i = 0; i < n; i++) {
      teclas.push(t);
      if (t === 'voltar') { if (painel) painel = false; else if (info) info = false; else aberto = false; }
      else if (t === 'amarela') info = !info;
      else if (t === 'tocarPausar') pausado = !pausado;
      else if (t === 'azul') { painel = !painel; coluna = 0; linhas[0] = audio; }
      else if (!painel && t === 'baixo') info = true;
      else if (!painel && t === 'cima') { painel = true; coluna = 0; linhas[0] = audio; linhas[1] = legenda; }
      else if (painel) {
        if (t === 'direita') coluna = 1;
        else if (t === 'esquerda') coluna = 0;
        else if (t === 'cima') linhas[coluna] = Math.max(0, linhas[coluna] - 1);
        else if (t === 'baixo') linhas[coluna] = Math.min(1, linhas[coluna] + 1);
        else if (t === 'ok') { if (coluna === 1) legenda = linhas[1]; else audio = linhas[0]; }
      } else if (t === 'ok' && op.abertura !== false && tempo < 90) { alvo = 90; buscaAte = agora + 1000; }
      else if (t === 'direita') { alvo = (alvo < 0 ? tempo : alvo) + 10; buscaAte = agora + 800; }
      await dorme(pausa);
    }
  };
  const esperar = async (cond: () => unknown, ms = 8000) => {
    const limite = agora + ms;
    while (agora < limite) { if (cond()) return true; await dorme(150); }
    return !!cond();
  };
  const f = runInNewContext(js, {
    Date: { now: () => agora }, q, tx, tecla, dorme, esperar,
    menu: async () => { await dorme(op.lento ? 15000 : 4000); aberto = true; },
    tocando: async () => { await dorme(op.lento ? 25000 : 500); return true; },
    acao: (texto: string) => acoes.push({ texto, ms: agora, tempo }),
    getComputedStyle: () => ({ visibility: 'visible' }),
    document: { querySelectorAll: () => [{ querySelectorAll: () => [1, 2] }, { querySelectorAll: () => [1, 2] }] },
  });
  await f(nota);
  return { nota, agora, acoes, teclas };
}

test('passo 6 pula abertura antes das faixas, prova fala, troca áudio e congela para leitura; mantém 12 passos', async () => {
  const r = await executar();
  assert.deepEqual(r.nota.falhas, []);
  assert.equal((fonte.match(/^  \{ nome: /gm) || []).length, 12);
  assert.equal(r.teclas[0], 'ok');
  assert.ok(r.acoes.find(a => a.texto.includes('direita 3'))!.tempo >= 90);
  assert.ok(r.nota.notas.some(n => n.includes('Português: Uma fala visível')));
  assert.ok(r.nota.notas.includes('áudio: Japonês'));
  const i = r.acoes.findIndex(a => a.texto === 'Confira: legenda Português e áudio Japonês');
  assert.ok(i >= 0 && r.acoes[i + 1].ms - r.acoes[i].ms >= 4000);
  assert.ok(r.agora < 70000, String(r.agora));
});

test('passo 6 sem abertura registra nota e continua; ASS registra intervalo desenhado', async () => {
  const r = await executar({ abertura: false, ass: true });
  assert.deepEqual(r.nota.falhas, []);
  assert.ok(r.nota.notas.includes('sem abertura neste episódio'));
  assert.ok(r.nota.notas.some(n => n.includes('Português: 90–500 s')));
});

test('sem fala ativa reprova legenda sem ultrapassar ~70 s, inclusive abertura lenta', async () => {
  for (const lento of [false, true]) {
    const r = await executar({ semFala: true, lento });
    assert.ok(r.nota.falhas.includes('legenda apareceu na tela'));
    assert.ok(r.agora < 70000, String(r.agora));
  }
});

test('alvo otimista do salto não aprova abertura cujo seek falhou', async () => {
  const r = await executar({ saltoFalha: true });
  assert.ok(r.nota.falhas.includes('Pular abertura levou ao fim da abertura'));
  assert.ok(!r.acoes.some(a => a.texto.includes('direita 3')));
});

test('troca de áudio que trava o vídeo reprova o relógio', async () => {
  const r = await executar({ audioTrava: true });
  assert.ok(r.nota.falhas.includes('relógio continuou andando após trocar áudio (3 s)'));
});
