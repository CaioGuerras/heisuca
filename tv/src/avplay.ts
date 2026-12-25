/* AVPlay da Samsung (webapis.avplay), embrulhado no mínimo que a prova usa. O vídeo sai num plano de hardware abaixo
   da página: a página precisa ficar transparente onde ele aparece (html.modo-player). Na bancada (sem webapis) entra
   um AVPlay falso que só anda o relógio e finge as faixas de áudio, para testar o JASSUB e a troca de áudio. */

import { avplayWebos } from './avplay-webos.ts';
import { LG } from './nucleo/lg.ts';

export type EstadoAv = 'NONE' | 'IDLE' | 'READY' | 'PLAYING' | 'PAUSED';
export interface Faixa { indice: number; tipo: 'VIDEO' | 'AUDIO' | 'TEXT'; idioma: string; extra: string }

interface Ouvintes {
  onbufferingstart?(): void; onbufferingprogress?(p: number): void; onbufferingcomplete?(): void;
  onstreamcompleted?(): void; oncurrentplaytime?(ms: number): void; onerror?(e: string): void;
  onevent?(tipo: string, dados: string): void;
  /** duração em ms e tipo ('0' texto, '1' imagem) chegam como texto; a doc não garante a legenda embutida. */
  onsubtitlechange?(duracao: string, texto: string, tipo?: string): void;
}
interface Bruto { index: number; type: string; extra_info: string }
export interface AvPlay {
  open(url: string): void; close(): void; stop(): void; play(): void; pause(): void;
  setListener(o: Ouvintes): void; setDisplayRect(x: number, y: number, w: number, h: number): void;
  setDisplayMethod?(m: string): void;
  prepareAsync(ok: () => void, erro: (e: unknown) => void): void;
  getCurrentTime(): number; getDuration(): number; getState(): EstadoAv;
  getTotalTrackInfo(): Bruto[]; setSelectTrack(tipo: string, indice: number): void;
  getCurrentStreamInfo?(): Bruto[];
  setSilentSubtitle?(silencio: boolean): void;
  seekTo(ms: number, ok?: () => void, erro?: (e: unknown) => void): void;
  jumpForward(ms: number, ok?: () => void, erro?: (e: unknown) => void): void;
  jumpBackward(ms: number, ok?: () => void, erro?: (e: unknown) => void): void;
}

export function avplayReal(): AvPlay | null {
  if (LG) return avplayWebos();
  const w = window as unknown as { webapis?: { avplay?: AvPlay } };
  return (w.webapis && w.webapis.avplay) || null;
}

export function faixas(av: AvPlay): Faixa[] {
  let lista: Bruto[] = [];
  try { lista = av.getTotalTrackInfo() || []; } catch { return []; }
  return lista.map(b => {
    let idioma = '';
    try { const x = JSON.parse(b.extra_info || '{}'); idioma = String(x.language || x.lang || ''); } catch { /* extra_info não é JSON */ }
    return { indice: b.index, tipo: b.type as Faixa['tipo'], idioma, extra: b.extra_info };
  });
}

export function faixaAtual(av: AvPlay, tipo: 'AUDIO' | 'TEXT'): number {
  try {
    const s = av.getCurrentStreamInfo ? av.getCurrentStreamInfo() : [];
    const f = s.find(x => x.type === tipo);
    return f ? f.index : -1;
  } catch { return -1; }
}

/** Abre e prepara; resolve quando está pronto para play (READY). */
export function abrir(av: AvPlay, url: string, ouvintes: Ouvintes): Promise<void> {
  return new Promise((ok, erro) => {
    try {
      av.open(url);
      av.setListener(ouvintes);
      av.setDisplayRect(0, 0, 1920, 1080);
      try { if (av.setDisplayMethod) av.setDisplayMethod('PLAYER_DISPLAY_MODE_LETTER_BOX'); } catch { /* opcional */ }
      av.prepareAsync(ok, (e) => erro(new Error('prepareAsync: ' + String(e))));
    } catch (e) { erro(e); }
  });
}

export function fechar(av: AvPlay) {
  try { av.stop(); } catch { /* já parado */ }
  try { av.close(); } catch { /* já fechado */ }
}

/** Relógio do vídeo em segundos, interpolado: getCurrentTime() anda em degraus (centenas de ms) no Tizen. */
export class Relogio {
  private base = -1;
  private baseT = 0;
  private av: AvPlay;
  constructor(av: AvPlay) { this.av = av; }
  /* getState é chamada síncrona ao plugin nativo e a legenda pede o relógio a cada quadro: o estado muda pouco, então
     é lido no máximo a cada 250 ms. O tempo continua lido a cada quadro (ler menos atrasa a virada do degrau e a
     legenda voltaria até 100 ms). */
  private estado: EstadoAv = 'NONE';
  private estadoT = -1e9;
  segundos(agora = performance.now()): number {
    let ms = 0;
    try { ms = this.av.getCurrentTime(); } catch { return this.base / 1000; }
    if (ms !== this.base) { this.base = ms; this.baseT = agora; }
    if (agora - this.estadoT >= 250) {
      this.estadoT = agora;
      try { this.estado = this.av.getState(); } catch { this.estado = 'NONE'; }
    }
    const andou = this.estado === 'PLAYING' ? Math.min(agora - this.baseT, 1000) : 0;
    return (this.base + andou) / 1000;
  }
}

/* ---------- AVPlay falso (bancada) ---------- */

export function avplayFalso(duracaoMs = 24 * 60 * 1000): AvPlay {
  let estado: EstadoAv = 'NONE';
  let pos = 0; // ms no último marco
  let marco = 0; // performance.now() do último marco
  let ouv: Ouvintes = {};
  let audio = 1;
  let timer = 0;
  const agoraMs = () => (estado === 'PLAYING' ? pos + (performance.now() - marco) : pos);
  // degrau de 200 ms, como o Tizen
  const atual = () => Math.floor(Math.min(agoraMs(), duracaoMs) / 200) * 200;
  const marcar = () => { pos = agoraMs(); marco = performance.now(); };
  const faixasBrutas: Bruto[] = [
    { index: 0, type: 'VIDEO', extra_info: '{"fourCC":"H264","Width":"1920","Height":"1080"}' },
    { index: 1, type: 'AUDIO', extra_info: '{"language":"por","channels":"2","fourCC":"AAC"}' },
    { index: 2, type: 'AUDIO', extra_info: '{"language":"jpn","channels":"2","fourCC":"AAC"}' },
    { index: 3, type: 'TEXT', extra_info: '{"language":"por","fourCC":"ASS"}' },
  ];
  return {
    open() { estado = 'IDLE'; pos = 0; },
    close() { estado = 'NONE'; clearInterval(timer); },
    stop() { marcar(); estado = 'IDLE'; clearInterval(timer); },
    play() {
      marcar(); estado = 'PLAYING';
      clearInterval(timer);
      timer = window.setInterval(() => { if (ouv.oncurrentplaytime) ouv.oncurrentplaytime(atual()); }, 500);
    },
    pause() { marcar(); estado = 'PAUSED'; },
    setListener(o) { ouv = o; },
    setDisplayRect() { /* nada a desenhar */ },
    setDisplayMethod() { /* nada */ },
    prepareAsync(ok) { setTimeout(() => { estado = 'READY'; ok(); }, 300); },
    getCurrentTime: atual,
    getDuration: () => duracaoMs,
    getState: () => estado,
    getTotalTrackInfo: () => faixasBrutas,
    getCurrentStreamInfo: () => [faixasBrutas[0], faixasBrutas[audio], faixasBrutas[3]],
    setSelectTrack(tipo, i) {
      if (estado !== 'PLAYING' && estado !== 'PAUSED') throw new Error('InvalidStateError');
      if (tipo === 'AUDIO') audio = i;
    },
    seekTo(ms, ok) { pos = ms; marco = performance.now(); if (ok) setTimeout(ok, 50); },
    jumpForward(ms, ok) { marcar(); pos = Math.min(duracaoMs, pos + ms); if (ok) setTimeout(ok, 50); },
    jumpBackward(ms, ok) { marcar(); pos = Math.max(0, pos - ms); if (ok) setTimeout(ok, 50); },
  };
}
