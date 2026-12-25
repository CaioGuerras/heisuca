import { test } from 'node:test';
import assert from 'node:assert/strict';
import { resumoMidia, ajustarEpisodios, criarFocoTitulo, duracao, escolherAlvo, moverTitulo, relogio, rotuloEp, rotuloPrincipal, TICKS, janelaTitulo, progressoEpisodio } from '../src/nucleo/titulo.ts';

const SERIE = { botoes: 2, temporadas: 3, episodios: 10 };

test('título: baixo passa por botões → temporadas → episódios e para', () => {
  const e = criarFocoTitulo();
  assert.equal(moverTitulo(e, 'cima', SERIE), 'nada');
  assert.equal(moverTitulo(e, 'baixo', SERIE), 'foco');
  assert.equal(e.zona, 'temporadas');
  assert.equal(moverTitulo(e, 'baixo', SERIE), 'foco');
  assert.equal(e.zona, 'episodios');
  assert.equal(moverTitulo(e, 'baixo', SERIE), 'nada');
});

test('título: uma temporada só pula a fileira de temporadas; filme só tem botões', () => {
  const e = criarFocoTitulo();
  moverTitulo(e, 'baixo', { botoes: 2, temporadas: 1, episodios: 5 });
  assert.equal(e.zona, 'episodios');
  const f = criarFocoTitulo();
  assert.equal(moverTitulo(f, 'baixo', { botoes: 3, temporadas: 0, episodios: 0 }), 'nada');
  assert.equal(moverTitulo(f, 'direita', { botoes: 3, temporadas: 0, episodios: 0 }), 'foco');
  assert.equal(f.botao, 1);
});

test('título: trocar de temporada lembra o episódio de cada uma', () => {
  const e = criarFocoTitulo();
  e.zona = 'episodios';
  for (let i = 0; i < 4; i++) moverTitulo(e, 'direita', SERIE);
  assert.equal(e.episodio, 4);
  moverTitulo(e, 'cima', SERIE);
  assert.equal(moverTitulo(e, 'direita', SERIE), 'temporada');
  assert.equal(e.temporada, 1);
  assert.equal(e.episodio, 0);
  assert.equal(moverTitulo(e, 'esquerda', SERIE), 'temporada');
  assert.equal(e.episodio, 4);
  assert.equal(moverTitulo(e, 'esquerda', SERIE), 'nada');
});

test('título: episódios que chegam menores puxam o foco para o último', () => {
  const e = criarFocoTitulo(0, 9);
  ajustarEpisodios(e, 3);
  assert.equal(e.episodio, 2);
  e.zona = 'episodios';
  ajustarEpisodios(e, 0);
  assert.equal(e.zona, 'botoes');
});

test('título: textos', () => {
  assert.equal(duracao(112 * 60 * TICKS), '1 h 52 min');
  assert.equal(duracao(120 * 60 * TICKS), '2 h');
  assert.equal(duracao(24 * 60 * TICKS), '24 min');
  assert.equal(duracao(undefined), '');
  assert.equal(relogio((42 * 60 + 10 + 3600) * TICKS), '1:42:10');
  assert.equal(relogio(65 * TICKS), '1:05');
  assert.equal(rotuloEp({ ParentIndexNumber: 2, IndexNumber: 3 }), 'T2:E3');
  assert.equal(rotuloEp({ ParentIndexNumber: 0, IndexNumber: 1 }), 'Especial 1');
  assert.equal(rotuloPrincipal({ ParentIndexNumber: 1, IndexNumber: 1 }, 0, true), 'Assistir');
  assert.equal(rotuloPrincipal({ ParentIndexNumber: 1, IndexNumber: 2 }, 5, true), 'Continuar');
  assert.equal(rotuloPrincipal(null, 65 * TICKS, false), 'Continuar');
  assert.equal(rotuloPrincipal(null, 0, false), 'Assistir');
});

test('título: baixo sai dos episódios para o segundo plano sem ação intermediária', () => {
  const e = criarFocoTitulo(); e.zona = 'episodios'; e.episodio = 3;
  assert.equal(moverTitulo(e, 'baixo', { ...SERIE, elenco: 2 }), 'foco');
  assert.equal(e.zona, 'elenco');
  moverTitulo(e, 'cima', { ...SERIE, elenco: 2 });
  assert.equal(e.zona, 'episodios'); assert.equal(e.episodio, 3);
});

test('título: alvo da série = episódio pela metade quando vem igual ou depois do NextUp', () => {
  const e1 = { Id: 'e1', ParentIndexNumber: 1, IndexNumber: 1 };
  const e4 = { Id: 'e4', ParentIndexNumber: 1, IndexNumber: 4 };
  const e7 = { Id: 'e7', ParentIndexNumber: 1, IndexNumber: 7 };
  const t2 = { Id: 't2', ParentIndexNumber: 2, IndexNumber: 1 };
  assert.equal(escolherAlvo(e1, e4)?.Id, 'e4');   // nunca terminou nenhum: NextUp dá o 1º
  assert.equal(escolherAlvo(e7, e4)?.Id, 'e7');   // largou o 4º e seguiu até o 6º
  assert.equal(escolherAlvo(e4, e4)?.Id, 'e4');
  assert.equal(escolherAlvo(e7, t2)?.Id, 't2');   // temporada seguinte vem depois
  assert.equal(escolherAlvo(null, e4)?.Id, 'e4');
  assert.equal(escolherAlvo(e1, null)?.Id, 'e1');
  assert.equal(escolherAlvo(null, null), null);
});


test('detalhes: janela cobre a área visível e limita série com 50 mil episódios a 9 cartões', () => {
  const passo = 408, vis = 1728, total = 50_000;
  for (let d = 0; d <= total * passo - vis - 24; d += 317) {
    const [a, b] = janelaTitulo(d, passo, total, vis);
    assert.ok(a <= Math.floor(d / passo));
    assert.ok(b >= Math.ceil((d + vis) / passo) - 1);
    assert.ok(b - a + 1 <= 9);
    assert.ok(a >= 0 && b < total);
  }
  assert.deepEqual(janelaTitulo(0, passo, 0, vis), [0, -1]);
  assert.deepEqual(janelaTitulo(0, passo, 1, vis), [0, 0]);
  // Três primeiras setas usam os mesmos cartões montados.
  assert.deepEqual(janelaTitulo(0, passo, total, vis), janelaTitulo(706, passo, total, vis));
});

test('detalhes: progresso por ticks, percentual explícito, visto e dados inválidos', () => {
  assert.equal(progressoEpisodio({ RunTimeTicks: 100, UserData: { PlaybackPositionTicks: 40 } }), 40);
  assert.equal(progressoEpisodio({ RunTimeTicks: 100, UserData: { PlaybackPositionTicks: 40, PlayedPercentage: 20 } }), 20);
  assert.equal(progressoEpisodio({ UserData: { Played: true } }), 100);
  assert.equal(progressoEpisodio({ UserData: { PlayedPercentage: 120 } }), 100);
  assert.equal(progressoEpisodio({ UserData: { PlayedPercentage: -5 } }), 0);
  assert.equal(progressoEpisodio({ UserData: { PlayedPercentage: NaN } }), 0);
  assert.equal(progressoEpisodio({}), 0);
});

test('detalhes: filme passa por elenco e similares e volta pelos mesmos pontos', () => {
  const f = criarFocoTitulo();
  const n = { botoes: 2, temporadas: 0, episodios: 0, elenco: 15, similares: 12 };
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'elenco');
  moverTitulo(f, 'direita', n); assert.equal(f.elenco, 1);
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'similares');
  for (let i = 0; i < 20; i++) moverTitulo(f, 'direita', n);
  assert.equal(f.similar, 11);
  assert.equal(moverTitulo(f, 'baixo', n), 'nada');
  moverTitulo(f, 'cima', n); assert.equal(f.zona, 'elenco'); assert.equal(f.elenco, 1);
  moverTitulo(f, 'cima', n); assert.equal(f.zona, 'botoes');
});
test('detalhes: série passa dos episódios ao segundo plano; zonas ausentes são puladas', () => {
  const f = criarFocoTitulo();
  const n = { botoes: 2, temporadas: 3, episodios: 8, similares: 3 };
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'temporadas');
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'episodios');
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'similares');
  moverTitulo(f, 'cima', n); assert.equal(f.zona, 'episodios');
});


test('detalhes: resumo de mídia em PT-BR, vazio sem fluxos, áudio sem duplicação', () => {
  assert.equal(resumoMidia([]), '');
  assert.equal(resumoMidia([
    { Type: 'Video', Height: 1080, Codec: 'h264', VideoRange: 'SDR' },
    { Type: 'Audio', Language: 'por', Channels: 6 },
    { Type: 'Audio', Language: 'jpn', Channels: 2 },
    { Type: 'Audio', Language: 'por', Channels: 6 },
  ]), '1080p · H.264 · SDR · Português (Brasil) 5.1 / Japonês 2.0');
});
