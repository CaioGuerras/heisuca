import { test } from 'node:test';
import assert from 'node:assert/strict';
import { filtrarBibliotecas, juntarContinuar, montarFileiras } from '../src/nucleo/fileiras.ts';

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
