/* Ponteiro do Magic Remote (só LG). Com o ponteiro na tela, o OK do controle chega como clique, não como tecla. O app
   inteiro anda por setas; então o clique leva o foco até o item com as mesmas setas e aí aperta OK. Se não conseguir
   chegar, não aperta nada. A roda anda para cima e para baixo. */
import { aberturaCobre } from './abertura.ts';
import { despachar, digitando, interceptado } from './teclado.ts';
import type { Tecla } from './nucleo/teclas.ts';
import { rumos } from './nucleo/rumo.ts';

const ITENS = '.bib-poster, .bib-pilula, .cartao, .bt, .botao, .menu-item, .temp, .ep, .titulo-pessoa, .titulo-similar, .painel-op, .ajustes-linha, '
  + '.tecla, .perfil, .servidor-linha, .canal-programa, .canais-categorias span, .campo, .osd-botao';
// nestes o contorno vai só na arte (a caixa inclui o espaço do nome)
const ARTE: Record<string, string> = {
  '.bib-poster': 'img', '.cartao': '.img', '.ep': '.ep-img', '.perfil': '.perfil-foto', '.titulo-pessoa': '.pessoa-foto', '.titulo-similar': '.similar-img',
};
const PASSOS = 40;
const RODA_MS = 130;
const BORDA = 40;       // faixa da esquerda que abre o menu (ele fica recolhido, fora da tela)
const BORDA_MS = 150;

const caixa = (e: Element) => e.getBoundingClientRect();
const quadro = () => new Promise<void>(r => requestAnimationFrame(() => r()));

/** Item em foco na tela de cima (a de baixo continua montada, com o foco dela). */
function emFoco(): Element | null {
  const l = [...document.querySelectorAll('.foco, .focado')].filter(e => !e.closest('.oculto') && e.getClientRects().length);
  const visto = l.filter(e => {
    const r = caixa(e), no = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
    return !!no && e.contains(no);
  });
  return visto.pop() || l.pop() || null;
}

// espera a tela responder e a fila parar de andar (até 0,4 s)
async function assentar(alvo: Element) {
  const fim = performance.now() + 400;
  await quadro(); await quadro();
  for (let antes = caixa(alvo); performance.now() < fim;) {
    await quadro();
    const agora = caixa(alvo);
    if (Math.abs(agora.top - antes.top) < 1 && Math.abs(agora.left - antes.left) < 1) return;
    antes = agora;
  }
}

/** Leva o foco até o alvo com as setas; true = chegou. */
async function levar(alvo: Element): Promise<boolean> {
  for (let n = 0; n < PASSOS && alvo.isConnected; n++) {
    const foco = emFoco();
    if (!foco) return false;
    if (foco === alvo) return true;
    const a = caixa(foco), b = caixa(alvo);
    const trocaMenu = !!foco.closest('.menu') !== !!alvo.closest('.menu');
    let andou = false;
    for (const r of rumos(a, b, trocaMenu)) {
      despachar(r as Tecla);
      await assentar(alvo);
      const novo = emFoco();
      if (novo !== foco || (alvo.isConnected && Math.abs(caixa(alvo).top - b.top) + Math.abs(caixa(alvo).left - b.left) > 1)) { andou = true; break; }
    }
    if (!andou) return false;
  }
  return false;
}

export function iniciarPonteiro() {
  const estilo = document.createElement('style');
  // sem :is(), que só existe do Chromium 88 em diante (webOS 22 = 87); sombra em vez de outline: segue o canto redondo
  const seletor = ITENS.split(', ').map(i => `html.ponteiro ${i}:hover${ARTE[i] ? ' ' + ARTE[i] : ''}`).join(', ');
  estilo.textContent = `${seletor} { box-shadow: 0 0 0 4px var(--hs-tema-cor-acento); }
html.ponteiro .busca .cartao:hover { box-shadow: 0 0 0 4px var(--hs-tema-cor-acento); }
.inicio .menu.aberto { pointer-events: auto; }`;
  document.head.appendChild(estilo);
  const raiz = document.documentElement;
  let andando = false, okTecla = -1e9, roda = 0, borda = 0, x = 999;
  const ir = (alvo: Element, fim: (chegou: boolean) => void) => {
    andando = true;
    void levar(alvo).then(fim).finally(() => { andando = false; });
  };
  const abrirMenu = () => {
    borda = 0;
    const inicio = document.querySelector('.inicio:not(.oculto):not(.menu-aberto)'), item = inicio?.querySelector('.menu-item.ativo');
    if (!inicio || !item || x > BORDA || andando || digitando() || aberturaCobre() || !inicio.contains(document.elementFromPoint(x, 540))) return;
    ir(item, () => {});
  };

  document.addEventListener('keydown', (e) => { if (e.keyCode === 13) okTecla = performance.now(); raiz.classList.remove('ponteiro'); }, true);
  document.addEventListener('mousemove', (e) => {
    raiz.classList.add('ponteiro');
    x = e.clientX;
    if (x <= BORDA && !borda) borda = window.setTimeout(abrirMenu, BORDA_MS);
  });
  document.addEventListener('cursorStateChange', (e) => {
    const d = (e as CustomEvent<{ visibility?: boolean }>).detail;
    if (d && d.visibility === false) raiz.classList.remove('ponteiro');
  });
  // o navegador não pode focar o campo nem o botão sozinho: o foco é do app
  document.addEventListener('mousedown', (e) => e.preventDefault(), true);

  document.addEventListener('click', (e) => {
    const no = e.target as Element;
    if (no.closest?.('label')) e.preventDefault();   // o rótulo focaria o campo sozinho e mandaria um segundo clique
    if (!no.closest || aberturaCobre() || andando || performance.now() - okTecla < 300) return;
    if (interceptado('ok')) return;
    if (digitando()) { (document.activeElement as HTMLElement).blur(); despachar('imeFeito'); return; }
    if (no.closest('button')) return;   // esses já respondem ao clique
    if (no.closest('.inicio.menu-aberto') && !no.closest('.menu')) { despachar('direita'); return; }   // fora do menu: só fecha
    const alvo = no.closest(ITENS) || no.closest('.canal-linha')?.querySelector('.canal-programa.no-ar, .canal-programa') || null;
    if (!alvo) {
      if (no.closest('.player') && !no.closest('[role="dialog"]')) despachar('ok');   // vídeo, "Pular abertura", próximo
      return;
    }
    ir(alvo, chegou => { if (chegou) despachar('ok'); });
  });

  document.addEventListener('wheel', (e) => {
    const t = performance.now();
    if (!e.deltaY || andando || digitando() || aberturaCobre() || t - roda < RODA_MS) return;
    roda = t;
    const d: Tecla = e.deltaY > 0 ? 'baixo' : 'cima';
    if (!interceptado(d)) despachar(d);
  }, { passive: true });
}
