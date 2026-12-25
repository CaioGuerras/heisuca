/* Início: alto e janela fixos, foco no DOM. */
import { useEffect, useLayoutEffect, useRef, useState } from 'preact/hooks';
import type { Fileira, FormatoCapa, Item, Sessao } from '../jf.ts';
import { alvoAssistir, favoritar, pode, fundo, logo, quadro } from '../jf.ts';
import { acionarMenu, alvoDoCartao, criarFoco, mover, voltarAoComeco } from '../nucleo/foco.ts';
import { deslocTrilho, janela, janelaX } from '../nucleo/rolagem.ts';
import { contextoContinuar, legendaCartao, metaDestaque, nomeDestaque, progresso } from '../nucleo/destaque.ts';
import type { Tecla } from '../nucleo/teclas.ts';
import { despachar, ouvir, pilhaVoltar } from '../teclado.ts';
import { comecar, enviar, terminar, type Resumo } from '../medidas.ts';
import { CASOS, PROVA_GRADE, aplicarCaso, provaAtual } from '../prova-grade.ts';
import { Icone } from '../comp/icone.tsx';
import { PopupSair } from '../comp/popup-sair.tsx';
import { useFocoLembrado } from './casca.tsx';
import { iniciarRoteiro } from '../roteiro.ts';
import { ferramentas } from '../ferramentas.ts';
import { aparecerTexto } from '../comp/troca-texto.ts';
import { Fundo } from '../comp/fundo.tsx';
import { GEOMETRIA } from '../nucleo/visual.ts';
import { medirLogo, alinharLogo } from '../comp/marca-obra.tsx';
import type { Prova } from '../diagnostico.ts';
import { TUDO } from '@site/telas/explorar.ts';
import { legendaBiblioteca, titulos } from '../nucleo/biblioteca.ts';
import type { Rota } from '../rotas.ts';

// Vermelha: Busca; verde: Perfis; amarela: Teste completo (só com as ferramentas de teste ligadas); azul: Medidas.
type ItemMenu = 'bibliotecas' | 'canais' | 'inicio' | 'busca' | 'perfis' | 'servidores' | 'ajustes' | 'player' | 'autoteste' | 'medidas' | 'roteiro';
const MENU: { id: ItemMenu; rotulo: string; icone: string }[] = [
  { id: 'perfis', rotulo: 'Perfil', icone: 'perfis' },
  { id: 'busca', rotulo: 'Busca', icone: 'busca' },
  { id: 'inicio', rotulo: 'Início', icone: 'casa' },
  { id: 'bibliotecas', rotulo: 'Bibliotecas', icone: 'grade' },
  { id: 'canais', rotulo: 'Canais', icone: 'tv' },
  { id: 'servidores', rotulo: 'Servidores', icone: 'servidores' },
  { id: 'ajustes', rotulo: 'Ajustes', icone: 'ajustes' },
];

// medidas na base 1920×1080 (iguais às do CSS)
const PASSO_A = 424;          // cartão 384 + vão 40
const VIS_L = 1920 - 192;    // o trilho começa em x 96
const ALT_A = 378;          // trilho 68 + arte 216 + margem 16 + nome 64 + folga 14
const RAPIDO_MS = 180;
interface Props {
  sessao: Sessao; fileiras: Fileira[]; oculto: boolean; semImagens: boolean; aoAbrir(r: Rota): void;
}

const nomeCompleto = (it: Item) => it.SeriesName ? `${it.SeriesName} · ${it.Name}` : it.Name;

export function Inicio({ sessao, fileiras, oculto, semImagens, aoAbrir }: Props) {
  const PASSO = PASSO_A, ALT = ALT_A;
  const VIS_ALT = 1080 - GEOMETRIA.inicioFilas;
  const BOTOES = pode(sessao, 'favoritos') ? 3 : 2;
  const arte = useRef<((url: string) => void) | null>(null);
  const menuDisponivel = MENU.filter(m => m.id !== 'canais' || pode(sessao, 'tvaovivo'));
  const n = fileiras.length;
  const tamanhos = fileiras.map(f => f.itens.length + (f.bibliotecaId ? 1 : 0));
  // remontado (sessão de volta, fileiras recarregadas com o mesmo formato): retoma o foco de antes
  const foco = useFocoLembrado('inicio', () => criarFoco(n, BOTOES),
    v => v.memoria.length === n && v.fileira < n && typeof v.botao === 'number');
  const raiz = useRef<HTMLDivElement>(null);
  const filas = useRef<HTMLDivElement>(null);
  const menu = useRef<HTMLElement>(null);
  const titulo = useRef<HTMLSpanElement>(null);
  const aviso = useRef<HTMLDivElement>(null);
  const botoes = useRef<HTMLDivElement>(null);
  const info = useRef<HTMLDivElement>(null);
  const infoLogo = useRef<HTMLImageElement>(null);
  const infoNome = useRef<HTMLHeadingElement>(null);
  const infoMeta = useRef<HTMLSpanElement>(null);
  const infoSinopse = useRef<HTMLParagraphElement>(null);
  const rotuloAssistir = useRef<HTMLSpanElement>(null);
  const noVerTudo = useRef(false);
  const dica = useRef<HTMLSpanElement>(null);
  const anterior = useRef<Element | null>(null);
  const filaAtiva = useRef(-1);
  const [jan, setJan] = useState<[number, number]>(() => janela(Math.max(0, foco.current.fileira) * ALT, ALT, n, VIS_ALT));
  const janRef = useRef(jan);
  const [popup, setPopup] = useState(false);
  const [formato, setFormato] = useState<FormatoCapa>('Webp');
  // janela de colunas com <img> de cada fileira desenhada; muda de bloco em bloco
  const colJan = useRef<Record<number, [number, number]>>({});
  const [, redesenhar] = useState(0);
  const auto = useRef<{ timer: number; fim: number; troca: number; dir: 1 | -1; vert: 1 | -1; aoFim?: (r: Resumo | null) => void } | null>(null);
  // Item mostrado; o fundo controla seus próprios pedidos.
  const atual = useRef<Item | null>(null);
  const semImg = useRef(semImagens);
  semImg.current = semImagens;

  const dx = (f: number, c: number) => deslocTrilho(c, PASSO, tamanhos[f], VIS_L);
  const jx = (f: number, c: number) => janelaX(dx(f, c), PASSO, tamanhos[f], VIS_L);
  // fila que fica na altura das filas: a do foco na grade; no destaque (ou no menu aberto dele), a primeira
  const filaNoTopo = () => {
    const e = foco.current;
    return e.zona === 'grade' || (e.zona === 'menu' && e.volta === 'grade') ? e.fileira : 0;
  };

  /** Põe os textos e o logo do item na info do destaque (sem animação). */
  function preencher(it: Item | null) {
    const m = it ? metaDestaque(it) : { classificacao: '', texto: '' };
    const lg = it && !semImg.current ? logo(sessao, it, 500) : '';
    if (infoLogo.current && infoNome.current) {
      infoNome.current.textContent = it ? nomeDestaque(it) : '';
      infoNome.current.style.fontSize = (it ? nomeDestaque(it).length : 0) > 26 ? '40px' : '52px';
      if (lg) {
        infoLogo.current.crossOrigin = 'anonymous';
        infoLogo.current.src = lg;
        infoLogo.current.style.display = 'none';
        infoNome.current.style.display = '';
      } else {
        infoLogo.current.removeAttribute('src');
        infoLogo.current.style.display = 'none';
        infoNome.current.style.display = '';
      }
    }
    if (infoMeta.current) {
      while (infoMeta.current.firstChild) infoMeta.current.removeChild(infoMeta.current.firstChild);
      for (const parte of m.texto.split(' · ').filter(Boolean)) {
        const span = document.createElement('span');
        if (m.classificacao && parte === m.classificacao) {
          const b = document.createElement('b'); b.textContent = parte; span.appendChild(b);
        } else span.textContent = parte;
        infoMeta.current.appendChild(span);
      }
    }
    if (listaRotulo.current) listaRotulo.current.textContent = it?.UserData?.IsFavorite ? 'Na minha lista' : 'Minha lista';
    if (infoSinopse.current) infoSinopse.current.textContent = (it && it.Overview) || 'Sinopse não disponível.';
    if (rotuloAssistir.current) rotuloAssistir.current.textContent = it && it.UserData?.PlaybackPositionTicks ? 'Continuar' : 'Assistir';
  }

  function trocarDestaque(it: Item | null, imediato: boolean) {
    atual.current = it;
    preencher(it);
    if (!imediato) aparecerTexto(info.current);
    arte.current?.(it && !semImg.current ? fundo(sessao, it, 1280) : '');
  }
  function agendarDestaque(it: Item) {
    if (it !== atual.current) trocarDestaque(it, false);
  }

  function aplicar(rapido: boolean) {
    const e = foco.current;
    const r = raiz.current;
    if (!r || !filas.current || !menu.current) return;
    r.classList.toggle('rapido', rapido);
    const aberto = e.zona === 'menu';
    const nosCards = e.zona === 'grade' || (aberto && e.volta === 'grade');
    // Só escreve a classe ao cruzar zonas; andar dentro das filas não reinicia a troca de opacidade.
    if (r.classList.contains('nos-cards') !== nosCards) r.classList.toggle('nos-cards', nosCards);
    menu.current.classList.toggle('aberto', aberto);
    r.classList.toggle('menu-aberto', aberto);
    const itensMenu = menu.current.children;
    for (let i = 0; i < itensMenu.length; i++) itensMenu[i].classList.toggle('foco', aberto && i === e.menu);
    if (botoes.current) {
      const bs = botoes.current.children;
      for (let i = 0; i < bs.length; i++) bs[i].classList.toggle('foco', e.zona === 'destaque' && i === e.botao);
    }
    const novo = e.zona === 'grade' ? r.querySelector(`[data-k="${e.fileira}-${e.coluna}"]`) : null;
    if (anterior.current !== novo) {
      if (anterior.current) anterior.current.classList.remove('foco');
      if (novo) novo.classList.add('foco');
      anterior.current = novo;
    }
    const k = filaNoTopo();
    filas.current.style.transform = `translate3d(0,${-k * ALT}px,0)`;
    const ativa = e.zona === 'grade' ? e.fileira : -1;
    const secoes = filas.current.children;
    for (let i = 0; i < secoes.length; i++) {
      const f = Number((secoes[i] as HTMLElement).dataset.f);
      secoes[i].classList.toggle('acima', f < k);
      secoes[i].classList.toggle('ativa', f === ativa);
    }
    filaAtiva.current = ativa;
    if (e.zona === 'grade') {
      const tr = r.querySelector<HTMLElement>(`[data-trilho="${e.fileira}"]`);
      if (tr) tr.style.transform = `translate3d(${-dx(e.fileira, e.coluna)}px,0,0)`;
      const cj = jx(e.fileira, e.coluna);
      const antes = colJan.current[e.fileira];
      if (antes && (antes[0] !== cj[0] || antes[1] !== cj[1])) redesenhar(v => v + 1);
    }
    const fil = e.zona === 'grade' ? fileiras[e.fileira] : undefined;
    const verTudo = !!fil?.bibliotecaId && e.coluna === fil.itens.length;
    r.classList.toggle('no-ver-tudo', verTudo);
    if (noVerTudo.current && !verTudo) preencher(atual.current);
    noVerTudo.current = verTudo;
    if (dica.current) dica.current.textContent = verTudo ? 'Ver tudo' : 'Mais informações';
    if (verTudo && fil) {
      if (infoLogo.current) { infoLogo.current.removeAttribute('src'); infoLogo.current.style.display = 'none'; }
      if (infoNome.current) { infoNome.current.style.display = ''; infoNome.current.style.fontSize = '52px'; infoNome.current.textContent = fil.titulo; }
      if (infoMeta.current) infoMeta.current.textContent = fil.total === undefined ? '' : titulos(fil.total);
      if (infoSinopse.current) infoSinopse.current.textContent = 'A biblioteca inteira em pôsteres, com ordem e filtro.';
    }
    const it = fil?.itens[e.coluna];
    if (it) agendarDestaque(it);
    if (titulo.current) {
      titulo.current.textContent = verTudo ? `Ver tudo · ${fil!.titulo}` : it ? nomeCompleto(it)
        : e.zona === 'menu' ? menuDisponivel[e.menu].rotulo : atual.current ? nomeCompleto(atual.current) : '';
    }
    const j = janela(k * ALT, ALT, n, VIS_ALT);
    if (j[0] !== janRef.current[0] || j[1] !== janRef.current[1]) { janRef.current = j; setJan(j); }
  }

  // depois de redesenhar a janela, as filas e os cartões novos ganham foco e posição
  useLayoutEffect(() => { anterior.current = null; aplicar(false); });
  // O Preact reescreve o class da raiz quando muda "oculto" (volta do player/Detalhes) e apagaria as classes
  // postas à mão; repõe a cada render.
  useLayoutEffect(() => {
    const r = raiz.current;
    if (!r) return;
    const e = foco.current;
    const aberto = e.zona === 'menu';
    const nosCards = e.zona === 'grade' || (aberto && e.volta === 'grade');
    if (r.classList.contains('nos-cards') !== nosCards) r.classList.toggle('nos-cards', nosCards);
    if (r.classList.contains('menu-aberto') !== aberto) r.classList.toggle('menu-aberto', aberto);
  });

  // destaque inicial (o 1º item da 1ª fila com cartão) e, na volta do player, as imagens de novo
  useLayoutEffect(() => {
    if (semImagens) {
      arte.current?.('');
      if (infoLogo.current) infoLogo.current.removeAttribute('src');
      return;
    }
    const e = foco.current;
    const primeiro = fileiras.find(f => f.itens.length > 0);
    const it = atual.current
      || (e.zona === 'grade' ? fileiras[e.fileira]?.itens[e.coluna] : null)
      || (primeiro ? primeiro.itens[0] : null);
    trocarDestaque(it || null, true);
    aplicar(false);
  }, [semImagens, formato]);

  /** `completo`: o tempo acabou (só então a prova da grade segue para o próximo caso; tecla do controle a interrompe). */
  function pararAutoteste(completo = false): Resumo | null {
    if (!auto.current) return null;
    clearInterval(auto.current.timer);
    const aoFim = auto.current.aoFim;
    auto.current = null;
    const r = terminar();
    if (aoFim) { if (completo) aoFim(r); else provaInterrompida(); return r; }
    setFormato('Webp');
    if (aviso.current) aviso.current.textContent = r
      ? `Autoteste: ${r.fpsMedio} fps em média, mínimo ${r.fpsMin}, ${r.longos} quadros longos, tecla→quadro ${r.latMediaMs} ms (p95 ${r.latP95Ms})`
      : '';
    return r;
  }

  /** Autoteste da grade (menu): 2 min rolando como tecla segurada (uma tecla a cada 120 ms), fileira por fileira, ida e volta. */
  /** `caso` (prova da grade): uma fase só, em WebP, com o nome do caso; `aoFim` recebe o resumo. */
  function autoteste(caso?: { nome: string; segundos: number; aoFim(r: Resumo | null): void }) {
    if (auto.current) { pararAutoteste(); return; }
    const q = Number(new URLSearchParams(location.search).get('autoteste'));
    const segundos = caso ? caso.segundos : q > 0 ? q : 120;
    // duas fases de metade do tempo: imagens WebP e depois JPEG, cada uma com a memória do começo e do fim
    const metade = caso ? segundos : Math.round(segundos / 2);
    setFormato('Webp');
    comecar(caso ? caso.nome : `grade webp ${metade} s`);
    const a = { timer: 0, fim: performance.now() + segundos * 1000, troca: caso ? 0 : performance.now() + metade * 1000,
      dir: 1 as 1 | -1, vert: 1 as 1 | -1, aoFim: caso ? caso.aoFim : undefined };
    auto.current = a;
    a.timer = window.setInterval(() => {
      const agora = performance.now();
      if (agora >= a.fim) { pararAutoteste(true); return; }
      if (a.troca && agora >= a.troca) { a.troca = 0; terminar(); setFormato('Jpg'); comecar(`grade jpg ${segundos - metade} s`); }
      if (aviso.current) aviso.current.textContent = a.aoFim
        ? `Prova da grade, caso ${prova.current.i} de ${CASOS.length} (${provaAtual.caso}): faltam ${Math.ceil((a.fim - agora) / 1000)} s`
        : `Autoteste rolando: faltam ${Math.ceil((a.fim - agora) / 1000)} s (OK ou Voltar para)`;
      const e = foco.current;
      if (e.zona === 'destaque') { despachar('baixo'); return; }
      if (e.zona !== 'grade') { despachar('direita'); return; }
      const fim = a.dir > 0 ? e.coluna >= tamanhos[e.fileira] - 1 : e.coluna <= 0;
      if (!fim) { despachar(a.dir > 0 ? 'direita' : 'esquerda'); return; }
      const proxima = e.fileira + a.vert;
      if (proxima < 0 || proxima >= n) a.vert = a.vert > 0 ? -1 : 1;
      a.dir = a.dir > 0 ? -1 : 1;
      despachar(a.vert > 0 ? 'baixo' : 'cima');
    }, 120);
  }

  // Prova da grade (só no pacote de prova): os casos rodam em sequência, cada um do mesmo ponto de partida
  const prova = useRef({ i: 0, feitos: [] as { caso: string; fps: number; p5: number; longos: number; pior: number; tecla: number }[] });
  function provaCaso(i: number) {
    const c = CASOS[i];
    if (!c) {
      aplicarCaso(null);
      redesenhar(v => v + 1);
      const fim = prova.current.feitos;
      enviar('grade.fim', fim);
      if (aviso.current) aviso.current.textContent = 'Prova da grade terminou: ' + fim.filter(f => f.caso !== 'aquecimento')
        .map(f => `${f.caso} ${f.fps}`).join(' · ');
      return;
    }
    prova.current.i = i + 1;
    aplicarCaso(c);
    // mesmo ponto de partida em todo caso: destaque, 1ª fila, colunas no começo
    foco.current = criarFoco(n, BOTOES);
    anterior.current = null;
    redesenhar(v => v + 1);
    aplicar(false);
    if (aviso.current) aviso.current.textContent = `Prova da grade, caso ${i + 1} de ${CASOS.length}: ${c.descricao}`;
    const q = Number(new URLSearchParams(location.search).get('autoteste'));
    window.setTimeout(() => autoteste({
      nome: `grade ${c.id}`, segundos: q > 0 ? q : 20,
      aoFim: (r) => {
        if (r) {
          enviar(`grade.${c.id}`, r);
          prova.current.feitos.push({ caso: c.id, fps: r.fpsMedio, p5: r.fpsP5, longos: r.longos, pior: r.piorQuadroMs, tecla: r.latMediaMs });
        }
        window.setTimeout(() => provaCaso(i + 1), 2500);
      },
    }), 3000);
  }
  function provaInterrompida() {
    aplicarCaso(null);
    redesenhar(v => v + 1);
    enviar('grade.parada', { caso: provaAtual.caso || CASOS[prova.current.i - 1]?.id, feitos: prova.current.feitos.length });
    if (aviso.current) aviso.current.textContent = 'Prova da grade parada pelo controle. Feche e abra o app para recomeçar.';
  }
  useEffect(() => {
    if (!PROVA_GRADE || oculto || !n || prova.current.i) return;
    prova.current.i = -1;
    const t = window.setTimeout(() => provaCaso(0), 4000);
    return () => { clearTimeout(t); if (prova.current.i === -1) prova.current.i = 0; };
  }, [oculto, n]);

  /** Item do menu ou tecla colorida: as duas entradas fazem exatamente o mesmo. */
  function acionar(id: ItemMenu) {
    foco.current = acionarMenu(foco.current);
    aplicar(false);
    if (id === 'inicio') return;
    if (id === 'bibliotecas') { aoAbrir({ tela: 'biblioteca', chave: TUDO }); return; }
    if (id === 'autoteste') { autoteste(); return; }
    if (id === 'roteiro') { void iniciarRoteiro(); return; }
    aoAbrir({ tela: id });
  }

  const listaRotulo = useRef<HTMLSpanElement>(null);
  const listaOcupada = useRef(false);
  async function minhaLista(it: Item) {
    if (!pode(sessao, 'favoritos')) { abrirTitulo(it); return; }
    if (listaOcupada.current) return;
    listaOcupada.current = true;
    const sim = !it.UserData?.IsFavorite;
    try {
      await favoritar(sessao, it.Id, sim);
      it.UserData = { ...it.UserData, IsFavorite: sim };
      if (atual.current?.Id === it.Id && listaRotulo.current) listaRotulo.current.textContent = sim ? 'Na minha lista' : 'Minha lista';
    } catch { if (aviso.current) aviso.current.textContent = 'Não deu para alterar a lista. Tente novamente.'; }
    finally { listaOcupada.current = false; }
  }

  const abrirTitulo = (it: Item) => aoAbrir({ tela: 'titulo', chave: it.Id, nome: nomeCompleto(it), tipo: it.Type });

  /** Play resolve série/temporada e preserva a posição do episódio. */
  const resolvendoPlay = useRef(false);
  const telaAtiva = useRef(!oculto);
  telaAtiva.current = !oculto;
  useEffect(() => () => { telaAtiva.current = false; }, []);
  async function assistir(it: Item) {
    if (resolvendoPlay.current) return;
    resolvendoPlay.current = true;
    try {
      const alvo = await alvoAssistir(sessao, it);
      if (!telaAtiva.current) return;
      if (alvo) aoAbrir({ tela: 'player', chave: alvo.Id, inicio: alvo.UserData?.PlaybackPositionTicks || undefined });
      else if (aviso.current) aviso.current.textContent = 'Nenhum episódio disponível para assistir.';
    } catch { if (aviso.current) aviso.current.textContent = 'Não deu para buscar o episódio. Tente novamente.'; }
    finally { resolvendoPlay.current = false; }
  }

  useEffect(() => {
    if (oculto || popup) return;
    return ouvir((t: Tecla, intervalo: number) => {
      const e = foco.current;
      const rapido = intervalo < RAPIDO_MS;
      if (t === 'cima' || t === 'baixo' || t === 'esquerda' || t === 'direita') {
        if (mover(e, t, tamanhos, menuDisponivel.length, BOTOES)) aplicar(rapido);
        return;
      }
      // o autoteste só despacha setas: qualquer outra tecla vinda do controle para o teste (e não faz mais nada)
      if (auto.current) { pararAutoteste(); return; }
      if (t === 'vermelha') { acionar('busca'); return; }
      if (t === 'verde') { acionar('perfis'); return; }
      if (t === 'azul') { acionar('medidas'); return; }
      if (t === 'amarela' && ferramentas.ligadas) { acionar('roteiro'); return; }
      if ((t === 'tocar' || t === 'tocarPausar') && e.zona !== 'menu') {
        const it = e.zona === 'destaque' ? atual.current : fileiras[e.fileira]?.itens[e.coluna];
        if (it) assistir(it);
        return;
      }
      if (t === 'ok') {
        if (e.zona === 'menu') {
          const id = menuDisponivel[e.menu].id;
          if (id === 'inicio') { mover(e, 'direita', tamanhos, menuDisponivel.length, BOTOES); aplicar(false); return; }
          acionar(id);
          return;
        }
        if (e.zona === 'destaque') {
          const it = atual.current;
          if (it) { if (e.botao === 0) assistir(it); else if (e.botao === 1 && pode(sessao, 'favoritos')) void minhaLista(it); else abrirTitulo(it); }
          return;
        }
        const fil = fileiras[e.fileira];
        const alvo = fil && alvoDoCartao(fil, e.coluna);
        if (alvo?.tipo === 'ver-tudo') aoAbrir({ tela: 'biblioteca', chave: alvo.chave });
        else if (alvo?.tipo === 'item') abrirTitulo(alvo.item);
        return;
      }
      if (t === 'voltar') {
        if (voltarAoComeco(e, tamanhos, BOTOES)) aplicar(false);
        else setPopup(true);
      }
    });
  }, [oculto, popup, formato]);

  useEffect(() => () => { if (auto.current) clearInterval(auto.current.timer); }, []);

  useEffect(() => {
    const abrir = (evento: Event) => { if (ferramentas.ligadas) acionar((evento as CustomEvent<Prova>).detail); };
    window.addEventListener('heisuca-diagnostico', abrir);
    return () => window.removeEventListener('heisuca-diagnostico', abrir);
  }, [fileiras]);

  // ?roteiro=1 (bancada): o Teste completo começa sozinho, uma vez, quando o Início aparece
  useEffect(() => {
    if (!ferramentas.ligadas) return;
    if (new URLSearchParams(location.search).get('roteiro') !== '1') return;
    const t = setTimeout(() => { void iniciarRoteiro(); }, 1500);
    return () => clearTimeout(t);
  }, []);

  const linhas = [];
  for (let f = jan[0]; f <= jan[1]; f++) {
    const fil = fileiras[f];
    if (!fil.itens.length) continue;
    const col = foco.current.memoria[f] ?? 0;
    const cj = jx(f, col);
    colJan.current[f] = cj;
    linhas.push(
      <section class="fila" key={f} data-f={f}
        style={PROVA_GRADE && provaAtual.caso === 'filas-2d' ? { top: `${f * ALT}px`, transform: 'none' } : { transform: `translate3d(0,${f * ALT}px,0)` }}>
        <h2>{fil.titulo}</h2>
        <div class="trilho" data-trilho={f} style={{ transform: `translate3d(${-dx(f, col)}px,0,0)` }}>
          {fil.itens.map((it, c) => {
            const comImg = !semImagens && c >= cj[0] && c <= cj[1];
            const src = comImg ? quadro(sessao, it, formato) : '';
            const p = progresso(it);
            return (
              <div class="cartao" aria-label={legendaCartao(it)} data-k={`${f}-${c}`} key={it.Id + c}>
                <div class="img">
                  {src ? <img class="quadro" src={src} alt="" decoding="async" /> : comImg ? <span class="cartao-sem-arte"><Icone nome="tocar" /></span> : null}
                  {p > 0 && <div class="barra"><i style={{ transform: `scaleX(${p})` }} /></div>}
                </div>
                <div class="leg" title={legendaCartao(it)}>{nomeDestaque(it)}{contextoContinuar(it) && <div>{contextoContinuar(it)}</div>}</div>
              </div>
            );
          })}
          {fil.bibliotecaId && <div class="cartao cartao-ver-tudo" data-k={`${f}-${fil.itens.length}`} aria-label={`Ver tudo: ${legendaBiblioteca(fil)}`}>
            <div class="img"><Icone nome="grade" /><span>Ver tudo</span></div>
            <div class="leg">{legendaBiblioteca(fil)}</div>
          </div>}
        </div>
      </section>,
    );
  }

  return (
    <div class={'inicio' + (oculto ? ' oculto' : '')} ref={raiz}>
      <div class="heroi">
        <Fundo marca url="" controle={arte} suspenso={semImagens || oculto} />
        <div class="info" ref={info}>
          <img class="info-logo" ref={infoLogo} alt="" crossOrigin="anonymous" style={{ display: 'none' }} onLoad={e => {
            const img = e.currentTarget;
            if (noVerTudo.current) { img.style.display = 'none'; return; }
            const legivel = medirLogo(img);
            alinharLogo(img, 500, 140, 162);
            img.style.display = legivel ? '' : 'none';
            if (infoNome.current) infoNome.current.style.display = legivel ? 'none' : '';
          }} onError={e => {
            const img = e.currentTarget;
            const url = img.src;
            if (img.crossOrigin) { img.removeAttribute('crossorigin'); img.src = url; }
            else { img.style.display = 'none'; if (infoNome.current) infoNome.current.style.display = ''; }
          }} />
          <h1 class="info-nome" ref={infoNome} />
          <div class="meta"><span ref={infoMeta} /></div>
          <p class="sinopse" ref={infoSinopse} />
        </div>
        <div class="inicio-acoes">
          <div class="botoes" ref={botoes}>
            <div class="bt cheio"><i class="play" /><span ref={rotuloAssistir}>Assistir</span></div>
            {pode(sessao, 'favoritos') && <div class="bt redondo"><Icone nome="mais" /><span class="rotulo-foco" ref={listaRotulo}>Minha lista</span></div>}
            <div class="bt redondo"><Icone nome="info" /><span class="rotulo-foco">Detalhes</span></div>
          </div>
          <div class="dica" aria-hidden="true">
            <span><kbd>OK</kbd><span ref={dica}>Mais informações</span></span>
            <span><kbd><Icone nome="tocar" /><Icone nome="pausar" /></kbd>Assistir</span>
          </div>
        </div>
      </div>
      <div class="filas-janela"><div class="filas" ref={filas}>{linhas}</div></div>
      <nav class="menu" ref={menu}>
        {menuDisponivel.map((m) => (
          <div class={'menu-item' + (m.id === 'inicio' ? ' ativo' : '')} key={m.id} data-menu={m.id}>
            {m.id === 'perfis' ? <div class="menu-avatar">{!semImagens && sessao.fotoTag ? <img src={`${sessao.servidor}/Users/${encodeURIComponent(sessao.usuarioId)}/Images/Primary?tag=${encodeURIComponent(sessao.fotoTag)}&width=64`} alt="" /> : <span>{sessao.nome.trim().slice(0, 1).toUpperCase() || '?'}</span>}</div> : <Icone nome={m.icone} />}<span class="menu-rotulo">{m.id === 'perfis' ? sessao.nome : m.rotulo}</span>
          </div>
        ))}
      </nav>
      <div class="inicio-marca">HEISUCA</div>
      <div class="inicio-aviso topo-aviso" ref={aviso}></div>
      <span class="topo-titulo" ref={titulo} />
      {popup && <PopupSair aoFechar={() => setPopup(false)} />}
    </div>
  );
}

export { pilhaVoltar };
