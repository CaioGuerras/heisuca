/* Parte pura da reprodução no Plex (0.4.2), sem a camada do site: o que decide direto × HLS, os parâmetros do HLS e a
   leitura da decisão do PMS. Fica aqui para os testes (node) alcançarem; a rede mora em reproducao-plex.ts. */
import { audioDireto, perfilTv } from './player.ts';

export type QueryPlex = Record<string, string | number | boolean | undefined>;

export interface StreamPlex {
  id: number; streamType: number; codec?: string; key?: string; default?: boolean; selected?: boolean; index?: number;
  DOVIPresent?: boolean; DOVIBLCompatID?: number; DOVIProfile?: number;
}
export interface PartePlex { id: number | string; key?: string; container?: string; duration?: number; Stream?: StreamPlex[] }
export interface MediaPlex { id?: number | string; container?: string; duration?: number; videoCodec?: string; audioCodec?: string; Part?: PartePlex[] }
export interface MetadadoPlex { ratingKey?: string | number; duration?: number; Media?: MediaPlex[] }

/** O que só o Plex usa depois do plano: a parte (para escolher faixa) e as faixas cruas (key das legendas externas). */
export interface ExtraPlex { parte: string; ratingKey: string; faixas: StreamPlex[] }

const perfilHls = (videos: string) => 'add-transcode-target(type=videoProfile&context=streaming&protocol=hls&container=mpegts'
  + `&videoCodec=${videos}&audioCodec=aac,ac3,eac3,mp3)`;
export const SEM_PLAY = 'Este servidor Plex não liberou a reprodução deste vídeo na TV.';

/** Faixa marcada na parte (a conta lembra a última escolha); sem marca, a padrão do arquivo. */
export const padraoPlex = (faixas: StreamPlex[], tipo: number): number | undefined =>
  faixas.find(f => f.streamType === tipo && f.selected)?.id
  ?? faixas.find(f => f.streamType === tipo && f.selected === undefined && f.default)?.id;

/** Dolby Vision sem camada base compatível (perfil 5): a QN85B não decodifica nem direto nem copiado no HLS. */
export const dvSemCompat = (faixas: StreamPlex[]): boolean =>
  faixas.some(f => f.streamType === 1 && !!f.DOVIPresent && ![1, 2, 4].includes(f.DOVIBLCompatID ?? 0));

const lista = (v?: unknown) => String(v || '').toLowerCase().split(',').map(x => x.trim()).filter(Boolean);

/** A TV abre o arquivo sem o servidor? Recipiente, vídeo e o áudio que vai tocar no DirectPlay do perfil; Dolby Vision
 *  sem camada compatível (perfil 5) não, a QN85B não decodifica. */
export function cabeDireto(m: MetadadoPlex, audio?: number): boolean {
  const media = m.Media?.[0], part = media?.Part?.[0];
  if (!media || !part?.key) return false;
  const faixas = part.Stream || [];
  const v = faixas.find(f => f.streamType === 1);
  const a = faixas.find(f => f.streamType === 2 && f.id === audio) ?? faixas.find(f => f.streamType === 2 && f.id === padraoPlex(faixas, 2))
    ?? faixas.find(f => f.streamType === 2);
  const recipiente = (part.container || media.container || '').toLowerCase();
  const video = (v?.codec || media.videoCodec || '').toLowerCase();
  const codecAudio = (a?.codec || (a ? '' : media.audioCodec) || '').toLowerCase();
  if (dvSemCompat(faixas)) return false;
  const perfis = (perfilTv().DirectPlayProfiles as { Type: string; Container?: string; VideoCodec?: string }[]).filter(p => p.Type === 'Video');
  const conteiner = recipiente === 'matroska' ? 'mkv' : recipiente;
  return !!video && perfis.some(p => lista(p.Container).includes(conteiner) && lista(p.VideoCodec).includes(video))
    && (!codecAudio || audioDireto(codecAudio));
}

/** Parâmetros do HLS. `converter` (Dolby Vision perfil 5): proíbe copiar o vídeo e pede só H.264, para o PMS converter. */
export function parametrosHls(ratingKey: string, sessao: string, gravar?: number, converter = false): QueryPlex {
  return { path: '/library/metadata/' + ratingKey, mediaIndex: 0, partIndex: 0, protocol: 'hls', fastSeek: 1,
    directPlay: 0, directStream: converter ? 0 : 1, directStreamAudio: 1, subtitles: gravar !== undefined ? 'burn' : 'none',
    session: sessao, 'X-Plex-Session-Identifier': sessao,
    'X-Plex-Client-Profile-Extra': perfilHls(converter ? 'h264' : 'h264,hevc') };
}

export type Decisao = { MediaContainer?: { generalDecisionCode?: number;
  Metadata?: { Media?: { Part?: { Stream?: { streamType?: number; decision?: string }[] }[] }[] }[] } };

/** Lê a decisão do PMS: código ≥ 2000 = não toca; vídeo copiado = remonta (DirectStream), senão converte. */
export function lerDecisao(d: Decisao, grava: boolean): 'DirectStream' | 'Transcode' {
  const c = d.MediaContainer, codigo = c?.generalDecisionCode ?? 0;
  if (codigo >= 2000) throw new Error(SEM_PLAY);
  const v = c?.Metadata?.[0]?.Media?.[0]?.Part?.[0]?.Stream?.find(f => f.streamType === 1);
  return v?.decision === 'copy' && !grava ? 'DirectStream' : 'Transcode';
}


/** Legendas que o PMS já extraiu, em memória (só enquanto o app está aberto): voltar a uma legenda é na hora,
 *  sem esperar a extração de novo (30 a 70 s no servidor de amigo, 13/12). Guarda as últimas `max`, porque cada uma é
 *  o texto inteiro. Também lembra o servidor que devolveu ASS vazio: dali em diante vai direto ao texto. */
export class GuardaLegendas {
  private textos = new Map<string, string>();
  private semAss = new Set<string>();
  private max: number;
  constructor(max = 8) { this.max = max; }
  chave(servidor: string, item: string, faixa: number, formato: string): string {
    return [servidor, item, faixa, formato].join('|');
  }
  pegar(k: string): string | undefined {
    const t = this.textos.get(k);
    if (t !== undefined) { this.textos.delete(k); this.textos.set(k, t); }   // a mais usada vai para o fim
    return t;
  }
  guardar(k: string, t: string): void {
    if (!String(t).trim()) return;   // vazio não se guarda: a próxima tentativa pergunta de novo
    this.textos.delete(k); this.textos.set(k, t);
    while (this.textos.size > this.max) this.textos.delete(this.textos.keys().next().value as string);
  }
  marcarAssVazio(servidor: string): void { this.semAss.add(servidor); }
  assVazio(servidor: string): boolean { return this.semAss.has(servidor); }
}
