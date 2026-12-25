import { useEffect, useLayoutEffect, useRef, useState } from 'preact/hooks';
import { TUDO, comparador, type Fonte } from '@site/telas/explorar.ts';
import { guardarOrdem, lerOrdem, ORDENS, type OrdemBiblioteca } from '@site/dados/ordem-biblioteca.ts';
import { bibliotecasDaTv, capa, paginaBiblioteca, type Item, type Sessao } from '../jf.ts';
import { EstadoTela } from '../comp/estado.tsx';
import { Icone } from '../comp/icone.tsx';
import {
  COLUNAS, PASSO_Y, PRAZO_PAGINA, comPrazo, criarFocoBiblioteca, deslocamento, esquerdaPoster, janelaBiblioteca, rolagemPilulas, juntarFontes,
  metaBiblioteca, milhar, moverBiblioteca, PaginacaoBiblioteca, titulos, voltarBiblioteca,
} from '../nucleo/biblioteca.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';
import type { Tecla } from '../nucleo/teclas.ts';
import type { Rota } from '../rotas.ts';
import { useFocoLembrado, useTela, type PropsTela } from './casca.tsx';

interface Props extends PropsTela {
  sessao: Sessao; chave: string; semImagens: boolean; aoAbrir(r: Rota): void; aoServidores(): void;
}
const ordens = ORDENS.filter(o => o.valor !== 'nota');
const escolhaGuardada = (chave: string) => {
  const e = lerOrdem(`tv.${chave}`);
  return { ...e, ordem: e.ordem === 'nota' ? 'nome' : e.ordem };
};

export function Biblioteca(p: Props) {
  const [libs, setLibs] = useState<Item[] | null>(null);
  const [erro, setErro] = useState(false);
  const [tentativa, setTentativa] = useState(0);
  useEffect(() => {
    if (p.oculto || p.semImagens || libs) return;
    let vivo = true;
    setErro(false);
    bibliotecasDaTv(p.sessao).then(l => { if (vivo) setLibs(l); }, () => { if (vivo) setErro(true); });
    return () => { vivo = false; };
  }, [p.oculto, p.semImagens, tentativa]);
  if (erro) return <EstadoTela oculto={p.oculto} aoVoltar={p.aoFechar} texto="Não foi possível carregar as bibliotecas." acoes={[
    { nome: 'Tentar de novo', fazer: () => setTentativa(n => n + 1) }, { nome: 'Trocar de servidor', fazer: p.aoServidores },
  ]} />;
  return <EscolherBiblioteca {...p} key={p.chave} bibliotecas={libs} />;
}

function EscolherBiblioteca(p: Props & { bibliotecas: Item[] | null }) {
  const [chave, setChave] = useState(p.chave);
  const [escolha, setEscolha] = useState<OrdemBiblioteca>(() => escolhaGuardada(chave));
  const [revisao, setRevisao] = useState(0);
  const [novo, setNovo] = useState(false);
  const [painel, setPainel] = useState(false);
  const [opcao, setOpcao] = useState(0);
  function trocar(ch: string) { setNovo(true); setRevisao(n => n + 1); setChave(ch); setEscolha(escolhaGuardada(ch)); }
  function ordenar(i: number) {
    const nova = i === 3 ? { ...escolha, naoVistos: !escolha.naoVistos } : { ...escolha, ordem: ordens[i].valor };
    guardarOrdem(`tv.${chave}`, nova); setNovo(true); setEscolha(nova);
    if (i !== 3) setPainel(false);
  }
  return <GradeBiblioteca {...p} key={`${chave}|${escolha.ordem}|${escolha.naoVistos}|${revisao}`} novo={novo} aoRepetir={() => setRevisao(n => n + 1)} chave={chave} escolha={escolha}
    painel={painel} opcao={opcao} aoTrocar={trocar} aoPainel={() => { setOpcao(Math.max(0, ordens.findIndex(o => o.valor === escolha.ordem))); setPainel(true); }}
    aoOpcao={setOpcao} aoOrdenar={ordenar} aoFecharPainel={() => setPainel(false)} />;
}

interface PropsGrade extends Props {
  novo: boolean; aoRepetir(): void; bibliotecas: Item[] | null; escolha: OrdemBiblioteca; painel: boolean; opcao: number;
  aoTrocar(chave: string): void; aoPainel(): void; aoOpcao(i: number): void; aoOrdenar(i: number): void; aoFecharPainel(): void;
}
function GradeBiblioteca(p: PropsGrade) {
  const { sessao, escolha } = p;
  const libs = [{ Id: TUDO, Name: 'Tudo' }, ...(p.bibliotecas || [])];
  const escolhida = Math.max(0, libs.findIndex(b => b.Id === p.chave));
  const nome = libs[escolhida].Name;
  const novoFoco = useRef(false);
  const foco = useFocoLembrado(`biblioteca|${sessao.servidor}|${sessao.usuarioId}|${p.chave}|${escolha.ordem}|${escolha.naoVistos}`,
    () => { novoFoco.current = true; return criarFocoBiblioteca(escolhida); }, () => !p.novo);
  const f = foco.current;
  if (p.bibliotecas !== null && f.pilula > libs.length) f.pilula = escolhida;
  const alvoMemoria = useRef(f.indice);
  const [dados] = useState(() => new PaginacaoBiblioteca<Item>());
  const fonte = useRef<Fonte | null>(null);
  const ativa = useRef(false);
  ativa.current = !p.oculto && !p.semImagens;
  const [, redesenhar] = useState(0);
  const [rapido, setRapido] = useState(false);
  const pilulas = useRef<HTMLDivElement>(null);
  const erroInicial = dados.erro && !dados.paginas;

  function atualizar() { redesenhar(n => n + 1); }
  async function carregar(restaurar = false) {
    if (!ativa.current || !fonte.current || dados.ocupado) return;
    if (restaurar && dados.paginas >= 10) {
      f.indice = Math.min(alvoMemoria.current, Math.max(0, dados.itens.length - 1));
      alvoMemoria.current = f.indice; atualizar(); return;
    }
    const promessa = dados.carregar(fonte.current);
    atualizar();
    const ok = await promessa;
    if (!ativa.current) return;
    if (restaurar && ok) {
      while (dados.itens.length <= alvoMemoria.current && dados.paginas < 10 && dados.inicio < dados.total && ativa.current) {
        if (!await dados.carregar(fonte.current)) break;
      }
      if (!ativa.current) return;
      f.indice = Math.min(alvoMemoria.current, Math.max(0, dados.itens.length - 1));
      alvoMemoria.current = f.indice;
    }
    if (!dados.itens.length) f.zona = 'pilulas';
    atualizar();
  }
  useEffect(() => {
    if (!p.bibliotecas || fonte.current) return;
    if (novoFoco.current) { f.pilula = escolhida; novoFoco.current = false; }
    const real = libs[escolhida].Id;
    fonte.current = real === TUDO
      ? juntarFontes(p.bibliotecas.map(b => (i, l) => comPrazo(paginaBiblioteca(sessao, b.Id, i, l, escolha), PRAZO_PAGINA)), escolha.ordem, comparador(escolha.ordem))
      : (i, l) => comPrazo(paginaBiblioteca(sessao, real, i, l, escolha), PRAZO_PAGINA);
    void carregar(true);
  }, [p.bibliotecas]);
  useEffect(() => {
    if (!ativa.current) return;
    if (!dados.paginas || dados.itens.length <= alvoMemoria.current) void carregar(true);
    else atualizar();
  }, [p.oculto, p.semImagens]);
  useEffect(() => () => { ativa.current = false; dados.invalidar(); }, []);

  function voltar() {
    if (p.painel) { p.aoFecharPainel(); return; }
    if (voltarBiblioteca(f)) p.aoFechar();
    else { alvoMemoria.current = 0; atualizar(); }
  }
  // O Voltar pertence à tela mesmo com o painel aberto.
  useTela({ oculto: true, aoFechar: p.aoFechar }, () => {});
  useEffect(() => {
    if (!p.oculto && !erroInicial && (p.painel || (f.zona === 'grade' && f.indice >= COLUNAS))) {
      return pilhaVoltar.empilhar(voltar);
    }
  }, [p.oculto, erroInicial, p.painel, f.zona, f.indice >= COLUNAS]);
  function tecla(t: Tecla, intervalo: number) {
    if (p.painel) {
      if (t === 'cima') p.aoOpcao(Math.max(0, p.opcao - 1));
      if (t === 'baixo') p.aoOpcao(Math.min(3, p.opcao + 1));
      if (t === 'ok') p.aoOrdenar(p.opcao);
      return;
    }
    setRapido(intervalo < 180);
    if (moverBiblioteca(f, t, dados.itens.length, libs.length + 1, escolhida)) {
      alvoMemoria.current = f.indice; atualizar();
    }
    if (t === 'ok') {
      if (f.zona === 'pilulas') {
        if (f.pilula === libs.length) p.aoPainel();
        else if (f.pilula === escolhida) {
          if (moverBiblioteca(f, 'baixo', dados.itens.length, libs.length + 1, escolhida)) { alvoMemoria.current = f.indice; atualizar(); }
        }
        else if (libs[f.pilula]) { f.indice = 0; alvoMemoria.current = 0; p.aoTrocar(libs[f.pilula].Id); }
      } else {
        const it = dados.itens[f.indice];
        if (it) p.aoAbrir({ tela: 'titulo', chave: it.Id, nome: it.Name, tipo: it.Type });
      }
    }
    if (f.zona === 'grade' && dados.podePedir(f.indice)) void carregar();
  }
  useEffect(() => {
    if (!ativa.current || erroInicial || !p.bibliotecas) return;
    return ouvir(tecla);
  });
  useLayoutEffect(() => {
    const el = pilulas.current?.children[f.pilula] as HTMLElement | undefined;
    if (el && pilulas.current && f.zona === 'pilulas') {
      const barra = pilulas.current;
      barra.scrollLeft = rolagemPilulas(barra.scrollLeft, el.offsetLeft, el.offsetWidth, barra.clientWidth);
    }
  });

  const it = f.zona === 'grade' ? dados.itens[f.indice] : undefined;
  const nomeFoco = it?.Name || nome;
  const jan = janelaBiblioteca(f.indice, dados.itens.length);
  const cartoes = [];
  const carregando = !dados.paginas && !dados.erro;
  const ini = carregando ? 0 : jan.cartoes[0], fim = carregando ? 21 : jan.cartoes[1];
  for (let i = ini; i < fim; i++) {
    const item = dados.itens[i];
    const src = item && !p.oculto && !p.semImagens && i >= jan.imagens[0] && i < jan.imagens[1] ? capa(sessao, item) : '';
    cartoes.push(<div key={item?.Id || i} class={'bib-poster' + (!p.painel && f.zona === 'grade' && f.indice === i ? ' foco' : '')}
      aria-label={item?.Name} style={{ left: esquerdaPoster(i % COLUNAS), top: 16 + Math.floor(i / COLUNAS) * PASSO_Y }}>
      {src ? <img src={src} alt="" decoding="async" /> : item ? <span>{item.Name}</span> : null}
    </div>);
  }
  if (erroInicial) return <EstadoTela oculto={p.oculto} aoVoltar={p.aoFechar} texto="Não foi possível carregar os títulos." acoes={[
    { nome: 'Tentar de novo', fazer: p.aoRepetir },
    { nome: 'Trocar de servidor', fazer: p.aoServidores },
  ]} />;
  const ordemNome = escolha.ordem === 'adicionados' ? 'Adicionados' : escolha.ordem === 'lancamento' ? 'Lançamento' : 'A–Z';
  return <div class={'tela biblioteca' + (p.oculto ? ' oculto' : '') + (rapido ? ' rapido' : '')}>
    <div class="inicio-marca">HEISUCA</div>
    <div class="bib-pilulas" ref={pilulas}>
      {[...libs.map(b => b.Name), ordemNome + (escolha.naoVistos ? ' · Não vistos' : '')].map((rotulo, i) =>
        <div key={i} class={'bib-pilula' + (i === escolhida ? ' esc' : '') + (!p.painel && f.zona === 'pilulas' && f.pilula === i ? ' foco' : '')}>{rotulo}</div>)}
    </div>
    <h1 class="bib-nome">{nomeFoco}</h1>
    <div class="bib-meta"><span>{it ? metaBiblioteca(it) : dados.paginas ? titulos(dados.total) : ''}</span><span>{it ? `${milhar(f.indice + 1)} de ${milhar(dados.total)}` : ''}</span></div>
    <div class="bib-grade"><div class="bib-trilho" style={{ transform: `translate3d(0,${-deslocamento(carregando ? 0 : f.indice)}px,0)` }}>{cartoes}</div></div>
    {dados.paginas > 0 && !dados.itens.length && <div class="bib-vazio">{escolha.naoVistos ? 'Nada não visto aqui.' : 'Nada aqui ainda.'}</div>}
    <span class="topo-titulo">{nomeFoco}</span>
    {p.painel && <><div class="bib-veu" /><div class="painel-faixas bib-ordem" role="dialog" aria-label="Ordem">
      <div class="painel-titulo">Ordem</div>
      {[...ordens.map(o => o.nome), 'Só não vistos'].map((rotulo, i) => <div key={i} class={'painel-op' + (i === p.opcao ? ' focado' : '')}>
        <div class="painel-textos"><span class="painel-nome">{rotulo}</span>{i === 3 && <span class="painel-detalhe">{escolha.naoVistos ? 'Ligado' : 'Desligado'}</span>}</div>
        {i < 3 && escolha.ordem === ordens[i].valor && <span class="painel-marca"><Icone nome="ok" /></span>}
      </div>)}
    </div></>}
  </div>;
}
