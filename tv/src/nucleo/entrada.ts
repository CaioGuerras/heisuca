import type { Tecla } from './teclas.ts';

/** Prazo absoluto desde o recebimento: atrasos no intervalo não acumulam segundos. */
export function textoPrazoQc(chegou: number, agora: number): string {
  const s = Math.max(0, Math.min(600, Math.ceil((chegou + 600000 - agora) / 1000)));
  return `Expira em ${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

// 0 servidor, 1 usuário, 2 senha, 3 entrar, 4 código, 5 Plex, 6 abrir formulário.
export function moverEntrada(n: number, t: Tecla, formulario: boolean): number {
  if (formulario) {
    if (t === 'cima') return Math.max(0, n - 1);
    if (t === 'baixo' || t === 'imeFeito') return Math.min(3, n + 1);
    return n;
  }
  if (n === 4 && t === 'baixo') return 6;
  if (n === 6 && (t === 'direita' || t === 'baixo')) return 5;
  if (n === 5 && t === 'esquerda') return 6;
  if ((n === 6 || n === 5) && t === 'cima') return 4;
  return n;
}
