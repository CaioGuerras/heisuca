/* Espera com prazo: a legenda do anime aparece com as fontes que chegaram a tempo e recebe as outras depois. Antes ela
   esperava todas (16/12, TV real: 6 a 7 s por causa de uma fonte de 23 MB). */

export interface DentroDoPrazo<T> { prontas: T[]; faltam: number; resto: Promise<T[]> }

/** Separa o que chegou em até `ms` do que ainda vem. Volta antes do prazo se tudo chegou. `null` e erro ficam de fora. */
export async function dentroDoPrazo<T>(pedidos: readonly Promise<T | null>[], ms: number): Promise<DentroDoPrazo<T>> {
  const chegou: (T | null | undefined)[] = pedidos.map(() => undefined);   // undefined = ainda vem; a ordem é a dos pedidos
  const todos = Promise.all(pedidos.map((p, i) => p.then(v => { chegou[i] = v; }, () => { chegou[i] = null; })));
  let relogio: ReturnType<typeof setTimeout> | undefined;
  await Promise.race([todos, new Promise<void>(r => { relogio = setTimeout(r, ms); })]);
  clearTimeout(relogio);
  const noPrazo = chegou.slice();
  const boas = (l: readonly (T | null | undefined)[]) => l.filter((v): v is T => v !== null && v !== undefined);
  return {
    prontas: boas(noPrazo),
    faltam: noPrazo.filter(v => v === undefined).length,
    resto: todos.then(() => boas(chegou.filter((_, i) => noPrazo[i] === undefined))),
  };
}
