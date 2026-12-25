/** Ordem do site: Resume primeiro, depois NextUp, uma vez por série. */
export function juntarContinuar<T extends { Id: string; SeriesId?: string }>(resume: T[], next: T[]): T[] {
  const vistos = new Set<string>();
  return [...resume, ...next].filter(i => {
    const chave = i.SeriesId || i.Id;
    if (vistos.has(chave)) return false;
    vistos.add(chave); return true;
  });
}
/** Views de vídeo na ordem do usuário; coleção e tipos não audiovisuais ficam fora. */
export function filtrarBibliotecas<T extends { CollectionType?: string; MediaType?: string }>(views: T[]): T[] {
  return views.filter(b => b.CollectionType ? ['movies', 'tvshows', 'homevideos', 'mixed'].includes(b.CollectionType)
    : !b.MediaType || b.MediaType === 'Video');
}
export function montarFileiras<T, L extends { titulo: string; itens: T[] }>(listas: L[], temCapa: (i: T) => boolean) {
  return listas.map(l => ({ ...l, itens: l.itens.filter(temCapa).slice(0, 20) })).filter(l => l.itens.length);
}

/** A contagem é opcional: depois das novidades, espera por ela no máximo `ms`; se demorar ou falhar, o Início segue sem número. */
export async function comTotalOpcional<T>(lista: Promise<T[]>, contagem: Promise<number>, ms = 1500) {
  let total: number | undefined;
  const pronta = contagem.then(n => { total = n; }, () => {});
  const itens = await lista.catch(() => [] as T[]);
  if (total === undefined) {
    let timer: ReturnType<typeof setTimeout> | undefined;
    await Promise.race([pronta, new Promise<void>(r => { timer = setTimeout(r, ms); })]);
    clearTimeout(timer);
  }
  return { itens, total };
}
