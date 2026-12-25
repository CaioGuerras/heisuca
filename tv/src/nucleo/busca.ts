/* Busca da TV (etapa 2): teclado na tela e grade de resultados, sem DOM (roda em node --test).
   O controle não tem letras: o teclado é uma grade de 7 colunas; teclas largas (Apagar, Limpar, Espaço) ocupam mais
   de uma coluna. Subir e descer guardam a coluna "lembrada" (x), então passar pelo Espaço não joga o foco para a
   esquerda. À direita da última tecla ficam os resultados (grade de COLS_RES); a coluna 0 deles devolve ao teclado. */
import type { Seta } from './foco.ts';

export interface TeclaTela { v: string; rotulo: string; x: number; l: number } // x = coluna inicial, l = largura
export const COLS_TECLADO = 7;
export const COLS_RES = 4;
export const MAX_TEXTO = 40;
export const MIN_BUSCA = 2;

const linha = (s: string): TeclaTela[] => s.split('').map((c, i) => ({ v: c, rotulo: c, x: i, l: 1 }));
export const TECLADO: readonly TeclaTela[][] = [
  linha('abcdefg'), linha('hijklmn'), linha('opqrstu'), linha("vwxyz-'"), linha('1234567'),
  [...linha('890'), { v: 'apagar', rotulo: 'Apagar', x: 3, l: 2 }, { v: 'limpar', rotulo: 'Limpar', x: 5, l: 2 }],
  [{ v: ' ', rotulo: 'Espaço', x: 0, l: 7 }],
];

export type ZonaBusca = 'teclado' | 'resultados';
export interface FocoBusca { zona: ZonaBusca; linha: number; x: number; res: number; texto: string }

export const criarFocoBusca = (): FocoBusca => ({ zona: 'teclado', linha: 0, x: 0, res: 0, texto: '' });

/** Índice da tecla da linha que cobre a coluna x (a última, se x passar do fim). */
export function teclaEm(l: number, x: number): number {
  const t = TECLADO[l];
  for (let i = 0; i < t.length; i++) if (x < t[i].x + t[i].l) return i;
  return t.length - 1;
}
export const teclaFocada = (e: FocoBusca): TeclaTela => TECLADO[e.linha][teclaEm(e.linha, e.x)];

/** Aplica a seta. `total` = resultados na tela. Devolve true quando o foco mudou. */
export function moverBusca(e: FocoBusca, s: Seta, total: number): boolean {
  if (e.zona === 'teclado') {
    const t = TECLADO[e.linha], i = teclaEm(e.linha, e.x);
    if (s === 'esquerda') { if (i === 0) return false; e.x = t[i - 1].x; return true; }
    if (s === 'direita') {
      if (i < t.length - 1) { e.x = t[i + 1].x; return true; }
      if (total <= 0) return false;
      e.zona = 'resultados'; e.res = Math.min(e.res, total - 1); return true;
    }
    const l = e.linha + (s === 'baixo' ? 1 : -1);
    if (l < 0 || l >= TECLADO.length) return false;
    e.linha = l; return true;
  }
  if (total <= 0) { e.zona = 'teclado'; return true; }
  const c = e.res % COLS_RES;
  if (s === 'esquerda') { if (c === 0) { e.zona = 'teclado'; return true; } e.res--; return true; }
  if (s === 'direita') { if (c < COLS_RES - 1 && e.res + 1 < total) { e.res++; return true; } return false; }
  if (s === 'cima') { if (e.res < COLS_RES) return false; e.res -= COLS_RES; return true; }
  if (e.res + COLS_RES < total) { e.res += COLS_RES; return true; }
  const ultimaLinha = Math.floor((total - 1) / COLS_RES);
  if (Math.floor(e.res / COLS_RES) < ultimaLinha) { e.res = total - 1; return true; } // linha de baixo mais curta
  return false;
}

/** Tecla do teclado aplicada ao texto: sem espaço no começo nem dois seguidos, até MAX_TEXTO. */
export function digitar(texto: string, v: string): string {
  if (v === 'apagar') return texto.slice(0, -1);
  if (v === 'limpar') return '';
  if (v === ' ' && (!texto || texto[texto.length - 1] === ' ')) return texto;
  return texto.length >= MAX_TEXTO ? texto : texto + v;
}

/** Termo que vai ao servidor; vazio quando ainda é curto demais para buscar. */
export function termoBusca(texto: string): string {
  const t = texto.trim();
  return t.length >= MIN_BUSCA ? t : '';
}
