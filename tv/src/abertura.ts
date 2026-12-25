/* Abertura fusuma da Base v2 (DESIGN.md seção 6). O markup mora no index.html (1º quadro) e nasce parado (.espera)
   nas portas fechadas; o script do <body> já escolheu a cena curta (login salvo) ou a cheia (1º login).
   Aqui: soltar a cena quando fontes e imagens estão prontas (teto de 3 s, + 2 quadros), saber quando o nome
   assentou (a Início só monta depois disso, para não disputar quadro com a cena) e dissolver a cena em 400 ms.
   O estado do servidor (sem conexão, erro) aparece por cima dela pelas classes aviso/offline/erro. */
import papel from './estilo/img/papel06.png';
import selo from './estilo/img/selo_peq.svg';

/** Pausa no começo (prova 8 no QN85): o CSS segura a cena este tempo depois de solta (abertura.css, --seg). */
const PAUSA_MS = { cheia: 600, curta: 700 };
/** Do começo da cena (depois da pausa) até ela poder sair: na cheia o slogan termina de entrar em 7 s e fica 0,5 s
    para ser lido; na curta o slogan entra com o nome (até 1,7 s) e a cena espera os 2 s inteiros. */
const NOME_MS = { cheia: 7500, curta: 2000 };
const SAIDA_MS = 400;
const TETO_CARGA_MS = 3000;

type Fase = 'cena' | 'nome' | 'saindo' | 'fora';
let fase: Fase = 'fora';
let el: HTMLElement | null = null;
let nome: Promise<void> = Promise.resolve();
let fechando: Promise<void> | null = null;

const doisQuadros = () => new Promise<void>((r) => requestAnimationFrame(() => requestAnimationFrame(() => r())));
const movimentoReduzido = () => !!window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

function carga(): Promise<unknown> {
  const fontes = document.fonts
    ? Promise.all([
      document.fonts.load("400 28px 'Pretendard Variable'", 'O mundo pode esperar.'),
      document.fonts.load("600 29px 'Pretendard Variable'"),
      document.fonts.load("300 46px 'Sora HS'", 'HEISUCA'),
      document.fonts.load("800 132px 'Shippori HS'", '炳素華'),
    ].map((p) => p.catch(() => undefined)))
    : Promise.resolve();
  const imagens = [papel, selo].map((src) => {
    const i = new Image();
    i.src = src;
    return (i.decode ? i.decode() : Promise.resolve()).catch(() => undefined);
  });
  return Promise.race([Promise.all([fontes, ...imagens]), new Promise((r) => setTimeout(r, TETO_CARGA_MS))]);
}

/** Solta a cena quando fontes e imagens estão prontas. Sem o markup (testes), não faz nada. */
export function iniciarAbertura() {
  el = document.getElementById('abertura');
  if (!el) return;
  fase = 'cena';
  const curta = el.classList.contains('curta');
  nome = carga().then(doisQuadros).then(() => new Promise<void>((r) => {
    el?.classList.remove('espera');
    const falta = movimentoReduzido() ? 0 : (curta ? PAUSA_MS.curta + NOME_MS.curta : PAUSA_MS.cheia + NOME_MS.cheia);
    setTimeout(() => { if (fase === 'cena') fase = 'nome'; r(); }, falta);
  }));
}

/** A cena ainda cobre a tela inteira (portas, kanji, nome a caminho): o teclado real espera. */
export function aberturaCobre() { return fase === 'cena'; }

/** A abertura ainda está na tela (o app mostra os avisos por cima dela). */
export function aberturaAtiva() { return fase === 'cena' || fase === 'nome'; }

/** Resolve quando o nome HEISUCA assentou (na hora, sem abertura ou com movimento reduzido). */
export function esperarNome(): Promise<void> { return fase === 'cena' ? nome : Promise.resolve(); }

/** Estado do servidor por cima da cena: sem conexão (linha pulsa), erro (linha parada) ou nenhum. */
export function avisoAbertura(tipo: 'offline' | 'erro' | null) {
  if (!el) return;
  el.classList.toggle('aviso', tipo !== null);
  el.classList.toggle('offline', tipo === 'offline');
  el.classList.toggle('erro', tipo === 'erro');
}

/** Espera o nome, deixa o quadro de baixo pintar (2 quadros) e dissolve a cena em 400 ms. Idempotente. */
export function fecharAbertura(): Promise<void> {
  if (!el || fase === 'fora') return Promise.resolve();
  if (fechando) return fechando;
  const alvo = el;
  fechando = esperarNome().then(doisQuadros).then(() => new Promise<void>((r) => {
    fase = 'saindo';
    alvo.classList.add('sai');
    setTimeout(() => {
      fase = 'fora';
      alvo.parentNode?.removeChild(alvo);
      r();
    }, movimentoReduzido() ? 0 : SAIDA_MS);
  }));
  return fechando;
}
