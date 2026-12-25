import { test } from 'node:test';
import * as biblioteca from '../src/nucleo/biblioteca.ts';
import assert from 'node:assert/strict';
import { comparador, juntarBibliotecas, type Fonte } from '../comum/telas/explorar.ts';
import {
  criarFocoBiblioteca, moverBiblioteca, voltarBiblioteca, janelaBiblioteca, deslocamento, esquerdaPoster,
  milhar, metaBiblioteca, legendaBiblioteca, PaginacaoBiblioteca, precisaPagina, juntarFontes as juntar, comPrazo,
} from '../src/nucleo/biblioteca.ts';
const juntarFontes = (fontes: Fonte[], ordem: string) => juntar(fontes, ordem, comparador(ordem));
import { alvoDoCartao, criarFoco, mover } from '../src/nucleo/foco.ts';

const itens = (inicio: number, n: number) => Array.from({length: n}, (_, i) => ({Id: String(inicio + i)}));
const pagina = (inicio: number, n: number, total = 1887) => ({Items: itens(inicio, n), TotalRecordCount: total});

test('pílulas param nas pontas, descem no índice lembrado e não descem na lista vazia', () => {
  const f = criarFocoBiblioteca(); f.indice = 10;
  assert.equal(moverBiblioteca(f, 'esquerda', 11, 5, 2), false);
  for (let i = 0; i < 10; i++) moverBiblioteca(f, 'direita', 11, 5, 2);
  assert.equal(f.pilula, 4);
  assert.equal(moverBiblioteca(f, 'cima', 11, 5, 2), false);
  assert.equal(moverBiblioteca(f, 'baixo', 0, 5, 2), false);
  moverBiblioteca(f, 'baixo', 11, 5, 2); assert.equal(f.indice, 10); assert.equal(f.zona, 'grade');
});
test('grade vazia preserva o foco lembrado e só sobe para a pílula escolhida', () => {
  const f = criarFocoBiblioteca(1); f.zona = 'grade'; f.indice = 100;
  for (const t of ['canalMais', 'canalMenos', 'baixo', 'direita', 'esquerda'] as const) {
    assert.equal(moverBiblioteca(f, t, 0, 5, 2), false, t);
    assert.deepEqual(f, {zona: 'grade', pilula: 1, indice: 100});
  }
  assert.equal(moverBiblioteca(f, 'cima', 0, 5, 2), true);
  assert.deepEqual(f, {zona: 'pilulas', pilula: 2, indice: 100});
});
test('rolagem das pílulas mantém folga nas duas bordas e nunca fica negativa', () => {
  assert.equal(typeof biblioteca.rolagemPilulas, 'function');
  assert.equal(biblioteca.rolagemPilulas(100, 120, 60, 200), 100);
  assert.equal(biblioteca.rolagemPilulas(100, 280, 60, 200), 148);
  assert.equal(biblioteca.rolagemPilulas(100, 90, 60, 200), 82);
  assert.equal(biblioteca.rolagemPilulas(100, 0, 60, 200), 0);
  assert.equal(biblioteca.rolagemPilulas(0, 8, 60, 200), 0);
  assert.equal(biblioteca.rolagemPilulas(0, 132, 60, 200), 0);
  assert.equal(biblioteca.rolagemPilulas(100, 90, 60, 200, 12), 78);
});
test('grade para nas bordas da linha, mantém coluna e limita pela última linha curta', () => {
  const f = criarFocoBiblioteca(); f.zona = 'grade';
  assert.equal(moverBiblioteca(f, 'esquerda', 17, 5, 2), false);
  f.indice = 6; assert.equal(moverBiblioteca(f, 'direita', 17, 5, 2), false);
  moverBiblioteca(f, 'baixo', 17, 5, 2); assert.equal(f.indice, 13);
  moverBiblioteca(f, 'baixo', 17, 5, 2); assert.equal(f.indice, 16);
  assert.equal(moverBiblioteca(f, 'baixo', 17, 5, 2), false);
  assert.equal(moverBiblioteca(f, 'direita', 17, 5, 2), false);
  moverBiblioteca(f, 'cima', 17, 5, 2); assert.equal(f.indice, 9);
  moverBiblioteca(f, 'cima', 17, 5, 2); assert.equal(f.indice, 2);
  moverBiblioteca(f, 'cima', 17, 5, 2); assert.equal(f.zona, 'pilulas'); assert.equal(f.pilula, 2);
});
test('Voltar sobe ao topo antes de fechar; CH± anda três linhas entre os carregados', () => {
  const f = criarFocoBiblioteca(); f.zona = 'grade'; f.indice = 8;
  moverBiblioteca(f, 'canalMais', 60, 5, 1); assert.equal(f.indice, 29);
  moverBiblioteca(f, 'canalMenos', 60, 5, 1); assert.equal(f.indice, 8);
  f.indice = 58; moverBiblioteca(f, 'canalMais', 60, 5, 1); assert.equal(f.indice, 59);
  assert.equal(voltarBiblioteca(f), false); assert.equal(f.indice, 0); assert.equal(deslocamento(f.indice), 0);
  assert.equal(voltarBiblioteca(f), true);
  f.indice = 6; assert.equal(voltarBiblioteca(f), true);
  f.zona = 'pilulas'; assert.equal(voltarBiblioteca(f), true);
});
test('janela respeita índices e limites de 35 cartões e 28 imagens em todo o acervo', () => {
  for (const total of [0, 1, 7, 59, 60, 61, 1887]) {
    for (let i = 0; i < Math.max(1, total); i++) {
      const j = janelaBiblioteca(i, total), topo = Math.max(0, Math.floor(i / 7) - 1);
      assert.deepEqual(j.cartoes, [Math.min(total, Math.max(0, topo - 1) * 7), Math.min(total, (topo + 4) * 7)]);
      assert.deepEqual(j.imagens, [Math.min(total, topo * 7), Math.min(total, (topo + 4) * 7)]);
      assert.ok(j.cartoes[1] - j.cartoes[0] <= 35); assert.ok(j.imagens[1] - j.imagens[0] <= 28);
      if (total) assert.ok(i >= j.imagens[0] && i < j.imagens[1]);
      assert.equal(deslocamento(i), topo * 332);
    }
  }
  assert.equal(esquerdaPoster(0), 96); assert.equal(esquerdaPoster(6), 1624);
});
test('paginação pede a 4 linhas do fim (28 itens), um pedido por vez e não pede se acabou', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  let resolver!: (d: ReturnType<typeof pagina>) => void;
  const primeiro = p.carregar(() => new Promise(r => { resolver = r; }));
  assert.equal(p.podePedir(0), false);
  assert.equal(await p.carregar(async () => { throw Error('não pode pedir'); }), false);
  resolver(pagina(0, 60, 120)); await primeiro;
  assert.equal(p.podePedir(31), false); assert.equal(p.podePedir(32), true);
  await p.carregar(async (i, l) => { assert.equal(i, 60); assert.equal(l, 60); return pagina(60, 60, 120); });
  assert.equal(p.podePedir(119), false); assert.equal(precisaPagina(119, 120, 120), false);
});
test('resposta velha não muda lista nem desbloqueia o pedido novo', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  let antiga!: (d: ReturnType<typeof pagina>) => void, nova!: (d: ReturnType<typeof pagina>) => void;
  const a = p.carregar(() => new Promise(r => { antiga = r; })); p.invalidar();
  const b = p.carregar(() => new Promise(r => { nova = r; }));
  antiga(pagina(0, 60)); assert.equal(await a, false); assert.equal(p.itens.length, 0); assert.equal(p.ocupado, true);
  nova(pagina(60, 60)); await b; assert.equal(p.itens[0].Id, '60');
});
test('repetição na borda é descartada por Id, posição do servidor conta os repetidos', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  await p.carregar(async () => pagina(0, 60));
  await p.carregar(async () => pagina(59, 60));
  assert.equal(p.itens.length, 119); assert.equal(p.inicio, 120); assert.equal(new Set(p.itens.map(i => i.Id)).size, 119);
});
test('erro seguinte preserva lista e espera dois segundos para tentar; primeira página também pode falhar', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  const t = Date.now() + 100000;
  await p.carregar(async () => pagina(0, 60), t);
  await p.carregar(async () => { throw Error('fora do ar'); }, t + 100);
  assert.equal(p.itens.length, 60); assert.equal(p.inicio, 60); assert.equal(p.erro, true);
  assert.equal(p.podePedir(59, t + 2099), false); assert.equal(p.podePedir(59, t + 2100), true);
  await p.carregar(async i => pagina(i, 60), t + 2100); assert.equal(p.erro, false); assert.equal(p.itens.length, 120);
  const vazio = new PaginacaoBiblioteca<{Id: string}>();
  await vazio.carregar(async () => { throw Error('primeira'); }, t);
  assert.equal(vazio.paginas, 0); assert.equal(vazio.erro, true);
});
test('erro demorado conta a espera de dois segundos a partir da rejeição', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  await p.carregar(async () => pagina(0, 60));
  const agora = Date.now();
  await p.carregar(async () => {
    await new Promise(r => setTimeout(r, 50));
    throw Error('fora do ar');
  }, agora);
  assert.equal(p.podePedir(59, agora + 2010), false);
  assert.equal(p.podePedir(59, Date.now() + 2000), true);
});
test('servidor vazio com total incoerente não causa pedidos sem fim', async () => {
  const p = new PaginacaoBiblioteca<{Id: string}>();
  await p.carregar(async () => pagina(0, 0, 1887)); assert.equal(p.podePedir(0), false);
});
test('milhar, meta e legenda sem dados opcionais', () => {
  assert.equal(milhar(1887), '1.887'); assert.equal(milhar(0), '0');
  assert.equal(metaBiblioteca({ProductionYear: 2024, Genres: ['Ação', 'Aventura', 'Animação', 'Drama']}), '2024 · Ação, Aventura, Animação');
  assert.equal(metaBiblioteca({Genres: ['Drama']}), 'Drama'); assert.equal(metaBiblioteca({ProductionYear: 2024}), '2024'); assert.equal(metaBiblioteca({}), '');
  assert.equal(legendaBiblioteca({total: 1887}), 'Todos os 1.887 títulos');
  assert.equal(legendaBiblioteca({total: 1}), '1 título'); assert.equal(legendaBiblioteca({total: 0}), '0 títulos');
  assert.equal(legendaBiblioteca({}), 'Todos os títulos');
});
test('cartão extra é alcançável e seu alvo é diferente do título', () => {
  const fil = {bibliotecaId: 'a', itens: itens(0, 20)}, f = criarFoco(1);
  for (let i = 0; i < 20; i++) mover(f, 'direita', [21], 7);
  assert.equal(f.coluna, 20); assert.deepEqual(alvoDoCartao(fil, f.coluna), {tipo: 'ver-tudo', chave: 'a'});
  assert.deepEqual(alvoDoCartao(fil, 19), {tipo: 'item', item: fil.itens[19]});
  assert.equal(alvoDoCartao({itens: fil.itens}, 20), null);
});

const depois = <T>(ms: number, valor: T) => new Promise<T>(r => setTimeout(() => r(valor), ms));

test('junção espera a fonte pendente após erro e repete só a posição que falhou, sem perder itens', async () => {
  const pedidos: number[][] = [[], []];
  let falhar = true, terminou = false;
  const erro = Error('fora do ar');
  const fontes: Fonte[] = [0, 1].map(f => async (i, n) => {
    pedidos[f].push(i);
    if (i === 60 && !f && falhar) { falhar = false; throw erro; }
    const d = {Items: itens(f * 120 + i, Math.min(n, 120 - i)), TotalRecordCount: 120};
    if (i === 60 && f) { await depois(20, null); terminou = true; }
    return d;
  });
  const fonte = juntarFontes(fontes, 'adicionados');
  const todos = (await fonte(0, 60)).Items;
  await assert.rejects(fonte(60, 60), e => { assert.equal(terminou, true); return e === erro; });
  todos.push(...(await fonte(60, 60)).Items);
  assert.deepEqual(pedidos, [[0, 60, 60], [0, 60]]);
  for (let i = 0; i < 5; i++) {
    const d = await fonte(todos.length, 60);
    assert.equal(d.TotalRecordCount, 240);
    if (!d.Items.length) break;
    todos.push(...d.Items);
  }
  assert.equal(todos.length, 240);
  assert.deepEqual(todos.map(i => Number(i.Id)).sort((a, b) => a - b), Array.from({length: 240}, (_, i) => i));
});

test('adicionados intercala pela data mais nova de cada fonte', async () => {
  const fontes: Fonte[] = [[6, 2], [5, 4, 1], [3]].map(datas => async () => ({
    Items: datas.map(d => ({Id: String(d), DateCreated: `2026-12-0${d}T00:00:00Z`})), TotalRecordCount: datas.length,
  }));
  assert.deepEqual((await juntarFontes(fontes, 'adicionados')(99, 60)).Items.map(i => i.Id), ['6', '5', '4', '3', '2', '1']);
});

test('adicionados alterna quando alguma fonte não traz DateCreated', async () => {
  const fontes: Fonte[] = [0, 1].map(f => async () => ({
    Items: itens(f * 2, 2).map(i => f ? i : {...i, DateCreated: '2026-12-25T00:00:00Z'}), TotalRecordCount: 2,
  }));
  assert.deepEqual((await juntarFontes(fontes, 'adicionados')(0, 60)).Items.map(i => i.Id), ['0', '2', '1', '3']);
});

test('nome mantém a ordem da junção do site', async () => {
  const fontes: Fonte[] = [['Água', 'Lua'], ['Casa', 'Sol']].map(nomes => async (i, n) => ({
    Items: nomes.slice(i, i + n).map(Name => ({Id: Name, Name})), TotalRecordCount: nomes.length,
  }));
  const tv = juntarFontes(fontes, 'nome'), site = juntarBibliotecas(fontes, 'nome');
  for (let i = 0; i < 6; i += 2) assert.deepEqual(await tv(i, 2), await site(i, 2));
});

test('prazo rejeita pedido demorado e resolve pedido que chega antes', async () => {
  await assert.rejects(comPrazo(depois(30, 'tarde'), 5), {message: 'prazo'});
  assert.equal(await comPrazo(depois(1, 'pronto'), 1000), 'pronto');
  const erro = Error('rede');
  await assert.rejects(comPrazo(Promise.reject(erro), 1000), e => e === erro);
});

test('resposta após o prazo não muda a posição nem a lista da junção', async () => {
  let responder!: (d: ReturnType<typeof pagina>) => void;
  const pedidos: number[] = [];
  const fonte = juntarFontes([async (i, n) => {
    pedidos.push(i);
    return comPrazo(pedidos.length === 1 ? new Promise(r => { responder = r; }) : Promise.resolve(pagina(i, n, 60)), 5);
  }], 'nome');
  await assert.rejects(fonte(0, 60), {message: 'prazo'});
  const d = await fonte(0, 60);
  responder(pagina(100, 60, 200));
  await depois(10, null);
  assert.deepEqual(pedidos, [0, 0]);
  assert.deepEqual(d, pagina(0, 60, 60));
  assert.deepEqual(await fonte(60, 60), {Items: [], TotalRecordCount: 60});
});

test('junção vazia termina sem pedidos e erro indefinido também rejeita', async () => {
  assert.deepEqual(await juntarFontes([], 'nome')(0, 60), {Items: [], TotalRecordCount: 0});
  let rejeitou = false;
  await juntarFontes([async () => { throw undefined; }], 'nome')(0, 60).then(
    () => assert.fail('deveria rejeitar'), e => { assert.equal(e, undefined); rejeitou = true; });
  assert.equal(rejeitou, true);
});
