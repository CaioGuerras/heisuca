/* Legenda ASS por cima do AVPlay: JASSUB sem vídeo (canvas 1920×1080) e relógio vindo do AVPlay. Parâmetros do
   jellyfin-web para aparelho fraco: prescale 0.8, teto de 1080p, 40 MB de memória do libass.

   Um JASSUB só por app: o worker e o wasm nascem na 1ª abertura do player e ficam vivos; nas seguintes troca-se só a
   faixa (freeTrack/setTrack). Na TV real, criar outro worker a cada abertura falhava a partir da 2ª (a memória do
   worker anterior ainda não tinha sido devolvida). O canvas (já transferido para o worker) muda de pai: entra no
   player ao abrir e volta para um estacionamento invisível, do mesmo tamanho, ao sair. O tamanho nunca muda, então
   o ResizeObserver do JASSUB não pede um resize para 0×0. */
import JASSUB from 'jassub';
import { eventosAss, type EventoAss } from './nucleo/legenda-ass.ts';
import { anotar, descreverErro } from './medidas.ts';
import type { Fonte } from './reproducao.ts';

export interface Legenda {
  j: JASSUB;
  evento: EventoAss | null; // Dialogue no último quadro concluído (não só solicitado)
  parar(): void;
  quadros: number; // desenhos pedidos ao worker
  pulados: number; // quadros em que o worker ainda estava ocupado
  atrasoMs: number; // ajuste do usuário (vermelha/verde)
}

// fontes: resumos (conteúdo) já entregues ao worker. Cada addFonts copia para o heap do wasm: antes, cada episódio
// novo somava de novo as mesmas fontes
interface Unico { j: JASSUB; canvas: HTMLCanvasElement; fontes: Set<string> }
let unico: Unico | null = null;

function estacionamento(): HTMLElement {
  let e = document.getElementById('legenda-estacionada');
  if (!e) {
    e = document.createElement('div');
    e.id = 'legenda-estacionada';
    e.className = 'legenda-estacionada';
    document.body.appendChild(e);
  }
  return e;
}

function descartar(u: Unico) {
  if (unico === u) unico = null;
  try { u.j._ro.disconnect(); } catch { /* já desligado */ }
  u.j.destroy().catch(() => { /* o ready já tinha falhado */ });
  u.canvas.remove();
}

/** Põe a legenda `ass` no canvas compartilhado, dentro de `casa`. Só as fontes que o worker ainda não tem vão para
 *  ele (`novas` conta quantas). */
export async function prepararLegenda(casa: HTMLElement, ass: string, fontes: Fonte[]):
  Promise<{ j: JASSUB; reaproveitou: boolean; novas: number }> {
  const u = unico;
  if (u) {
    casa.appendChild(u.canvas);
    try {
      await u.j.ready;
      await u.j.renderer.freeTrack();
      await u.j.renderer.setTrack(ass);
      const novas = fontes.filter(f => !u.fontes.has(f.nome));
      if (novas.length) { await u.j.renderer.addFonts(novas.map(f => f.bytes)); for (const f of novas) u.fontes.add(f.nome); }
      if (!casa.isConnected) guardarLegenda(casa);
      return { j: u.j, reaproveitou: true, novas: novas.length };
    } catch (e) {
      anotar('jassub.reuso_falhou', descreverErro(e));
      descartar(u);
      // segue e tenta um JASSUB novo
    }
  }

  const canvas = document.createElement('canvas');
  canvas.width = 1920; canvas.height = 1080;
  canvas.className = 'player-legenda';
  casa.appendChild(canvas);
  const j = new JASSUB({
    canvas, subContent: ass, fonts: fontes.map(f => f.bytes), queryFonts: false,
    prescaleFactor: 0.8, prescaleHeightLimit: 1080, maxRenderHeight: 1080,
    libassMemoryLimit: 40, libassGlyphLimit: 40,
  });
  const novo: Unico = { j, canvas, fontes: new Set(fontes.map(f => f.nome)) };
  // erros do worker que não viram rejeição (script que não carrega, mensagem que não desserializa)
  j._worker.addEventListener('error', (ev: ErrorEvent) =>
    anotar('jassub.worker_erro', { msg: String(ev.message || ''), arquivo: String(ev.filename || '').split('/').pop(), linha: ev.lineno }));
  j._worker.addEventListener('messageerror', () => anotar('jassub.worker_erro', 'messageerror'));
  try {
    await j.ready;
  } catch (e) {
    descartar(novo);
    throw e;
  }
  unico = novo;
  if (!casa.isConnected) guardarLegenda(casa);
  return { j, reaproveitou: false, novas: fontes.length };
}

/** Fontes que chegaram depois da legenda: o libass recarrega e o desenho seguinte já sai com elas. Devolve quantas eram novas. */
export async function acrescentarFontes(j: JASSUB, fontes: Fonte[]): Promise<number> {
  const u = unico;
  if (!u || u.j !== j) return 0;
  const novas = fontes.filter(f => !u.fontes.has(f.nome));
  if (!novas.length) return 0;
  await u.j.renderer.addFonts(novas.map(f => f.bytes));
  for (const f of novas) u.fontes.add(f.nome);
  return novas.length;
}

/** Saída do player: limpa o desenho (tempo sem falas, repintando) e estaciona o canvas; o worker continua vivo.
 *  Com `casa`, só estaciona se o canvas ainda estiver nela (um player novo pode já tê-lo levado). */
export function guardarLegenda(casa?: HTMLElement) {
  const u = unico;
  if (!u || (casa && u.canvas.parentElement !== casa)) return;
  u.j.manualRender({ expectedDisplayTime: performance.now(), width: 1920, height: 1080, mediaTime: -3600 }, true)
    .catch(() => { /* worker ocupado ou fechado */ });
  estacionamento().appendChild(u.canvas);
}

/** Laço de desenho a ~30 fps: mediaTime (s) do relógio do player, mais o atraso; pula quando o worker está ocupado. */
export function rodarLegenda(j: JASSUB, tempo: () => number, ass: string): Legenda {
  const eventos = eventosAss(ass);
  const l: Legenda = { j, evento: null, quadros: 0, pulados: 0, atrasoMs: 0, parar: () => { vivo = false; } };
  let vivo = true;
  let ultimo = 0;
  const passo = (t: number) => {
    if (!vivo) return;
    requestAnimationFrame(passo);
    if (t - ultimo < 30) return; // ~30 fps (o vídeo do anime é 23,976)
    ultimo = t;
    if (j.busy) { l.pulados++; return; }
    l.quadros++;
    const mediaTime = Math.max(0, tempo() + l.atrasoMs / 1000);
    j.manualRender({ expectedDisplayTime: t, width: 1920, height: 1080, mediaTime })
      .then(() => { if (vivo) l.evento = eventos.find(e => mediaTime >= e.ini && mediaTime < e.fim) || null; })
      .catch(() => { /* destruído no meio */ });
  };
  requestAnimationFrame(passo);
  return l;
}
