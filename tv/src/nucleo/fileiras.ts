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
export function montarFileiras<T>(listas: { titulo: string; itens: T[] }[], temCapa: (i: T) => boolean) {
  return listas.map(l => ({ titulo: l.titulo, itens: l.itens.filter(temCapa).slice(0, 20) })).filter(l => l.itens.length);
}
