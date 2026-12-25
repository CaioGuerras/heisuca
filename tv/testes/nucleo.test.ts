import { acionarMenu } from '../src/nucleo/foco.ts';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { criarFoco, mover, voltarAoComeco } from '../src/nucleo/foco.ts';
import { deslocTrilho, deslocX, deslocY, janela, janelaX } from '../src/nucleo/rolagem.ts';
import { PilhaVoltar } from '../src/nucleo/voltar.ts';
import { REGISTRAR, teclaDe } from '../src/nucleo/teclas.ts';

const GRADE = [20, 20, 20, 20, 20, 20];

test('foco: direita e esquerda param nas pontas; coluna 0 leva ao menu', () => {
  const e = criarFoco(6);
  for (let i = 0; i < 30; i++) mover(e, 'direita', GRADE, 4);
  assert.equal(e.coluna, 19);
  assert.equal(mover(e, 'direita', GRADE, 4), false);
  for (let i = 0; i < 19; i++) mover(e, 'esquerda', GRADE, 4);
  assert.equal(e.coluna, 0);
  assert.equal(e.zona, 'grade');
  assert.equal(mover(e, 'esquerda', GRADE, 4), true);
  assert.equal(e.zona, 'menu');
  assert.equal(mover(e, 'esquerda', GRADE, 4), false);
});

test('foco: cada fileira lembra a própria coluna', () => {
  const e = criarFoco(6);
  for (let i = 0; i < 7; i++) mover(e, 'direita', GRADE, 4);
  mover(e, 'baixo', GRADE, 4);
  assert.deepEqual([e.fileira, e.coluna], [1, 0]);
  mover(e, 'direita', GRADE, 4); mover(e, 'direita', GRADE, 4);
  mover(e, 'cima', GRADE, 4);
  assert.deepEqual([e.fileira, e.coluna], [0, 7]);
  mover(e, 'baixo', GRADE, 4);
  assert.deepEqual([e.fileira, e.coluna], [1, 2]);
});

test('foco: pula fileira vazia e limita a coluna à fileira menor', () => {
  const e = criarFoco(3);
  const t = [20, 0, 5];
  e.memoria[2] = 15;
  mover(e, 'baixo', t, 4);
  assert.deepEqual([e.fileira, e.coluna], [2, 4]);
  assert.equal(mover(e, 'baixo', t, 4), false);
  mover(e, 'cima', t, 4);
  assert.equal(e.fileira, 0);
});

test('foco: menu sobe e desce e devolve à grade onde estava', () => {
  const e = criarFoco(6);
  mover(e, 'baixo', GRADE, 4); mover(e, 'baixo', GRADE, 4);
  mover(e, 'esquerda', GRADE, 4);
  mover(e, 'baixo', GRADE, 4); mover(e, 'baixo', GRADE, 4); mover(e, 'baixo', GRADE, 4); mover(e, 'baixo', GRADE, 4);
  assert.equal(e.menu, 3);
  mover(e, 'direita', GRADE, 4);
  assert.deepEqual([e.zona, e.fileira, e.coluna], ['grade', 2, 0]);
});

test('foco: voltar leva ao começo da fileira e depois ao topo', () => {
  const e = criarFoco(6);
  mover(e, 'baixo', GRADE, 4); mover(e, 'direita', GRADE, 4);
  assert.equal(voltarAoComeco(e, GRADE), true);
  assert.deepEqual([e.fileira, e.coluna], [1, 0]);
  assert.equal(voltarAoComeco(e, GRADE), true);
  assert.deepEqual([e.fileira, e.coluna], [0, 0]);
  assert.equal(voltarAoComeco(e, GRADE), false);
});

test('destaque: foco começa no Assistir; direita e esquerda nos botões; esquerda no 1º abre o menu no Início', () => {
  const e = criarFoco(6, 2);
  assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
  assert.equal(mover(e, 'direita', GRADE, 9, 2), true);
  assert.equal(e.botao, 1);
  assert.equal(mover(e, 'direita', GRADE, 9, 2), false);
  assert.equal(mover(e, 'cima', GRADE, 9, 2), false);
  mover(e, 'esquerda', GRADE, 9, 2);
  assert.equal(e.botao, 0);
  e.menu = 5;
  assert.equal(mover(e, 'esquerda', GRADE, 9, 2), true);
  assert.deepEqual([e.zona, e.menu], ['menu', 2]);
  assert.equal(mover(e, 'esquerda', GRADE, 9, 2), false);
  mover(e, 'direita', GRADE, 9, 2);
  assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
});

test('destaque: baixo vai à 1ª fileira com cartão; cima na 1ª fileira volta ao Assistir', () => {
  const t = [0, 20, 20];
  const e = criarFoco(3, 2);
  mover(e, 'direita', t, 9, 2);
  assert.equal(mover(e, 'baixo', t, 9, 2), true);
  assert.deepEqual([e.zona, e.fileira, e.coluna], ['grade', 1, 0]);
  mover(e, 'direita', t, 9, 2); mover(e, 'direita', t, 9, 2);
  assert.equal(mover(e, 'cima', t, 9, 2), true);
  assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
  mover(e, 'baixo', t, 9, 2);
  assert.deepEqual([e.fileira, e.coluna], [1, 2], 'a fileira lembra a coluna');
});

test('destaque: voltar sobe da grade ao destaque e só então pede para sair', () => {
  const e = criarFoco(6, 2);
  mover(e, 'baixo', GRADE, 9, 2); mover(e, 'baixo', GRADE, 9, 2); mover(e, 'direita', GRADE, 9, 2);
  assert.equal(voltarAoComeco(e, GRADE, 2), true);
  assert.deepEqual([e.zona, e.fileira, e.coluna], ['grade', 1, 0]);
  assert.equal(voltarAoComeco(e, GRADE, 2), true);
  assert.deepEqual([e.zona, e.fileira, e.coluna], ['grade', 0, 0]);
  assert.equal(voltarAoComeco(e, GRADE, 2), true);
  assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
  assert.equal(voltarAoComeco(e, GRADE, 2), false);
  mover(e, 'esquerda', GRADE, 9, 2);
  assert.equal(voltarAoComeco(e, GRADE, 2), true);
  assert.equal(e.zona, 'destaque');
});

test('Início: ambos os botões devolvem à coluna lembrada da 1ª fila, inclusive após abrir o menu', () => {
  for (const t of [[20, 10], [0, 20, 10]]) {
    for (const botao of [0, 1]) {
      const e = criarFoco(t.length, 2);
      mover(e, 'baixo', t, 9, 2);
      for (let i = 0; i < 7; i++) mover(e, 'direita', t, 9, 2);
      const antes = [e.fileira, e.coluna];
      mover(e, 'cima', t, 9, 2);
      assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
      mover(e, 'esquerda', t, 9, 2);
      assert.equal(e.zona, 'menu');
      mover(e, 'direita', t, 9, 2);
      if (botao) mover(e, 'direita', t, 9, 2);
      mover(e, 'baixo', t, 9, 2);
      assert.equal(e.zona, 'grade');
      assert.deepEqual([e.fileira, e.coluna], antes);
    }
  }
});

test('Início: sem cartões, baixo mantém o foco nos botões', () => {
  for (const t of [[], [0, 0]]) {
    const e = criarFoco(t.length, 2);
    assert.equal(mover(e, 'baixo', t, 9, 2), false);
    assert.deepEqual([e.zona, e.botao], ['destaque', 0]);
  }
});

test('Play do controle: os dois códigos e nomes chegam ao app e estão no registro Tizen', () => {
  for (const [keyCode, key, tecla] of [[415, 'MediaPlay', 'tocar'], [10252, 'MediaPlayPause', 'tocarPausar']] as const) {
    assert.equal(teclaDe({ keyCode }), tecla);
    assert.equal(teclaDe({ key }), tecla);
    assert.ok(REGISTRAR.includes(key));
  }
});

test('rolagem: pivô a 30 % sem vão nas pontas', () => {
  // cartão 220 + vão 24, área visível 1728
  assert.equal(deslocX(0, 244, 20, 24, 1728), 0);
  assert.equal(deslocX(2, 244, 20, 24, 1728), 0);
  assert.equal(deslocX(5, 244, 20, 24, 1728), 5 * 244 - 0.3 * 1728);
  assert.equal(deslocX(19, 244, 20, 24, 1728), 20 * 244 - 24 - 1728);
  assert.equal(deslocX(3, 244, 4, 24, 1728), 0);
  assert.equal(deslocY(0, 420, 6, 1026), 0);
  assert.equal(deslocY(2, 420, 6, 1026), 840 - 0.3 * 1026);
  assert.equal(deslocY(5, 420, 6, 1026), 6 * 420 - 1026);
});

test('rolagem: janela = visíveis ±1', () => {
  assert.deepEqual(janela(0, 420, 6, 1026), [0, 3]);
  assert.deepEqual(janela(532, 420, 6, 1026), [0, 4]);
  assert.deepEqual(janela(1494, 420, 6, 1026), [2, 5]);
});

test('rolagem: janela de colunas com <img> = visíveis ±2, em blocos de 4', () => {
  // cartão 200 + vão 24, área visível 1608 (a do Início)
  assert.deepEqual(janelaX(0, 224, 20, 1608), [0, 11]);
  assert.deepEqual(janelaX(deslocX(10, 224, 20, 24, 1608), 224, 20, 1608), [4, 19]);
  assert.deepEqual(janelaX(deslocX(19, 224, 20, 24, 1608), 224, 20, 1608), [8, 19]);
  // um passo dentro do mesmo bloco não muda a janela (não redesenha)
  assert.deepEqual(janelaX(deslocX(6, 224, 20, 24, 1608), 224, 20, 1608), janelaX(deslocX(7, 224, 20, 24, 1608), 224, 20, 1608));
  assert.deepEqual(janelaX(0, 224, 3, 1608), [0, 2]);
});

test('voltar: pilha única, de cima para baixo', () => {
  const p = new PilhaVoltar();
  const ordem: string[] = [];
  p.empilhar(() => ordem.push('tela'));
  const tirar = p.empilhar(() => ordem.push('osd'));
  p.empilhar(() => ordem.push('painel'));
  assert.equal(p.voltar(), true);
  tirar();
  assert.equal(p.voltar(), true);
  assert.equal(p.voltar(), false);
  assert.deepEqual(ordem, ['painel', 'tela']);
});

test('teclas: Voltar da Samsung, coloridas e bancada', () => {
  assert.equal(teclaDe({ keyCode: 10009 }), 'voltar');
  assert.equal(teclaDe({ keyCode: 406 }), 'azul');
  assert.equal(teclaDe({ keyCode: 112, key: 'F1' }), 'vermelha');
  assert.equal(teclaDe({ keyCode: 65 }), null);
});

test('trilho da Base v2: anda depois da penúltima vaga e para no fim', () => {
  // cartão 384 + vão 40, área visível 1824: cabem 4
  assert.equal(deslocTrilho(0, 424, 20, 1824), 0);
  assert.equal(deslocTrilho(2, 424, 20, 1824), 0);
  assert.equal(deslocTrilho(3, 424, 20, 1824), 424);
  assert.equal(deslocTrilho(19, 424, 20, 1824), 16 * 424);
  assert.equal(deslocTrilho(5, 424, 3, 1824), 0);
});

test('acionar menu restaura conteúdo sem mutar estado nem perder memória', () => {
  for (const zona of ['grade', 'destaque'] as const) {
    const e = criarFoco(4, 3); e.zona = 'menu'; e.volta = zona; e.menu = 5; e.fileira = 2; e.coluna = 3;
    const antes = JSON.stringify(e), novo = acionarMenu(e);
    assert.equal(novo.zona, zona); assert.equal(novo.menu, 5); assert.equal(novo.fileira, 2); assert.equal(novo.coluna, 3);
    assert.equal(JSON.stringify(e), antes); assert.equal(acionarMenu(novo), novo);
  }
});
