import { test } from 'node:test';
import assert from 'node:assert/strict';
import { lerPayload, montarPreview, subtitulo, type ItemHub } from '../src/nucleo/smarthub.ts';

const EP: ItemHub = { Id: 'a1', Name: 'O começo', Type: 'Episode', SeriesName: 'Série X', ParentIndexNumber: 2, IndexNumber: 5, imagem: 'http://s/i.jpg' };
const FILME: ItemHub = { Id: 'b2', Name: 'Filme Y', Type: 'Movie', ProductionYear: 2021, imagem: 'http://s/f.jpg' };

test('smart hub: subtítulo do episódio e do filme', () => {
  assert.equal(subtitulo(EP), 'T2 · E5  O começo');
  assert.equal(subtitulo(FILME), '2021');
  assert.equal(subtitulo({ ...FILME, ProductionYear: undefined }), '');
});

test('smart hub: monta sections/tiles; episódio leva o nome da série', () => {
  const j = JSON.parse(montarPreview([{ titulo: 'Continuar assistindo', itens: [EP, FILME] }])!);
  assert.equal(j.sections.length, 1);
  const [t0, t1] = j.sections[0].tiles;
  assert.equal(j.sections[0].title, 'Continuar assistindo');
  assert.equal(t0.title, 'Série X');
  assert.equal(t0.image_ratio, '16by9');
  assert.equal(t0.is_playable, false);
  assert.deepEqual(JSON.parse(t0.action_data), { id: 'a1', nome: 'Série X · O começo', tipo: 'Episode' });
  assert.equal(t1.title, 'Filme Y');
});

test('smart hub: sem imagem fica de fora; bloco vazio some; nada = null', () => {
  const j = JSON.parse(montarPreview([{ titulo: 'A', itens: [{ ...EP, imagem: '' }] }, { titulo: 'B', itens: [FILME] }])!);
  assert.deepEqual(j.sections.map((s: { title: string }) => s.title), ['B']);
  assert.equal(montarPreview([{ titulo: 'A', itens: [] }]), null);
});

test('smart hub: limita os cartões por fileira', () => {
  const muitos = Array.from({ length: 30 }, (_, i) => ({ ...FILME, Id: 'f' + i }));
  const j = JSON.parse(montarPreview([{ titulo: 'A', itens: muitos }], 12)!);
  assert.equal(j.sections[0].tiles.length, 12);
});

test('smart hub: o PAYLOAD do cartão volta como alvo; lixo vira null', () => {
  const acao = JSON.parse(JSON.parse(montarPreview([{ titulo: 'A', itens: [EP] }])!).sections[0].tiles[0].action_data);
  const payload = JSON.stringify({ values: JSON.stringify(acao) });
  assert.deepEqual(lerPayload(payload), { id: 'a1', nome: 'Série X · O começo', tipo: 'Episode' });
  assert.equal(lerPayload(''), null);
  assert.equal(lerPayload('{'), null);
  assert.equal(lerPayload(JSON.stringify({ values: '{"id":"../x"}' })), null);
  assert.equal(lerPayload(JSON.stringify({ values: '{"nome":"a"}' })), null);
});

test('smart hub plex: id do catálogo só em guid plex://', async () => {
  const { idCatalogo } = await import('../src/nucleo/smarthub.ts');
  assert.equal(idCatalogo('plex://episode/5d9c086c46115600200aa2fe'), '5d9c086c46115600200aa2fe');
  assert.equal(idCatalogo('plex://movie/5d776b59ad5437001f79c6f8'), '5d776b59ad5437001f79c6f8');
  assert.equal(idCatalogo('com.plexapp.agents.imdb://tt0944947?lang=en'), null);
  assert.equal(idCatalogo('plex://episode/../x'), null);
  assert.equal(idCatalogo(undefined), null);
});

test('smart hub plex: imagem pública 16:9, nunca de outra origem', async () => {
  const { imagemCatalogo, fotoPlex } = await import('../src/nucleo/smarthub.ts');
  const art = 'https://image.tmdb.org/t/p/original/fundo.jpg', cena = 'https://metadata-static.plex.tv/a/b.jpg';
  assert.equal(imagemCatalogo({ type: 'movie', art, thumb: 'https://image.tmdb.org/t/p/original/poster.jpg' }), fotoPlex(art));
  assert.equal(imagemCatalogo({ type: 'episode', art, thumb: cena }), fotoPlex(cena));
  assert.equal(imagemCatalogo({ type: 'show', Image: [{ type: 'background', url: art }] }), fotoPlex(art));
  assert.equal(imagemCatalogo({ type: 'movie', art: 'https://192.0.2.1:32400/library/x?X-Plex-Token=abc' }), '');
  assert.equal(imagemCatalogo({ type: 'movie' }), '');
  assert.equal(imagemCatalogo(null), '');
  assert.ok(fotoPlex(art).startsWith('https://images.plex.tv/photo?height=507&minSize=1&upscale=1&url=https%3A%2F%2F'));
});
