/** Fisher–Yates; `sorte` só para o teste. Devolve uma cópia. */
export function embaralhar<T>(l: T[], sorte: () => number = Math.random): T[] {
  const a = l.slice();
  for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(sorte() * (i + 1)); const x = a[i]; a[i] = a[j]; a[j] = x; }
  return a;
}
