/* Medidas da prova (etapa 0): quadros por segundo pelo rAF, quadros longos (> 20 ms), tempo da tecla até o quadro
   (duplo rAF), memória e erros. Tudo vai também para https://heisuca.docaio.com.br/__tvprova?m=… por new Image(),
   sem token (mascarar), e aparece no access.log do nginx da VPS. */

export interface Resumo {
  nome: string; segundos: number; quadros: number; fpsMedio: number; fpsMin: number; fpsP5: number;
  longos: number; piorQuadroMs: number; teclas: number; latMediaMs: number; latP95Ms: number;
  memIni: Memoria; memFim: Memoria;
}
export interface Memoria { heapMB?: number; livreMB?: number; totalMB?: number }

const ENDPOINT = 'https://heisuca.docaio.com.br/__tvprova';
const LONGO_MS = 20;

export const estado = {
  fps: 0, // do último segundo
  longosTotal: 0,
  ultimaLat: 0,
  erros: [] as string[],
  resultados: [] as Resumo[],
  extra: {} as Record<string, unknown>, // medidas do player (atraso, troca de áudio, quadros do JASSUB)
};

interface Gravacao { nome: string; t0: number; quadros: number; longos: number; pior: number; porSegundo: number[]; lat: number[]; mem: Memoria }
let gravando: Gravacao | null = null;

const ouvintes = new Set<() => void>();
/** Avisa a tela de Medidas a cada segundo e quando chega resultado. */
export function aoMudar(fn: () => void): () => void { ouvintes.add(fn); return () => ouvintes.delete(fn); }
const avisar = () => ouvintes.forEach(f => f());

let rodando = false;
export function iniciarMedidas() {
  if (rodando) return;
  rodando = true;
  let ultimo = performance.now();
  let inicioSeg = ultimo;
  let noSeg = 0;
  const quadro = (t: number) => {
    const dt = t - ultimo;
    ultimo = t;
    noSeg++;
    if (dt > LONGO_MS) estado.longosTotal++;
    if (gravando) {
      gravando.quadros++;
      if (dt > LONGO_MS) gravando.longos++;
      if (dt > gravando.pior) gravando.pior = dt;
    }
    if (t - inicioSeg >= 1000) {
      estado.fps = Math.round((noSeg * 1000) / (t - inicioSeg));
      if (gravando) gravando.porSegundo.push(estado.fps);
      noSeg = 0;
      inicioSeg = t;
      avisar();
    }
    requestAnimationFrame(quadro);
  };
  requestAnimationFrame(quadro);
}

/** Tecla chegou em t0: mede até o quadro seguinte ao da mudança (duplo rAF). */
export function marcarTecla(t0: number) {
  requestAnimationFrame(() => requestAnimationFrame(() => {
    const lat = performance.now() - t0;
    estado.ultimaLat = lat;
    if (gravando) gravando.lat.push(lat);
  }));
}

export function memoria(): Memoria {
  const m: Memoria = {};
  const pm = (performance as unknown as { memory?: { usedJSHeapSize: number } }).memory;
  if (pm) m.heapMB = Math.round(pm.usedJSHeapSize / 1048576);
  const si = (window as unknown as { tizen?: { systeminfo?: { getAvailableMemory?(): number; getTotalMemory?(): number } } }).tizen?.systeminfo;
  try {
    if (si && si.getAvailableMemory) m.livreMB = Math.round(si.getAvailableMemory() / 1048576);
    if (si && si.getTotalMemory) m.totalMB = Math.round(si.getTotalMemory() / 1048576);
  } catch { /* sem systeminfo */ }
  return m;
}

export function comecar(nome: string) {
  gravando = { nome, t0: performance.now(), quadros: 0, longos: 0, pior: 0, porSegundo: [], lat: [], mem: memoria() };
}

const media = (a: number[]) => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0);
function percentil(a: number[], p: number): number {
  if (!a.length) return 0;
  const o = [...a].sort((x, y) => x - y);
  return o[Math.min(o.length - 1, Math.floor((p / 100) * o.length))];
}
const r1 = (x: number) => Math.round(x * 10) / 10;

export function terminar(): Resumo | null {
  const g = gravando;
  if (!g) return null;
  gravando = null;
  const seg = (performance.now() - g.t0) / 1000;
  const r: Resumo = {
    nome: g.nome, segundos: Math.round(seg), quadros: g.quadros, fpsMedio: r1(g.quadros / seg),
    fpsMin: g.porSegundo.length ? Math.min(...g.porSegundo) : 0, fpsP5: percentil(g.porSegundo, 5),
    longos: g.longos, piorQuadroMs: Math.round(g.pior), teclas: g.lat.length,
    latMediaMs: r1(media(g.lat)), latP95Ms: r1(percentil(g.lat, 95)), memIni: g.mem, memFim: memoria(),
  };
  estado.resultados.push(r);
  try { localStorage.setItem('hstv0.medidas', JSON.stringify(estado.resultados.slice(-10))); } catch { /* cheio */ }
  enviar('resumo', r);
  avisar();
  return r;
}

export function anotar(chave: string, valor: unknown) {
  estado.extra[chave] = valor;
  enviar(chave, valor);
  avisar();
}

/** Tira token do texto: api_key=…, Token="…", X-Emby-Token e qualquer hex de 32. */
export function mascarar(t: string): string {
  return t.replace(/(api_key=|access_token=)[^&\s"]+/gi, '$1***')
    .replace(/Token="[^"]*"/g, 'Token="***"')
    .replace(/\b[0-9a-f]{32}\b/gi, (h) => (h === EPISODIO_ID ? h : '***'));
}
const EPISODIO_ID = '117cace792b243c7a427f9a0e39f695c';

/** Descrição de qualquer coisa lançada: na TV vieram erros com String() vazio, então vai tudo o que der para ler. */
export function descreverErro(e: unknown): string {
  const partes: string[] = [];
  const ler = (rotulo: string, f: () => unknown) => {
    try { const v = f(); if (v !== undefined && v !== null && v !== '') partes.push(`${rotulo}=${String(v)}`); } catch { /* ignora */ }
  };
  ler('tipo', () => typeof e);
  ler('classe', () => Object.prototype.toString.call(e));
  if (e && typeof e === 'object') {
    const o = e as { name?: unknown; message?: unknown; code?: unknown; stack?: unknown };
    ler('nome', () => o.name);
    ler('msg', () => o.message);
    ler('codigo', () => o.code);
    ler('chaves', () => Object.keys(o).join(','));
    ler('json', () => JSON.stringify(o).slice(0, 200));
    ler('pilha', () => String(o.stack || '').split('\n').slice(0, 4).join(' | ').slice(0, 400));
  }
  ler('texto', () => String(e));
  return mascarar(partes.join(' ; ')) || 'vazio';
}

export function enviar(m: string, dados: unknown) {
  try {
    const d = mascarar(typeof dados === 'string' ? dados : JSON.stringify(dados)).slice(0, 1500);
    const img = new Image();
    img.src = `${ENDPOINT}?m=${encodeURIComponent(m)}&v=${encodeURIComponent(__HS_TV_VERSAO__)}&d=${encodeURIComponent(d)}&t=${Date.now()}`;
  } catch { /* telemetria nunca derruba o app */ }
}

export function capturarErros() {
  const anotarErro = (txt: string) => {
    const t = mascarar(txt).slice(0, 400);
    estado.erros.push(t);
    if (estado.erros.length > 50) estado.erros.shift();
    enviar('erro', t);
    avisar();
  };
  window.addEventListener('error', (e) => anotarErro(`${e.message} @ ${(e.filename || '').split('/').pop()}:${e.lineno}`));
  window.addEventListener('unhandledrejection', (e) => anotarErro('promessa: ' + descreverErro(e.reason)));
  const original = console.error.bind(console);
  console.error = (...a: unknown[]) => { anotarErro('console: ' + a.map(String).join(' ')); original(...a); };
}

declare global {
  const __HS_TV_VERSAO__: string;
  const __HS_TV_COMPILACAO__: string;
  const __HS_TV_SERVIDOR__: string;
  const __HS_TV_CANAL__: string;
  const __HS_TV_PACOTE__: string;
  const __HS_PROVA_GRADE__: boolean;
  interface Window { __hstv?: unknown }
}
