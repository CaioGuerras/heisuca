import { nomeIdioma, rotuloResolucao } from './midia.ts';
/* Navegação entre zonas fixas; cada temporada guarda sua coluna. */
export type ZonaTitulo = 'botoes' | 'temporadas' | 'episodios' | 'elenco' | 'similares';
export type Seta = 'cima' | 'baixo' | 'esquerda' | 'direita';
export interface FocoTitulo {
  zona: ZonaTitulo; botao: number; elenco: number; similar: number;
  temporada: number; episodio: number; memoria: number[]; retorno: ZonaTitulo;
}
export interface Tamanhos { botoes: number; temporadas: number; episodios: number; elenco?: number; similares?: number }
export function criarFocoTitulo(temporada = 0, episodio = 0): FocoTitulo {
  return { zona: 'botoes', botao: 0, elenco: 0, similar: 0, temporada, episodio, memoria: [], retorno: 'botoes' };
}
export function zonasTitulo(n: Tamanhos): ZonaTitulo[] {
  const z: ZonaTitulo[] = ['botoes'];
  if (n.temporadas > 1) z.push('temporadas');
  if (n.episodios) z.push('episodios');
  if (n.elenco) z.push('elenco');
  if (n.similares) z.push('similares');
  return z;
}
export type Mudou = 'nada' | 'foco' | 'temporada';
export function moverTitulo(e: FocoTitulo, s: Seta, n: Tamanhos): Mudou {
  const z = zonasTitulo(n);
  if (s === 'cima' || s === 'baixo') {
    const i = z.indexOf(e.zona), j = i + (s === 'baixo' ? 1 : -1);
    if (i < 0 || j < 0 || j >= z.length) return 'nada';
    const extra = (zona: ZonaTitulo) => zona === 'elenco' || zona === 'similares';
    if (!extra(e.zona) && extra(z[j])) e.retorno = e.zona;
    e.zona = extra(e.zona) && !extra(z[j]) && z.indexOf(e.retorno) >= 0 ? e.retorno : z[j];
    return 'foco';
  }
  const passo = s === 'direita' ? 1 : -1;
  if (e.zona === 'temporadas') {
    const t = e.temporada + passo;
    if (t < 0 || t >= n.temporadas) return 'nada';
    e.memoria[e.temporada] = e.episodio;
    e.temporada = t; e.episodio = e.memoria[t] ?? 0;
    return 'temporada';
  }
  const chave = e.zona === 'botoes' ? 'botao' : e.zona === 'episodios' ? 'episodio' : e.zona === 'elenco' ? 'elenco' : 'similar';
  const total = e.zona === 'botoes' ? n.botoes : e.zona === 'episodios' ? n.episodios : e.zona === 'elenco' ? n.elenco || 0 : n.similares || 0;
  const i = e[chave] + passo;
  if (i < 0 || i >= total) return 'nada';
  e[chave] = i;
  if (e.zona === 'episodios') e.memoria[e.temporada] = i;
  return 'foco';
}
export function ajustarEpisodios(e: FocoTitulo, total: number): void {
  e.episodio = Math.max(0, Math.min(e.episodio, total - 1));
  if (!total && e.zona === 'episodios') e.zona = 'botoes';
}

// ---- textos ----
export const TICKS = 10_000_000;

/** "1 h 52 min", "24 min" ou vazio. */
export function duracao(ticks?: number): string {
  const min = Math.floor((ticks || 0) / TICKS / 60);
  if (!min) return '';
  return min >= 60 ? `${Math.floor(min / 60)} h${min % 60 ? ` ${min % 60} min` : ''}` : `${min} min`;
}

/** "0:42:10" / "12:05" a partir de ticks. */
export function relogio(ticks: number): string {
  const t = Math.max(0, Math.floor(ticks / TICKS));
  const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60;
  return (h ? `${h}:${String(m).padStart(2, '0')}` : String(m)) + `:${String(s).padStart(2, '0')}`;
}

interface Ep { ParentIndexNumber?: number; IndexNumber?: number }
/** "T1:E3"; especial (temporada 0) vira "Especial 3". */
export const rotuloEp = (e: Ep) => e.ParentIndexNumber === 0
  ? `Especial ${e.IndexNumber ?? ''}`.trim()
  : `T${e.ParentIndexNumber ?? '?'}:E${e.IndexNumber ?? '?'}`;

/** O episódio aparece na linha reservada acima, nunca no botão. */
export function rotuloPrincipal(_ep: Ep | null, posicaoTicks: number, _serie: boolean): string {
  return posicaoTicks > 0 ? 'Continuar' : 'Assistir';
}

type EpOrdem = { ParentIndexNumber?: number | null; IndexNumber?: number | null };
const ordem = (e: EpOrdem) => (e.ParentIndexNumber ?? 0) * 100000 + (e.IndexNumber ?? 0);

/** Alvo do botão principal da série: o episódio pela metade vence o NextUp quando vem igual ou depois dele. */
export function escolherAlvo<T extends EpOrdem>(proximo: T | null, meio: T | null): T | null {
  if (!meio) return proximo;
  if (!proximo) return meio;
  return ordem(meio) >= ordem(proximo) ? meio : proximo;
}

/** Janela em blocos de dois cartões, com folga; até duas telas no DOM. */
export function janelaTitulo(desloc: number, passo: number, total: number, visivel: number): [number, number] {
  if (total <= 0) return [0, -1];
  const primeiro = Math.max(0, Math.floor(desloc / passo) - 1);
  const inicio = Math.floor(primeiro / 2) * 2;
  return [inicio, Math.min(total - 1, inicio + Math.ceil(visivel / passo) + 3)];
}

interface EpProgresso {
  Name?: string;
  RunTimeTicks?: number;
  UserData?: { PlaybackPositionTicks?: number; PlayedPercentage?: number; Played?: boolean };
}
/** Percentual também funciona quando o provedor só informa posição e duração. */
export function progressoEpisodio(ep: EpProgresso): number {
  if (ep.UserData?.Played) return 100;
  const p = ep.UserData?.PlayedPercentage ?? (ep.RunTimeTicks
    ? (ep.UserData?.PlaybackPositionTicks || 0) / ep.RunTimeTicks * 100 : 0);
  return Number.isFinite(p) ? Math.max(0, Math.min(100, p)) : 0;
}

/** Resumo público, sem nome/caminho de arquivo. */
export function resumoMidia(fluxos: { Type: string; Width?: number; Height?: number; Title?: string; DisplayTitle?: string; Codec?: string; AudioProfile?: string; Profile?: string; VideoRange?: string; VideoRangeType?: string; Language?: string; Channels?: number }[]): string {
  const v = fluxos.find(f => f.Type === 'Video');
  const codecs: Record<string, string> = { h264: 'H.264', hevc: 'H.265', h265: 'H.265', av1: 'AV1' };
  const audios = [...new Set(fluxos.filter(f => f.Type === 'Audio').map(f => [nomeIdioma(f.Language, f.Title || f.DisplayTitle), canais(f.Channels)].filter(Boolean).join(' ')))];
  return [rotuloResolucao(v?.Width, v?.Height), v?.Codec ? codecs[v.Codec.toLowerCase()] || v.Codec.toUpperCase() : '', v ? v.VideoRangeType || v.VideoRange || 'SDR' : '', audios.join(' / ')].filter(Boolean).join(' · ');
}
export function canais(n?: number): string { return n ? n === 6 ? '5.1' : n === 8 ? '7.1' : `${n}.0` : ''; }

/** Nome permanente do episódio; o zero dos especiais é significativo. */
export function nomeEpisodio(ep: { IndexNumber?: number; Name?: string }): string {
  return [ep.IndexNumber == null ? '' : String(ep.IndexNumber), ep.Name?.trim() || 'Episódio sem título'].filter(Boolean).join('. ');
}
/** Linha curta não enumera idiomas. */
export function linhaCurta(fluxos: Parameters<typeof resumoMidia>[0]): string {
  const v = fluxos.find(f => f.Type === 'Video');
  const audio = fluxos.filter(f => f.Type === 'Audio');
  const faixa = v?.VideoRangeType || v?.VideoRange || '';
  const n = Math.max(0, ...audio.map(f => f.Channels || 0));
  return [rotuloResolucao(v?.Width, v?.Height) === '4K' ? '4K' : '', /DOVI|Dolby/i.test(faixa) ? 'Dolby Vision' : /HDR|HLG/i.test(faixa) ? 'HDR' : '',
    audio.some(f => /Atmos/i.test([f.Title, f.DisplayTitle, f.AudioProfile, f.Profile].join(' '))) ? 'Atmos' : n >= 8 ? '7.1' : n >= 6 ? '5.1' : '',
    audio.some(f => /^(por|pt|pt-br|pob)$/i.test(f.Language || '')) ? 'Dublado' : '',
    fluxos.some(f => f.Type === 'Subtitle') ? 'Legendado' : ''].filter(Boolean).join(' · ');
}
