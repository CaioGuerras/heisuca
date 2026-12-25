import { test } from 'node:test';
import assert from 'node:assert/strict';
import { comTotalOpcional, filtrarBibliotecas, juntarContinuar, montarFileiras } from '../src/nucleo/fileiras.ts';

test('continuar: Resume precede NextUp; deduplica séries e filmes sem reordenar', () => {
  const meio = { Id: 'e4', SeriesId: 's1' }, filme = { Id: 'f1' };
  assert.deepEqual(juntarContinuar([meio, filme, { Id: 'e5', SeriesId: 's1' }], [
    { Id: 'e1', SeriesId: 's1' }, { Id: 'f1' }, { Id: 'e2', SeriesId: 's2' }, { Id: 's2' },
  ]), [meio, filme, { Id: 'e2', SeriesId: 's2' }]);
  assert.deepEqual(juntarContinuar([], []), []);
});
test('bibliotecas: conserva ordem e nomes, exclui coleções e mídia sem vídeo', () => {
  const tipos = ['movies', 'boxsets', 'music', 'tvshows', 'photos', 'books', 'playlists', 'livetv', '', 'homevideos', 'mixed'];
  assert.deepEqual(filtrarBibliotecas(tipos.map(CollectionType => ({ CollectionType }))).map(b => b.CollectionType), ['movies', 'tvshows', '', 'homevideos', 'mixed']);
  assert.deepEqual(filtrarBibliotecas([{ MediaType: 'Audio' }, { MediaType: 'Video' }]), [{ MediaType: 'Video' }]);
});
test('fileiras: curtas ficam curtas, vazias e cartões sem capa saem', () => {
  assert.deepEqual(montarFileiras([{ titulo: 'Animes', itens: [1, 0, 2] }, { titulo: 'Vazia', itens: [0] }], Boolean), [{ titulo: 'Animes', itens: [1, 2] }]);
  assert.equal(montarFileiras([{ titulo: 'Filmes', itens: Array.from({ length: 30 }, (_, n) => n + 1) }], Boolean)[0].itens.length, 20);
});

test('fileiras: preserva identidade, total e campos extras após filtrar e cortar', () => {
  const f = montarFileiras([{ titulo: 'Animes', bibliotecaId: 'a', total: 1887, origem: 'servidor', itens: [0, ...Array.from({length: 25}, (_, i) => i + 1)] }], Boolean)[0];
  assert.equal(f.bibliotecaId, 'a'); assert.equal(f.total, 1887); assert.equal(f.origem, 'servidor');
  assert.deepEqual(f.itens, Array.from({length: 20}, (_, i) => i + 1));
});

test('contagem lenta ou recusada não prende as novidades; contagem pronta é preservada', async () => {
  assert.deepEqual(await comTotalOpcional(Promise.resolve([1]), new Promise<number>(() => {}), 20), {itens: [1], total: undefined});
  const tarde = new Promise<number>(r => setTimeout(() => r(204), 5));
  assert.deepEqual(await comTotalOpcional(Promise.resolve([1]), tarde, 200), {itens: [1], total: 204});
  assert.deepEqual(await comTotalOpcional(Promise.reject(Error('fora')), Promise.resolve(3)), {itens: [], total: 3});
  assert.deepEqual(await comTotalOpcional(Promise.resolve([1]), Promise.reject(Error('fora do ar'))), {itens: [1], total: undefined});
  assert.deepEqual(await comTotalOpcional(Promise.resolve([1]), Promise.resolve(1887)), {itens: [1], total: 1887});
});
