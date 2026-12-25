/* Foco semântico da TV (etapa 0; destaque na Base v2, 14/12). Sem Spotlight e sem busca geométrica: o foco é um estado
   (zona, fileira, coluna) que as setas mudam, e a tela só desenha o que o estado diz. Cada fileira lembra a última
   coluna. Zonas: 'destaque' (os botões do topo do Início: Assistir e Mais informações), 'grade' (as fileiras) e 'menu'
   (o lateral recolhido). Regras da seção 7 do DESIGN da Base v2: esquerda na 1ª coluna ou no 1º botão abre o menu no
   item ativo (Início = 0); esquerda dentro do menu não faz nada; direita fecha e volta aonde estava. `mover` muta o
   estado e não aloca: roda a cada tecla. */

export type Zona = 'menu' | 'grade' | 'destaque';
export type Seta = 'cima' | 'baixo' | 'esquerda' | 'direita';

export interface EstadoFoco {
  zona: Zona;
  fileira: number;
  coluna: number;
  menu: number;
  botao: number;        // botão do destaque em foco
  volta: Zona;          // de onde o menu foi aberto (direita volta para lá)
  memoria: number[];    // última coluna de cada fileira
}

/** `botoes` > 0: o Início tem destaque e o foco começa no 1º botão (Assistir). */
export function criarFoco(fileiras: number, botoes = 0): EstadoFoco {
  const memoria: number[] = [];
  for (let i = 0; i < fileiras; i++) memoria.push(0);
  const zona: Zona = botoes > 0 ? 'destaque' : 'grade';
  return { zona, fileira: 0, coluna: 0, menu: 0, botao: 0, volta: zona, memoria };
}

// próxima fileira com algum cartão naquela direção; -1 se não houver
function vizinha(tamanhos: readonly number[], de: number, passo: 1 | -1): number {
  for (let f = de + passo; f >= 0 && f < tamanhos.length; f += passo) if (tamanhos[f] > 0) return f;
  return -1;
}

function abrirMenu(e: EstadoFoco, itensMenu: number): boolean {
  if (itensMenu <= 0) return false;
  e.volta = e.zona; e.zona = 'menu'; e.menu = Math.min(2, itensMenu - 1);
  return true;
}

function irParaFileira(e: EstadoFoco, f: number, tamanhos: readonly number[]) {
  e.zona = 'grade';
  e.fileira = f;
  e.coluna = Math.min(e.memoria[f] ?? 0, tamanhos[f] - 1);
}

/** Aplica a seta. Devolve true quando o foco mudou (a tela só redesenha nesse caso). */
export function mover(e: EstadoFoco, s: Seta, tamanhos: readonly number[], itensMenu: number, botoes = 0): boolean {
  if (e.zona === 'menu') {
    if (s === 'cima' && e.menu > 0) { e.menu--; return true; }
    if (s === 'baixo' && e.menu < itensMenu - 1) { e.menu++; return true; }
    if (s === 'direita') {
      if (e.volta === 'destaque' && botoes > 0) { e.zona = 'destaque'; return true; }
      if (tamanhos.some(t => t > 0)) { e.zona = 'grade'; if (!(tamanhos[e.fileira] > 0)) irParaFileira(e, vizinha(tamanhos, -1, 1), tamanhos); return true; }
      if (botoes > 0) { e.zona = 'destaque'; return true; }
    }
    return false;
  }
  if (e.zona === 'destaque') {
    if (s === 'direita') { if (e.botao < botoes - 1) { e.botao++; return true; } return false; }
    if (s === 'esquerda') { if (e.botao > 0) { e.botao--; return true; } return abrirMenu(e, itensMenu); }
    if (s === 'baixo') {
      const f = vizinha(tamanhos, -1, 1);
      if (f < 0) return false;
      irParaFileira(e, f, tamanhos);
      return true;
    }
    return false;
  }
  const n = tamanhos[e.fileira] ?? 0;
  if (s === 'direita') {
    if (e.coluna < n - 1) { e.coluna++; e.memoria[e.fileira] = e.coluna; return true; }
    return false;
  }
  if (s === 'esquerda') {
    if (e.coluna > 0) { e.coluna--; e.memoria[e.fileira] = e.coluna; return true; }
    return abrirMenu(e, itensMenu);
  }
  const f = vizinha(tamanhos, e.fileira, s === 'baixo' ? 1 : -1);
  if (f < 0) {
    if (s === 'cima' && botoes > 0) { e.memoria[e.fileira] = e.coluna; e.zona = 'destaque'; e.botao = 0; return true; }
    return false;
  }
  e.memoria[e.fileira] = e.coluna;
  irParaFileira(e, f, tamanhos);
  return true;
}

/** Voltar no Início: o menu fecha; na grade vai ao 1º cartão da fileira, depois à 1ª fileira e depois ao destaque;
    no destaque vai ao 1º botão. Devolve false no começo de tudo (a tela pergunta se quer sair). */
export function voltarAoComeco(e: EstadoFoco, tamanhos: readonly number[], botoes = 0): boolean {
  if (e.zona === 'menu') { e.zona = e.volta === 'destaque' && botoes > 0 ? 'destaque' : 'grade'; return true; }
  if (e.zona === 'destaque') { if (e.botao > 0) { e.botao = 0; return true; } return false; }
  if (e.coluna > 0) { e.coluna = 0; e.memoria[e.fileira] = 0; return true; }
  const primeira = vizinha(tamanhos, -1, 1);
  if (primeira >= 0 && e.fileira !== primeira) { irParaFileira(e, primeira, tamanhos); return true; }
  if (botoes > 0) { e.zona = 'destaque'; e.botao = 0; return true; }
  return false;
}

/** Fecha o menu ao acionar uma tela, preservando toda a memória de conteúdo. Sem mutação. */
export function acionarMenu(e: EstadoFoco): EstadoFoco {
  return e.zona === 'menu' ? { ...e, zona: e.volta } : e;
}

/** O cartão final abre a biblioteca, sem fingir ser um título. */
export function alvoDoCartao<T>(fileira: { itens: T[]; bibliotecaId?: string }, coluna: number) {
  if (fileira.bibliotecaId && coluna === fileira.itens.length) return { tipo: 'ver-tudo' as const, chave: fileira.bibliotecaId };
  const item = fileira.itens[coluna];
  return item === undefined ? null : { tipo: 'item' as const, item };
}
