// Versões de um mesmo filme (ex.: "4K HEVC 29,8 GB" e "720p H.264 4,9 GB"): qual tocar e como mostrar.
// Módulo puro: os adaptadores montam as versões; o navegador informa o que decodifica (perfil.ts, capacidadesVideo).
import type { Fluxo } from './tipos.ts';

export type Versao = {
  id: string; nome?: string; largura: number; altura: number; codec: string;
  /** VideoRangeType do Jellyfin (SDR, HDR10, HDR10Plus, HLG, DOVI, DOVIWithHDR10…) ou o equivalente montado no Plex. */
  faixa: string; tamanho?: number; bitrate?: number; container?: string;
  /** O servidor entrega o vídeo sem converter (direto ou remontado em HLS) quando o navegador decodifica o codec. */
  copiavel: boolean;
  fluxos: Fluxo[];
};
/** Altura máxima decodificada por codec (0 = não toca) e suporte a 10 bits/HDR e Dolby Vision. */
export type Capacidades = { h264: number; hevc: number; av1: number; vp9: number; hdr10: boolean; dv: boolean };

const CODEC: Record<string, string> = { h264: 'h264', avc: 'h264', avc1: 'h264', hevc: 'hevc', h265: 'hevc', hvc1: 'hevc',
  hev1: 'hevc', av1: 'av1', vp9: 'vp9' };
export const codecNormal = (c?: string) => CODEC[(c || '').toLowerCase()] || (c || '').toLowerCase();

const dolby = (faixa: string) => /^dovi|dolby\s*vision/i.test(faixa);
const hdr = (faixa: string) => /hdr|hlg|pq|^dovi|dolby\s*vision/i.test(faixa) && !/^dovi.*sdr$/i.test(faixa);

/** Toca sem converter o vídeo: codec copiado pelo servidor e decodificado pelo navegador nessa altura e faixa. */
export function tocaSemConverter(v: Versao, caps: Capacidades): boolean {
  if (!v.copiavel) return false;
  const codec = codecNormal(v.codec);
  const teto = (caps as Record<string, number | boolean>)[codec];
  if (typeof teto !== 'number' || teto <= 0) return false;
  // 4K recortado (3840×1608) conta como 4K: compara pela largura também
  const altura = Math.max(v.altura, v.largura >= 3800 ? 2160 : v.largura >= 1900 ? 1080 : 0);
  if (altura > teto + 8) return false;
  // Dolby Vision sem camada compatível (perfil 5) mostra cores erradas sem decodificador DV
  if (/^dovi$/i.test(v.faixa) || /^dolby\s*vision$/i.test(v.faixa)) return caps.dv;
  if (hdr(v.faixa)) return caps.hdr10;
  return true;
}

const altura = (v: Versao) => Math.max(v.altura, v.largura >= 3800 ? 2160 : v.largura >= 2500 ? 1440 : v.largura >= 1900 ? 1080 : v.largura >= 1260 ? 720 : 0);
const melhor = (a: Versao, b: Versao) => altura(b) - altura(a) || (b.bitrate || 0) - (a.bitrate || 0) || (b.tamanho || 0) - (a.tamanho || 0);

/** Melhor versão que toca sem conversão (maior resolução, depois maior bitrate); senão a melhor H.264; senão a primeira. */
export function escolherVersao(versoes: Versao[], caps: Capacidades): Versao | undefined {
  if (versoes.length < 2) return versoes[0];
  const tocam = versoes.filter(v => tocaSemConverter(v, caps)).sort(melhor);
  if (tocam.length) return tocam[0];
  const h264 = versoes.filter(v => codecNormal(v.codec) === 'h264').sort(melhor);
  return h264[0] || versoes[0];
}

const NOME_CODEC: Record<string, string> = { h264: 'H.264', hevc: 'HEVC', av1: 'AV1', vp9: 'VP9', mpeg2video: 'MPEG-2',
  mpeg4: 'MPEG-4', vc1: 'VC-1' };
export function resolucao(v: Pick<Versao, 'largura' | 'altura'>): string {
  const w = v.largura || 0, h = v.altura || 0;
  return w >= 3800 || h >= 2100 ? '4K' : w >= 2500 || h >= 1400 ? '1440p' : w >= 1900 || h >= 1060 ? '1080p'
    : w >= 1260 || h >= 700 ? '720p' : h ? `${h}p` : '';
}
export const nomeFaixa = (faixa: string) => dolby(faixa) && !/sdr$/i.test(faixa) ? 'Dolby Vision' : hdr(faixa) ? 'HDR' : '';
export function tamanho(bytes?: number): string {
  if (!bytes || bytes <= 0) return '';
  const gb = bytes / 1e9;
  return gb >= 1 ? `${gb.toFixed(1).replace('.', ',')} GB` : `${Math.max(1, Math.round(bytes / 1e6))} MB`;
}

/** Nome do codec para gente: "H.264", "HEVC", "AV1". */
export const nomeCodec = (c?: string) => { const codec = codecNormal(c); return NOME_CODEC[codec] || codec.toUpperCase(); };

/** "4K HDR · HEVC · 29,8 GB", "720p · H.264 · 4,9 GB" */
export function rotuloVersao(v: Versao): string {
  return [[resolucao(v), nomeFaixa(v.faixa)].filter(Boolean).join(' '), nomeCodec(v.codec), tamanho(v.tamanho)]
    .filter(Boolean).join(' · ');
}

/** Selo em palavra: "4K", "Full HD" ou "HD", e "HDR"/"Dolby Vision" quando houver. */
export function seloQualidade(v: Pick<Versao, 'largura' | 'altura' | 'faixa'>): string[] {
  const w = v.largura || 0, h = v.altura || 0;
  const res = w >= 3800 || h >= 2100 ? '4K' : w >= 1900 || h >= 1060 ? 'Full HD' : w >= 1260 || h >= 700 ? 'HD' : '';   // mesma régua de resolucao()
  return [res, nomeFaixa(v.faixa)].filter(Boolean);
}

/** Selos curtos da versão para a escolha (como o selo do app Android): ["4K", "HDR"], ["Full HD"]; abaixo de HD, "480p". */
export function selosVersao(v: Pick<Versao, 'largura' | 'altura' | 'faixa'>): string[] {
  const s = seloQualidade(v);
  if (s.length && s[0] !== nomeFaixa(v.faixa)) return s;
  return [resolucao(v), ...s].filter(Boolean);
}

/** Texto miúdo da versão: o tamanho; o codec entra só quando outra versão tem os mesmos selos (Full HD H.264 × HEVC). */
export function detalheVersao(v: Versao, todas: Versao[] = []): string {
  const chave = (x: Versao) => selosVersao(x).join(' ');
  const empata = todas.some(x => x !== v && x.id !== v.id && chave(x) === chave(v));
  return [empata ? nomeCodec(v.codec) : '', tamanho(v.tamanho)].filter(Boolean).join(' · ');
}

/** Faixa do fluxo de vídeo, com o mesmo critério do Jellyfin (VideoRangeType; VideoRange de reserva). */
export const faixaDoFluxo = (f?: Fluxo) => [f?.VideoRangeType, f?.VideoRange].find(x => x && x !== 'Unknown') || 'SDR';

// ---- escolha manual por título (vale só para aquele título, neste aparelho) ----
const CHAVE = 'hs-versoes';
export const EVENTO_VERSAO = 'hs-versao';
let emMemoria: Record<string, string> | null = null;   // localStorage bloqueado ou cheio: a escolha vale até fechar a aba
function mapa(): Record<string, string> {
  if (emMemoria) return { ...emMemoria };
  try { const m = JSON.parse(localStorage.getItem(CHAVE) || '{}'); return m && typeof m === 'object' ? m : {}; }
  catch { return {}; }
}
/** Escolha manual guardada. Com `versoes`, só vale se a versão ainda existe (arquivo trocado no servidor volta à automática). */
export function versaoManual(itemId: string, versoes?: Versao[]): string | undefined {
  const m = mapa()[itemId] || undefined;
  return m && (!versoes || versoes.some(v => v.id === m)) ? m : undefined;
}
/** Guarda a escolha (id da versão); `undefined` volta para "Automática". Avisa a página e o player abertos. */
export function guardarVersao(itemId: string, versaoId: string | undefined) {
  const m = mapa();
  delete m[itemId];
  if (versaoId) m[itemId] = versaoId;
  const chaves = Object.keys(m);
  for (const k of chaves.slice(0, Math.max(0, chaves.length - 300))) delete m[k]; // as mais antigas saem primeiro
  try { localStorage.setItem(CHAVE, JSON.stringify(m)); } catch { emMemoria = m; }
  try { dispatchEvent(new CustomEvent(EVENTO_VERSAO, { detail: { itemId, versaoId } })); } catch { /* fora do navegador */ }
}

/** A que vai tocar: a manual (se ainda existe) ou a automática. */
export function versaoDaVez(itemId: string, versoes: Versao[] | undefined, caps: Capacidades): Versao | undefined {
  if (!versoes?.length) return undefined;
  const manual = versaoManual(itemId);
  return (manual && versoes.find(v => v.id === manual)) || escolherVersao(versoes, caps);
}
