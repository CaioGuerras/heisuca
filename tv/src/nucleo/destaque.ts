/* Textos do destaque e dos cartões da Início da Base v2 (DESIGN, seção 8). Funções puras, sem DOM: a tela só põe o
   resultado no lugar. */
// só os campos usados (o Item do site cabe aqui): sem import, roda em node --test
export interface Item {
  Name?: string; Type?: string; SeriesName?: string; ProductionYear?: number; RunTimeTicks?: number;
  OfficialRating?: string; IndexNumber?: number; ParentIndexNumber?: number;
  Genres?: string[]; CommunityRating?: number;
  UserData?: { PlayedPercentage?: number; Played?: boolean; PlaybackPositionTicks?: number };
}

export const classificacao = (valor = ''): string => valor.trim().replace(/^[A-Z]{2,3}-/i, '');

/** Duração legível, compartilhada pelo destaque e pela retomada. */
export function duracao(ticks?: number): string {
  const min = Math.round((ticks || 0) / 600_000_000);
  if (min < 1) return '';
  return min >= 60 ? `${Math.floor(min / 60)} h${min % 60 ? ` ${min % 60} min` : ''}` : `${min} min`;
}

/** "T1 · E9" (sem a parte que faltar). */
export function codigoEpisodio(i: Item): string {
  const t = i.ParentIndexNumber != null ? `T${i.ParentIndexNumber}` : '';
  const e = i.IndexNumber != null ? `E${i.IndexNumber}` : '';
  return t && e ? `${t} · ${e}` : t || e;
}

/** Nome grande do destaque (quando não há logo): a série no episódio. */
export const nomeDestaque = (i: Item): string => (i.Type === 'Episode' && i.SeriesName) || i.Name || '';

/** Linha de meta do destaque: classificação à parte (vai na caixinha) e o resto unido por " · ".
    Filme: "Filme · 2020 · 1 h 40"; episódio: "T1 · E9 · Nome do episódio · 24 min". */
export function metaDestaque(i: Item): { classificacao: string; texto: string } {
  const partes = [i.ProductionYear ? String(i.ProductionYear) : '', i.Type !== 'Series' ? duracao(i.RunTimeTicks) : ''];
  const selo = classificacao(i.OfficialRating);
  if (selo) partes.push(selo);
  partes.push((i.Genres || []).slice(0, 2).join(', '));
  return { classificacao: selo, texto: partes.filter(Boolean).join(' · ') };
}

/** Legenda do cartão: o nome; no episódio, a série e o código. */
export function legendaCartao(i: Item): string {
  if (i.Type !== 'Episode') return i.Name || '';
  const c = codigoEpisodio(i).replace(' · ', '');
  return [i.SeriesName || i.Name || '', c].filter(Boolean).join(' · ');
}

/** Progresso finito, de 0 a 1; a barra permanece completa nos títulos já vistos. */
export function progresso(i: Item): number {
  const p = i.UserData?.PlayedPercentage ?? (i.RunTimeTicks ? (i.UserData?.PlaybackPositionTicks || 0) / i.RunTimeTicks * 100 : 0);
  if (!Number.isFinite(p) || !p || p <= 0) return 0;
  return Math.min(100, Math.round(p)) / 100;
}

/** Contexto da retomada, só no cartão focado. */
export function contextoContinuar(i: Item): string {
  const pos = i.UserData?.PlaybackPositionTicks || 0;
  if (!pos || !i.RunTimeTicks || i.UserData?.Played) return '';
  const resto = Math.max(0, Math.ceil((i.RunTimeTicks - pos) / 600_000_000));
  const ep = i.Type === 'Episode' ? codigoEpisodio(i).replace(' · ', ':') : '';
  return [ep, `Restam ${duracao(resto * 600_000_000) || 'menos de 1 min'}`].filter(Boolean).join(' · ');
}
