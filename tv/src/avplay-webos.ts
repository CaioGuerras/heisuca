/* Mesmo contrato do AVPlay da Samsung (AvPlay, em avplay.ts), feito com o <video> do webOS da LG. O player não sabe
   qual dos dois está usando. O <video> fica atrás da página, no lugar do plano de hardware da Samsung.
   Sem legenda embutida (getTotalTrackInfo não devolve TEXT): o player já busca o texto pelo servidor. */
import type { AvPlay, EstadoAv } from './avplay.ts';

interface FaixaAudio { enabled: boolean; language: string; label: string }
type VideoLg = HTMLVideoElement & { audioTracks?: ArrayLike<FaixaAudio> };
const MOTIVO: Record<number, string> = { 1: 'ABORTED', 2: 'NETWORK', 3: 'DECODE', 4: 'SRC_NOT_SUPPORTED' };

export function avplayWebos(): AvPlay {
  let v: VideoLg | null = null;
  let estado: EstadoAv = 'NONE';
  let ouv: Parameters<AvPlay['setListener']>[0] = {};
  let quer: number | null = null; // faixa de áudio esperando o salto terminar
  let aoFalhar: ((e: unknown) => void) | null = null;

  const vivo = (): VideoLg => { if (!v) throw new Error('InvalidStateError'); return v; };
  const audios = (): FaixaAudio[] => (v && v.audioTracks ? Array.from(v.audioTracks) : []);
  const erroDe = (x: VideoLg) => (x.error ? `${MOTIVO[x.error.code] || x.error.code} ${x.error.message || ''}`.trim() : 'erro');

  /** Salta e avisa quando a imagem chegou. Um `seeked` só responde ao salto que o pediu. */
  function saltar(ms: number, ok?: () => void, erro?: (e: unknown) => void) {
    const x = vivo();
    const fim = () => { x.removeEventListener('seeked', certo); x.removeEventListener('error', errado); };
    const certo = () => { fim(); if (ok) ok(); };
    const errado = () => { fim(); if (erro) erro(erroDe(x)); };
    x.addEventListener('seeked', certo);
    x.addEventListener('error', errado);
    x.currentTime = Math.max(0, ms / 1000);
  }

  /** Liga a faixa pedida. Nunca no meio de um salto (o Chromium trava os dois), por isso `quer` espera o `seeked`. */
  function aplicarAudio(x: VideoLg) {
    const i = quer, l = audios();
    quer = null;
    if (i === null || !l[i] || l.every((a, n) => a.enabled === (n === i))) return;
    l[i].enabled = true; // liga a nova antes de desligar a outra: nunca fica sem nenhuma
    l.forEach((a, n) => { if (n !== i) a.enabled = false; });
    // sem isto o vídeo congela: a faixa nova não tem nada lido adiante (medido no Chromium 87, 108 e 132, 22/12)
    x.currentTime = x.currentTime;
  }

  return {
    open(url) {
      const x = document.createElement('video') as VideoLg;
      x.className = 'player-video-lg';
      x.preload = 'auto';
      x.addEventListener('waiting', () => { if (v === x && ouv.onbufferingstart) ouv.onbufferingstart(); });
      x.addEventListener('playing', () => { if (v === x && ouv.onbufferingcomplete) ouv.onbufferingcomplete(); });
      x.addEventListener('canplay', () => { if (v === x && ouv.onbufferingcomplete) ouv.onbufferingcomplete(); });
      x.addEventListener('timeupdate', () => { if (v === x && ouv.oncurrentplaytime) ouv.oncurrentplaytime(x.currentTime * 1000); });
      x.addEventListener('ended', () => { if (v === x && ouv.onstreamcompleted) ouv.onstreamcompleted(); });
      x.addEventListener('error', () => {
        if (v !== x) return;
        if (aoFalhar) { const f = aoFalhar; aoFalhar = null; f(erroDe(x)); } else if (ouv.onerror) ouv.onerror(erroDe(x));
      });
      v = x;
      x.src = url;
      document.body.insertBefore(x, document.body.firstChild);
      estado = 'IDLE';
    },
    close() {
      const x = v;
      v = null; aoFalhar = null; quer = null; estado = 'NONE';
      if (!x) return;
      x.pause(); x.removeAttribute('src'); x.load(); x.remove(); // solta o decodificador: a TV só tem um
    },
    stop() { if (v) v.pause(); estado = 'IDLE'; },
    play() {
      const x = vivo();
      estado = 'PLAYING';
      const p = x.play();
      if (p) p.catch((e: Error) => { if (v === x && e.name !== 'AbortError' && ouv.onerror) ouv.onerror(e.name); });
    },
    pause() { vivo().pause(); estado = 'PAUSED'; },
    setListener(o) { ouv = o; },
    setDisplayRect() { /* a folha de estilo cobre a tela */ },
    prepareAsync(ok, erro) {
      const x = vivo();
      aoFalhar = erro;
      const pronto = () => {
        x.removeEventListener('canplay', pronto);
        if (v !== x) return;
        aoFalhar = null; estado = 'READY'; ok();
      };
      x.addEventListener('canplay', pronto);
      x.load();
    },
    getCurrentTime: () => vivo().currentTime * 1000,
    getDuration: () => { const d = vivo().duration; return isFinite(d) ? d * 1000 : 0; },
    getState: () => estado,
    getTotalTrackInfo: () => audios().map((a, i) => ({ index: i, type: 'AUDIO', extra_info: JSON.stringify({ language: a.language }) })),
    getCurrentStreamInfo: () => audios().map((a, i) => ({ a, i })).filter(x => (quer === null ? x.a.enabled : x.i === quer))
      .map(x => ({ index: x.i, type: 'AUDIO', extra_info: '{}' })),
    setSelectTrack(tipo, indice) {
      if (tipo !== 'AUDIO') throw new Error('NotSupportedError');
      const l = audios();
      if (!l[indice]) throw new Error('InvalidAccessError');
      const x = vivo();
      const esperando = quer !== null;
      quer = indice;
      if (esperando) return;
      if (x.seeking) x.addEventListener('seeked', function f() { x.removeEventListener('seeked', f); if (v === x) aplicarAudio(x); });
      else aplicarAudio(x);
    },
    seekTo: saltar,
    jumpForward(ms, ok, erro) { saltar(vivo().currentTime * 1000 + ms, ok, erro); },
    jumpBackward(ms, ok, erro) { saltar(vivo().currentTime * 1000 - ms, ok, erro); },
  };
}
