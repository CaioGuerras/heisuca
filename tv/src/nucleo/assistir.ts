interface ItemAssistir { Id: string; Type: string; SeriesId?: string; ParentId?: string; IndexNumber?: number; UserData?: {Played?: boolean; PlaybackPositionTicks?: number} }
interface Consulta<T> { proximo(id: string): Promise<T | null>; temporadas(id: string): Promise<T[]>; episodios(serie: string, temporada: string): Promise<T[]> }
/** Play escolhe mídia; nunca manda Series/Season para o player. Mantém a posição salva do episódio. */
export async function alvoParaAssistir<T extends ItemAssistir>(it: T, api: Consulta<T>): Promise<T | null> {
  if (it.Type === 'Movie' || it.Type === 'Episode') return it;
  if (it.Type === 'Season') {
    const serie = it.SeriesId || it.ParentId;
    if (!serie) return null;
    const eps = (await api.episodios(serie,it.Id)).slice().sort((a,b) => (a.IndexNumber ?? 0)-(b.IndexNumber ?? 0));
    return eps.find(e => !e.UserData?.Played) || null;
  }
  if (it.Type !== 'Series') return null;
  const prox = await api.proximo(it.Id);
  if (prox) return prox;
  const temps = (await api.temporadas(it.Id)).slice().sort((a,b) => (a.IndexNumber ?? 0)-(b.IndexNumber ?? 0));
  const primeira = temps.find(t => (t.IndexNumber ?? 0) > 0) || temps[0];
  if (!primeira) return null;
  const eps = (await api.episodios(it.Id,primeira.Id)).slice().sort((a,b) => (a.IndexNumber ?? 0)-(b.IndexNumber ?? 0));
  return eps[0] || null;
}
