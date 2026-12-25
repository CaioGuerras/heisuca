/* Tela da Busca (etapa 2): teclado na tela à esquerda, grade de pôsteres à direita. O foco e o texto são o estado de
   nucleo/busca.ts, lembrado ao fechar (reabrir a Busca mostra a última procura). O servidor só é chamado 350 ms
   depois da última tecla; resposta de um termo velho é descartada. A grade só põe no DOM as linhas da janela. */
import { EstadoTela } from '../comp/estado.tsx';
import { useEffect, useRef, useState } from 'preact/hooks';
import type { Fileira, Item, Sessao } from '../jf.ts';
import { buscarAcervo, capa } from '../jf.ts';
import {
  COLS_RES, TECLADO, criarFocoBusca, digitar, moverBusca, teclaEm, termoBusca, type FocoBusca,
} from '../nucleo/busca.ts';
import { janela } from '../nucleo/rolagem.ts';
import type { Rota } from '../rotas.ts';
import { useFocoLembrado, useTela, type PropsTela } from './casca.tsx';

// medidas na base 1920×1080 (iguais às do CSS)
const TECLA = 76, RES_L = 272, RES_A = 392, VIS_A = 848, ESPERA = 350;

interface Props extends PropsTela { sessao: Sessao; descoberta?: Fileira; aoServidores?(): void; aoAbrir(r: Rota): void }
type Estado = 'curto' | 'buscando' | 'pronto' | 'erro';

const tipo = (i: Item) => (i.Type === 'Series' ? 'Série' : i.Type === 'Movie' ? 'Filme' : '');

export function Busca(p: Props) {
  const { sessao } = p;
  const foco = useFocoLembrado<FocoBusca>('busca', criarFocoBusca);
  const f = foco.current;
  const [tentativa, setTentativa] = useState(0);
  const [termo, setTermo] = useState(() => termoBusca(f.texto));
  const [res, setRes] = useState<Item[]>(p.descoberta?.itens || []);
  const [estado, setEstado] = useState<Estado>(termo ? 'buscando' : 'curto');
  const [, redesenhar] = useState(0);
  const pedido = useRef(0);

  useEffect(() => {
    const n = ++pedido.current;
    if (!termo) { setRes(p.descoberta?.itens || []); setEstado('curto'); if (!p.descoberta?.itens.length && f.zona === 'resultados') f.zona = 'teclado'; return; }
    setEstado('buscando');
    const t = setTimeout(() => {
      buscarAcervo(sessao, termo).then((l) => {
        if (n !== pedido.current) return;
        const lista = (l || []).filter(x => x.Type === 'Movie' || x.Type === 'Series');
        if (f.res >= lista.length) f.res = Math.max(0, lista.length - 1);
        if (!lista.length && f.zona === 'resultados') f.zona = 'teclado';
        setRes(lista); setEstado('pronto');
      }, () => {
        if (n !== pedido.current) return;
        setRes([]); setEstado('erro');
        if (f.zona === 'resultados') f.zona = 'teclado';
      });
    }, ESPERA);
    // Fechar a Busca (ou mudar o termo) invalida o pedido em voo: a resposta velha não mexe no foco lembrado,
    // que a Busca reaberta já está usando.
    return () => { clearTimeout(t); pedido.current++; };
  }, [termo, tentativa]);

  function tecla(v: string) {
    const novo = digitar(f.texto, v);
    if (novo === f.texto) return;
    f.texto = novo;
    const t = termoBusca(novo);
    if (t !== termo) f.res = 0;   // termo novo: foco no primeiro resultado; reaberta, vale o lembrado
    setTermo(t);
    redesenhar(x => x + 1);
  }

  useTela({ ...p, oculto: p.oculto || estado === 'erro' }, (t) => {
    if (t === 'cima' || t === 'baixo' || t === 'esquerda' || t === 'direita') {
      if (moverBusca(f, t, estado === 'pronto' || estado === 'curto' ? res.length : 0)) redesenhar(x => x + 1);
      return;
    }
    if (t !== 'ok') return;
    if (f.zona === 'teclado') { tecla(TECLADO[f.linha][teclaEm(f.linha, f.x)].v); return; }
    const it = res[f.res];
    if (it) p.aoAbrir({ tela: 'titulo', chave: it.Id, nome: it.Name, tipo: it.Type });
  });

  // ---- teclado ----
  const noTeclado = f.zona === 'teclado';
  const teclaFoco = noTeclado ? teclaEm(f.linha, f.x) : -1;
  const teclas = [];
  for (let l = 0; l < TECLADO.length; l++) {
    for (let i = 0; i < TECLADO[l].length; i++) {
      const k = TECLADO[l][i];
      const larga = k.l > 1;
      teclas.push(
        <div key={`${l}-${i}`} class={'tecla' + (larga ? ' larga' : '') + (noTeclado && l === f.linha && i === teclaFoco ? ' foco' : '')}
          style={{ left: `${k.x * TECLA}px`, top: `${l * TECLA}px`, width: `${k.l * TECLA - 8}px` }}>{k.rotulo}</div>,
      );
    }
  }

  // ---- resultados ----
  const linhas = Math.ceil(res.length / COLS_RES);
  const focoLinha = Math.floor(f.res / COLS_RES);
  const dY = focoLinha * RES_A;
  const [l0, l1] = linhas ? janela(dY, RES_A, linhas, VIS_A) : [0, -1];
  const cartoes = [];
  for (let i = l0 * COLS_RES; i <= Math.min(res.length - 1, (l1 + 1) * COLS_RES - 1); i++) {
    const it = res[i];
    const src = capa(sessao, it);
    cartoes.push(
      <div key={it.Id} class={'cartao' + (f.zona === 'resultados' && i === f.res ? ' foco' : '')}
        style={{ left: `${(i % COLS_RES) * RES_L}px`, top: `${Math.floor(i / COLS_RES) * RES_A}px` }}>
        {src ? <img src={src} alt="" decoding="async" /> : <span class="cartao-nome">{it.Name}</span>}
      </div>,
    );
  }

  const focado = f.zona === 'resultados' ? res[f.res] : null;
  const rotulo = focado ? [focado.Name, focado.ProductionYear ? String(focado.ProductionYear) : '', tipo(focado)].filter(Boolean).join('  ·  ')
    : estado === 'curto' ? (f.texto.trim() ? 'Mais uma letra para buscar' : p.descoberta?.titulo || 'Digite o nome de um filme ou série')
    : estado === 'buscando' ? 'Buscando…'
    : res.length ? 'Resultados'
    : `Nada encontrado para “${termo}”`;

  if (estado === 'erro') return <EstadoTela oculto={p.oculto} aoVoltar={p.aoFechar} texto="Não foi possível buscar os títulos." acoes={[
    {nome:'Tentar de novo',fazer:()=>setTentativa(n=>n+1)},
    {nome:p.aoServidores ? 'Trocar de servidor' : 'Voltar',fazer:p.aoServidores || p.aoFechar},
  ]} />;
  return (
    <div class={'tela busca' + (p.oculto ? ' oculto' : '')}>
      <div class="busca-teclado">
        <div class="busca-campo">
          <span class="busca-texto">{f.texto}</span><span class="busca-cursor" />
        </div>
        <div class="busca-teclas">{teclas}</div>
      </div>
      <div class={'busca-rotulo' + (focado ? ' item' : '')}>{rotulo}</div>
      <div class="busca-grade">
        <div class="busca-trilho" style={{ transform: `translate3d(0,${-dY}px,0)` }}>{cartoes}</div>
      </div>
    </div>
  );
}
