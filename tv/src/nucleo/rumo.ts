/* Para que lado apertar a seta, dado o item em foco e o item clicado (ponteiro da LG). */
export type Caixa = { left: number; right: number; top: number; bottom: number };
export type Rumo = 'cima' | 'baixo' | 'esquerda' | 'direita';

// 0 = mesma linha (ou coluna): as caixas dividem pelo menos metade da menor
function lado(a0: number, a1: number, b0: number, b1: number): number {
  const comum = Math.min(a1, b1) - Math.max(a0, b0);
  return comum >= Math.min(a1 - a0, b1 - b0) / 2 ? 0 : (b0 + b1) - (a0 + a1);
}

/** Setas a tentar, na ordem: primeiro a linha, depois a coluna; entrando ou saindo do menu lateral, o contrário. */
export function rumos(a: Caixa, b: Caixa, ladoPrimeiro = false): Rumo[] {
  const x = lado(a.left, a.right, b.left, b.right), y = lado(a.top, a.bottom, b.top, b.bottom);
  const v: Rumo[] = y ? [y > 0 ? 'baixo' : 'cima'] : [], h: Rumo[] = x ? [x > 0 ? 'direita' : 'esquerda'] : [];
  return ladoPrimeiro ? [...h, ...v] : [...v, ...h];
}
