/* Um só ouvinte de teclado para o app inteiro. A tela de cima na pilha recebe a tecla; Voltar primeiro desempilha a
   pilha única (voltar.ts) e só chega à tela quando ela está vazia (no Início: volta ao começo, depois popup de saída). */
import { teclaDe, registrarTeclas, type Tecla } from './nucleo/teclas.ts';
import { PilhaVoltar } from './nucleo/voltar.ts';
import { Repetidor } from './nucleo/repeticao.ts';
import { anotar, marcarTecla } from './medidas.ts';
import { aberturaCobre } from './abertura.ts';

export type Manipulador = (t: Tecla, intervaloMs: number) => void;

export const pilhaVoltar = new PilhaVoltar();
const repetidor = new Repetidor();
const manipuladores: { tecla: Manipulador; soltou?: (t: Tecla) => void }[] = [];

/** A tela (ou popup) passa a receber as teclas; devolve a função que a tira. */
export function ouvir(fn: Manipulador, soltou?: (t: Tecla) => void): () => void {
  const ouvinte = { tecla: fn, soltou };
  manipuladores.push(ouvinte);
  return () => { const i = manipuladores.lastIndexOf(ouvinte); if (i >= 0) manipuladores.splice(i, 1); };
}

let ultimaTecla = 0;
const codigosRegistrados = new Set<number>();

// Teste completo (roteiro.ts): a tecla do controle vai antes para ele; true = engolida
// (inclusive tecla que o app não conhece, como os números: qualquer tecla para o teste)
let interceptor: ((t: Tecla | null) => boolean) | null = null;
export function interceptar(fn: ((t: Tecla | null) => boolean) | null) { interceptor = fn; }
/** O ponteiro da LG pergunta antes: true = o teste completo engoliu. */
export const interceptado = (t: Tecla) => !!interceptor && interceptor(t);

/** Entrega uma tecla como se viesse do controle (o autoteste usa isto). */
export function despachar(t: Tecla, agora = performance.now()) {
  const intervalo = agora - ultimaTecla;
  ultimaTecla = agora;
  marcarTecla(agora);
  if (t === 'voltar' && pilhaVoltar.voltar()) return;
  const fn = manipuladores[manipuladores.length - 1];
  if (fn) fn.tecla(t, intervalo);
}

// hora real da tecla (mesma base do performance.now); a latência medida inclui a fila do evento
const agoraDe = (e: Event) => (e.timeStamp > 0 && e.timeStamp <= performance.now() ? e.timeStamp : performance.now());

export const digitando = () => {
  const a = document.activeElement;
  return !!a && (a.tagName === 'INPUT' || a.tagName === 'TEXTAREA');
};

export function iniciarTeclado() {
  registrarTeclas();
  document.addEventListener('keydown', (e) => {
    const t = teclaDe(e);
    if (!digitando() && !['cima','baixo','esquerda','direita','ok','voltar'].includes(t || '') && !codigosRegistrados.has(e.keyCode)) {
      codigosRegistrados.add(e.keyCode);
      anotar('tecla.midia', { keyCode: e.keyCode, key: e.key });
    }
    if (interceptor && interceptor(t)) { e.preventDefault(); return; }
    if (!t) return;
    // abertura ainda cobrindo a tela (portas e kanji): a tecla do controle espera; despachar() (autoteste) passa
    if (aberturaCobre()) { e.preventDefault(); return; }
    // com o teclado da TV aberto, as teclas são do campo; só OK/Feito/Cancelar/Voltar fecham e devolvem o foco
    if (digitando()) {
      if (t === 'ok' || t === 'imeFeito' || t === 'imeCancelar' || (t === 'voltar' && e.keyCode !== 8)) {
        e.preventDefault();
        (document.activeElement as HTMLElement).blur();
        despachar(t === 'voltar' || t === 'imeCancelar' ? 'imeCancelar' : 'imeFeito', agoraDe(e));
      }
      return;
    }
    e.preventDefault();
    const hora = agoraDe(e);
    // tecla segurada: só as setas repetem, com freio (nucleo/repeticao.ts)
    if (!repetidor.baixar(e.keyCode, t, hora, performance.now(), e.repeat)) return;
    despachar(t, hora);
  });
  document.addEventListener('keyup', (e) => {
    repetidor.soltar(e.keyCode);
    const t = teclaDe(e);
    if (t && !digitando() && !aberturaCobre()) manipuladores[manipuladores.length - 1]?.soltou?.(t);
  });
  window.addEventListener('blur', () => repetidor.soltar());
}
