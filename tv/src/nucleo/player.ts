/* Lógica do player da etapa 3, sem DOM (roda em node --test): perfil do AVPlay para o PlaybackInfo, endereço do vídeo,
   faixas de áudio e legenda do painel, escolha inicial, WebVTT, foco do painel e o ritmo do relato ao Jellyfin.
   Os tipos aqui são o mínimo que o player usa do Fluxo do servidor. */

import { LG } from './lg.ts';

export interface FluxoMin {
  Index: number; Type: string; Codec?: string; Language?: string; DisplayTitle?: string; Title?: string;
  IsDefault?: boolean; IsForced?: boolean; IsExternal?: boolean; IsTextSubtitleStream?: boolean;
  BitDepth?: number; Profile?: string;
}
export interface Rotulo { nome: string; detalhe: string }
export type Rotular = (f: FluxoMin) => Rotulo;

/* ---------- perfil do aparelho (AVPlay da QN85B, Tizen 6.5) ----------
   Honesto: sem DTS, TrueHD e Dolby Vision perfil 5 (a Samsung de 2022 não decodifica). Quando o arquivo tem um desses, o
   servidor converte; o MKV vai direto (o AVPlay abre MKV, ao contrário do <video>). Toda legenda é nossa: texto e ASS
   saem por fora (o servidor só extrai), imagem (PGS, VobSub) o servidor grava no vídeo. */
// LG: só o que a página oficial de formatos da webOS lista (FLAC e Vorbis não aparecem lá: o servidor converte)
const AUDIO_DIRETO = LG ? ['aac', 'mp3', 'ac3', 'eac3', 'opus', 'pcm_s16le', 'pcm_s24le']
  : ['aac', 'mp3', 'ac3', 'eac3', 'opus', 'flac', 'vorbis', 'mp2', 'pcm_s16le', 'pcm_s24le'];
/** Áudio que o AVPlay toca sem o servidor (DTS e TrueHD não: o servidor converte só o áudio). */
export const audioDireto = (codec?: string): boolean => AUDIO_DIRETO.includes((codec || '').toLowerCase());

export function perfilTv(): Record<string, unknown> {
  const video = 'h264,hevc,vp9,av1,mpeg2video,mpeg4';
  const audio = AUDIO_DIRETO.join(',');
  return {
    Name: 'Heisuca TV',
    MaxStreamingBitrate: 140_000_000,
    MaxStaticBitrate: 140_000_000,
    MusicStreamingTranscodingBitrate: 384_000,
    DirectPlayProfiles: [
      { Type: 'Video', Container: 'mkv,mp4,m4v,mov,webm,ts,m2ts,mpegts,avi', VideoCodec: video, AudioCodec: audio },
      { Type: 'Audio', Container: 'mp3,aac,m4a,flac,ogg,opus,webm' },
    ],
    TranscodingProfiles: [
      { Type: 'Video', Container: 'ts', Protocol: 'hls', Context: 'Streaming', VideoCodec: 'h264,hevc',
        AudioCodec: 'aac,ac3,eac3', MaxAudioChannels: '6', MinSegments: 1, BreakOnNonKeyFrames: false },
      { Type: 'Audio', Container: 'aac', Protocol: 'hls', Context: 'Streaming', AudioCodec: 'aac', MaxAudioChannels: '2' },
    ],
    ContainerProfiles: [],
    CodecProfiles: [
      { Type: 'Video', Codec: 'hevc', Conditions: [
        { Condition: 'EqualsAny', Property: 'VideoRangeType', Value: 'SDR|HDR10|HDR10Plus|HLG|DOVIWithHDR10|DOVIWithHLG|DOVIWithSDR', IsRequired: false },
      ] },
      // H.264 só de 8 bits: o High 10 (anime antigo, Goblin Slayer: Goblin's Crown, 14/12) a QN85B não decodifica
      { Type: 'Video', Codec: 'h264', Conditions: [
        { Condition: 'LessThanEqual', Property: 'VideoBitDepth', Value: '8', IsRequired: false },
      ] },
    ],
    SubtitleProfiles: [
      { Format: 'ass', Method: 'External' }, { Format: 'ssa', Method: 'External' },
      { Format: 'vtt', Method: 'External' }, { Format: 'srt', Method: 'External' }, { Format: 'subrip', Method: 'External' },
      { Format: 'pgssub', Method: 'Encode' }, { Format: 'dvdsub', Method: 'Encode' }, { Format: 'dvbsub', Method: 'Encode' },
    ],
  };
}

/** Vídeo que o decodificador da QN85B não abre: H.264 de 10 bits (High 10) ou 4:2:2/4:4:4. Direto ou remontado dá
 *  CONNECTION_FAILED / NOT_SUPPORTED_FORMAT; só toca se o servidor converter o vídeo (hoje a política dos usuários
 *  não deixa: o HLS copia o vídeo). Devolve o nome para a mensagem de erro, ou '' quando a TV decodifica. */
export function videoSemDecodificador(fluxos: FluxoMin[]): string {
  const v = fluxos.find(f => f.Type === 'Video' && !f.IsExternal);
  if (!v || (v.Codec || '').toLowerCase() !== 'h264') return '';
  if ((v.BitDepth || 8) > 8 || /high ?10|high ?4:?[24]:?[24]/i.test(v.Profile || '')) return 'H.264 de 10 bits';
  return '';
}

/** Extensão do arquivo para o endereço do AVPlay (ele reconhece o recipiente pela extensão; a 0.0.3 abriu stream.mkv). */
export function extensao(container?: string): string {
  const l = (container || '').toLowerCase().split(',').map(x => x.trim()).filter(Boolean);
  if (l.includes('mkv') || l.includes('matroska')) return 'mkv';
  if (l.includes('mp4') || l.includes('mov') || l.includes('m4v')) return 'mp4';
  if (l.includes('webm')) return 'webm';
  if (l.includes('mpegts') || l.includes('ts')) return 'ts';
  if (l.includes('m2ts')) return 'm2ts';
  if (l.includes('avi')) return 'avi';
  return l[0] || 'mkv';
}

/* ---------- faixas ---------- */

export type TipoLegenda = 'ass' | 'texto' | 'imagem';
export interface OpcaoAudio extends Rotulo { chave: string; jf: number; av: number }
export interface OpcaoLegenda extends Rotulo { chave: string; jf: number; tipo: TipoLegenda | 'nenhuma' }

export const DESLIGADA: OpcaoLegenda = { chave: 'leg:-1', jf: -1, tipo: 'nenhuma', nome: 'Desligada', detalhe: '' };

/** Ordena a apresentação sem renumerar os índices do provedor nem do AVPlay. */
export function apresentarFaixas<T extends { jf: number; nome: string; detalhe: string }>(lista: T[]): T[] {
  const ordenadas = lista.map((o, i) => ({ o, i })).sort((a, b) => {
    const peso = (x: T) => x.jf === -1 ? -1 : x.nome.startsWith('Português') ? 0 : 1;
    return peso(a.o) - peso(b.o) || a.i - b.i;
  }).map(x => ({ ...x.o }));
  const repetidos = ordenadas.map(o => ordenadas.filter(x => x.nome === o.nome && x.detalhe === o.detalhe).length > 1);
  for (let i = 0; i < ordenadas.length; i++) {
    const o = ordenadas[i], iguais = ordenadas.filter(x => x.nome === o.nome);
    if (iguais.length < 2) o.detalhe = '';
    else if (!o.detalhe || repetidos[i]) o.detalhe = [o.detalhe, `Versão ${iguais.indexOf(o) + 1}`].filter(Boolean).join(' · ');
  }
  return ordenadas;
}

const IMAGEM = /^(pgssub|pgs|hdmv_pgs_subtitle|dvdsub|dvd_subtitle|dvbsub|dvb_subtitle|vobsub|xsub)$/i;
export function tipoLegenda(f: FluxoMin): TipoLegenda {
  const c = (f.Codec || '').toLowerCase();
  if (c === 'ass' || c === 'ssa') return 'ass';
  if (IMAGEM.test(c) || f.IsTextSubtitleStream === false) return 'imagem';
  return 'texto';
}

/** Áudio do painel. O AVPlay numera as faixas do arquivo do jeito dele: a n-ésima faixa de áudio do Jellyfin (só as
 *  de dentro do arquivo) é a n-ésima AUDIO do AVPlay. `av` = -1 quando o AVPlay não tem a correspondente. */
export function opcoesAudio(fluxos: FluxoMin[], audiosAv: number[], rotular: Rotular): OpcaoAudio[] {
  return fluxos.filter(f => f.Type === 'Audio' && !f.IsExternal)
    .map((f, n) => ({ chave: 'aud:' + f.Index, jf: f.Index, av: n < audiosAv.length ? audiosAv[n] : -1, ...rotular(f) }));
}

export function opcoesLegenda(fluxos: FluxoMin[], rotular: Rotular): OpcaoLegenda[] {
  const l = fluxos.filter(f => f.Type === 'Subtitle').map((f): OpcaoLegenda => {
    const tipo = tipoLegenda(f), r = rotular(f);
    const detalhe = tipo === 'imagem' ? [r.detalhe, 'o servidor grava no vídeo'].filter(Boolean).join(' · ') : r.detalhe;
    return { chave: 'leg:' + f.Index, jf: f.Index, tipo, nome: r.nome, detalhe };
  });
  return [DESLIGADA, ...l];
}

const PT = /^(por|pob|pt|pt-br|pt-pt)$/i;
const ehPt = (f?: FluxoMin) => !!f && PT.test(f.Language || '');

/** ASS em português, de preferência a completa ("Full"): a de placas traz só parte das falas. */
export function escolherAss(fluxos: FluxoMin[]): FluxoMin | null {
  const ass = fluxos.filter(f => f.Type === 'Subtitle' && tipoLegenda(f) === 'ass');
  const pt = ass.filter(ehPt);
  const lista = pt.length ? pt : ass;
  return lista.find(f => /full|complet/i.test(f.DisplayTitle || f.Title || '')) || lista.find(f => f.IsDefault) || lista[0] || null;
}

/** Áudio ao abrir: o padrão que o servidor calculou pelas preferências do usuário; senão o marcado no arquivo. */
export function audioInicial(fluxos: FluxoMin[], padrao?: number): number {
  const a = fluxos.filter(f => f.Type === 'Audio' && !f.IsExternal);
  if (padrao !== undefined && a.some(f => f.Index === padrao)) return padrao;
  return (a.find(f => f.IsDefault) || a[0] || { Index: -1 }).Index;
}

/** Legenda ao abrir. Ordem: o padrão do servidor (preferências do usuário), trocando a ASS de placas pela completa;
 *  sem padrão, áudio que não é português pede legenda em português (anime em japonês); áudio em português, só a forçada.
 *  Legenda em imagem nunca entra sozinha: obriga o servidor a converter o vídeo. */
export function legendaInicial(fluxos: FluxoMin[], audio: number, padrao?: number): number {
  const legs = fluxos.filter(f => f.Type === 'Subtitle' && tipoLegenda(f) !== 'imagem');
  const p = padrao !== undefined && padrao >= 0 ? legs.find(f => f.Index === padrao) : undefined;
  if (p) {
    if (tipoLegenda(p) === 'ass' && ehPt(p) && !/full|complet/i.test(p.DisplayTitle || p.Title || '')) {
      const cheia = escolherAss(fluxos);
      if (cheia && ehPt(cheia)) return cheia.Index;
    }
    return p.Index;
  }
  const a = fluxos.find(f => f.Index === audio);
  const pt = legs.filter(ehPt);
  if (a && ehPt(a)) return (pt.find(f => f.IsForced) || { Index: -1 }).Index;
  if (!pt.length) return -1;
  const ass = escolherAss(fluxos);
  if (ass && ehPt(ass)) return ass.Index;
  return (pt.find(f => !f.IsForced && f.IsDefault) || pt.find(f => !f.IsForced) || pt[0]).Index;
}

/* ---------- WebVTT (legenda em texto, desenhada em DOM pelo relógio do AVPlay) ---------- */

export interface Fala { ini: number; fim: number; texto: string }

const tempoVtt = (t: string): number => {
  const m = /^(?:(\d+):)?(\d{1,2}):(\d{2})[.,](\d{1,3})$/.exec(t.trim());
  if (!m) return NaN;
  return (Number(m[1] || 0) * 3600) + Number(m[2]) * 60 + Number(m[3]) + Number(m[4].padEnd(3, '0')) / 1000;
};
const ENTIDADES: Record<string, string> = { amp: '&', lt: '<', gt: '>', nbsp: ' ', quot: '"', apos: "'", lrm: '', rlm: '' };
export const limparTexto = (t: string): string =>
  t.replace(/<[^>]*>/g, '').replace(/\{\\[^}]*\}/g, '').replace(/&(amp|lt|gt|nbsp|quot|apos|lrm|rlm);/g, (_, e: string) => ENTIDADES[e])
    .split('\n').map(x => x.trim()).filter(Boolean).join('\n');

/** Falas do WebVTT (ou SRT) em ordem de início; o que não tem tempo válido fica de fora. */
export function lerVtt(texto: string): Fala[] {
  const l: Fala[] = [];
  const blocos = texto.replace(/^﻿/, '').replace(/\r\n?/g, '\n').split(/\n{2,}/);
  for (const b of blocos) {
    const linhas = b.split('\n');
    const i = linhas.findIndex(x => x.includes('-->'));
    if (i < 0) continue;
    const [a, z] = linhas[i].split('-->');
    const ini = tempoVtt(a), fim = tempoVtt((z || '').trim().split(/\s+/)[0] || '');
    const t = limparTexto(linhas.slice(i + 1).join('\n'));
    if (!isFinite(ini) || !isFinite(fim) || fim <= ini || !t) continue;
    l.push({ ini, fim, texto: t });
  }
  return l.sort((x, y) => x.ini - y.ini);
}

/** O que o servidor devolveu no lugar da legenda (só o formato; o texto nunca sai do aparelho). O libass do JASSUB
 *  derruba o worker com exit(4) quando recebe algo que não é ASS (Plex, TV 13/12): conferir antes de entregar. */
export type FormatoLegenda = 'ass' | 'webvtt' | 'srt' | 'm3u8' | 'xml' | 'vazio' | 'outro';
export function formatoLegenda(texto: string): FormatoLegenda {
  const t = String(texto == null ? '' : texto).replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n').trimStart();
  if (!t) return 'vazio';
  if (/^WEBVTT/.test(t)) return 'webvtt';
  if (/^#EXTM3U/.test(t)) return 'm3u8';
  if (/^\[Script Info\]/i.test(t) || /^\[(V4\+? Styles|Events)\]/im.test(t)) return 'ass';
  if (/^\d+\n(\d+:)?\d{1,2}:\d{2}[.,]\d{1,3}\s*-->/.test(t)) return 'srt';
  if (t[0] === '<') return 'xml';
  return 'outro';
}

/** Texto que o AVPlay entrega no onsubtitlechange: SRT com <i>, ou o pacote do ASS no MKV
 *  ("ordem,camada,estilo,nome,margens,efeito,texto", com {\…} e \N). */
export function limparFalaAv(cru: string): string {
  let t = String(cru == null ? '' : cru).replace(/\r\n?/g, '\n');
  if (/^\d+,\d*,/.test(t)) { const p = t.split(','); if (p.length >= 9) t = p.slice(8).join(','); }
  return limparTexto(t.replace(/\\[Nn]/g, '\n').replace(/\\h/g, ' '));
}

/** Faixa TEXT do AVPlay da legenda embutida `id` do Plex. As duas listas seguem a ordem das faixas no arquivo
 *  (o Plex pelo `index`); contagem diferente = não dá para casar com certeza (-1). */
export function faixaTextoAv(faixasPlex: { id: number; streamType: number; key?: string; index?: number }[], id: number, textosAv: number[]): number {
  const emb = faixasPlex.filter(f => f.streamType === 3 && !f.key);
  if (emb.every(f => typeof f.index === 'number')) emb.sort((a, b) => (a.index as number) - (b.index as number));
  if (!emb.length || emb.length !== textosAv.length) return -1;
  const i = emb.findIndex(f => f.id === id);
  return i < 0 ? -1 : textosAv[i];
}

/** Texto das falas no segundo `t` (falas que se sobrepõem saem juntas, na ordem do arquivo). */
export function falasEm(falas: Fala[], t: number): string {
  // busca binária pela última fala que começou até t; volta enquanto ainda puder haver sobreposição
  let lo = 0, hi = falas.length - 1, ult = -1;
  while (lo <= hi) {
    const m = (lo + hi) >> 1;
    if (falas[m].ini <= t) { ult = m; lo = m + 1; } else hi = m - 1;
  }
  const r: string[] = [];
  for (let i = ult; i >= 0 && i > ult - 8; i--) if (falas[i].fim > t) r.unshift(falas[i].texto);
  return r.join('\n');
}

/* ---------- painel de Áudio e Legendas ---------- */

export interface FocoPainel { coluna: 0 | 1; linha: [number, number] }
export function criarFocoPainel(audio: number, legenda: number): FocoPainel {
  return { coluna: legenda >= 0 && audio < 0 ? 1 : 0, linha: [Math.max(0, audio), Math.max(0, legenda)] };
}
/** Move o foco: 0 = Áudio, 1 = Legendas. Coluna vazia não recebe o foco. Devolve se mudou. */
export function moverPainel(f: FocoPainel, seta: 'cima' | 'baixo' | 'esquerda' | 'direita', tamanhos: [number, number]): boolean {
  if (seta === 'esquerda' || seta === 'direita') {
    const c = seta === 'esquerda' ? 0 : 1;
    if (c === f.coluna || !tamanhos[c]) return false;
    f.coluna = c;
    f.linha[c] = Math.min(f.linha[c], tamanhos[c] - 1);
    return true;
  }
  const n = tamanhos[f.coluna], d = seta === 'cima' ? -1 : 1, nova = f.linha[f.coluna] + d;
  if (nova < 0 || nova >= n) return false;
  f.linha[f.coluna] = nova;
  return true;
}

/* ---------- relato ao Jellyfin (Continuar assistindo) ---------- */

/** Ritmo do relato: progresso a cada 10 s tocando, e na hora quando muda pausa, faixa ou posição (salto). */
export class Ritmo {
  private ultimo = -1e12;
  private chave = '';
  intervaloMs: number;
  constructor(intervaloMs = 10_000) { this.intervaloMs = intervaloMs; }
  /** `chave` resume pausa e faixas; mudou, relata já. */
  deve(agora: number, chave: string, forcar = false): boolean {
    if (forcar || chave !== this.chave || agora - this.ultimo >= this.intervaloMs) {
      this.ultimo = agora; this.chave = chave;
      return true;
    }
    return false;
  }
}

/** Ticks de 100 ns a partir de segundos. */
export const ticks = (s: number): number => Math.max(0, Math.round(s * 10_000_000));

/** Por que o servidor converte (TranscodeReasons do endereço HLS), em palavras para a tela de informação. */
export function motivoConversao(url?: string): string {
  const m = /[?&]TranscodeReasons=([^&]*)/i.exec(url || '');
  const r = m ? decodeURIComponent(m[1]).split(',').filter(Boolean) : [];
  const partes: string[] = [];
  if (r.some(x => /^Subtitle/i.test(x))) partes.push('legenda gravada no vídeo');
  if (r.some(x => /^Video|Bitrate|Level|Profile|RefFrames|Resolution|Interlaced|Anamorphic|BitDepth/i.test(x))) partes.push('vídeo convertido');
  if (r.some(x => /^Audio/i.test(x))) partes.push('áudio convertido');
  if (r.some(x => /^Container|DirectPlayError/i.test(x))) partes.push('arquivo remontado');
  return partes.join(', ') || 'conversão';
}

export const hms = (s: number): string => {
  const t = Math.max(0, Math.floor(s));
  const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), x = t % 60;
  return (h ? h + ':' : '') + String(m).padStart(h ? 2 : 1, '0') + ':' + String(x).padStart(2, '0');
};
