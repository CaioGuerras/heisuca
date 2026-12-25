import { classificacao } from '../nucleo/destaque.ts';
/* Dois planos fixos; foco e trilhos aplicados no DOM. */
import { useEffect, useLayoutEffect, useRef, useState } from 'preact/hooks';
import type { DadosTitulo, Item, Sessao } from '../jf.ts';
import { alvoAssistir, capa, similares, dadosTitulo, episodiosDa, favoritar, fundo, logo, paisagem, pode, TOCAVEIS } from '../jf.ts';
import { ajustarEpisodios, criarFocoTitulo, duracao, janelaTitulo, linhaCurta, moverTitulo, nomeEpisodio, progressoEpisodio, rotuloEp, rotuloPrincipal, resumoMidia, type FocoTitulo } from '../nucleo/titulo.ts';
import { GEOMETRIA, planoTitulo, previaTitulo } from '../nucleo/visual.ts';
import { deslocX } from '../nucleo/rolagem.ts';
import { nomeIdioma } from '../nucleo/midia.ts';
import { EstadoTela, Esqueleto } from '../comp/estado.tsx';
import { pilhaVoltar } from '../teclado.ts';
import { Icone } from '../comp/icone.tsx';
import { aparecerTexto } from '../comp/troca-texto.ts';
import { Fundo } from '../comp/fundo.tsx';
import { MarcaObra } from '../comp/marca-obra.tsx';
import { useFocoLembrado, useTela, type PropsTela } from './casca.tsx';

interface Props extends PropsTela {
  sessao: Sessao; chave: string; nome: string; semImagens: boolean;
  aoServidores?(): void; aoTitulo(i: Item): void; aoTocar(id: string, inicioTicks: number): void;
}
type Acao = 'principal' | 'comeco' | 'favorito' | 'detalhes';
const posicao = (it: Item | null) => it?.UserData?.PlaybackPositionTicks || 0;
const EP_PASSO = GEOMETRIA.episodioPasso, VIS = 1728;

export function Titulo(p: Props) {
  const { sessao, chave } = p;
  const [dados, setDados] = useState<DadosTitulo | null>(null);
  const [parecidos, setParecidos] = useState<Item[]>([]);
  const [eps, setEps] = useState<Item[] | null>(null);
  const [erro, setErro] = useState('');
  const [tentativa, setTentativa] = useState(0);
  const [fav, setFav] = useState(false);
  const [detalhes, setDetalhes] = useState(false);
  const [, redesenhar] = useState(0);
  const foco = useFocoLembrado<FocoTitulo>('titulo:' + chave, criarFocoTitulo);
  const f = foco.current;
  const raiz = useRef<HTMLDivElement>(null);
  const sinopse = useRef<HTMLDivElement>(null);
  const alternativa = useRef<Item | null>(null);
  const similaresProntos = useRef(false);
  const cache = useRef(new Map<string, Item[]>());
  const pedido = useRef(0);
  const montada = useRef(true);
  const pendente = useRef<string | null>(null);
  const ativa = useRef(!p.oculto);
  ativa.current = !p.oculto;
  const resolvendo = useRef(false);
  useEffect(() => () => { montada.current = false; pedido.current++; }, []);
  useEffect(() => {
    let vivo = true;
    setErro('');
    dadosTitulo(sessao, chave).then(d => {
      if (!vivo) return;
      if (!f.memoria.length && d.alvo) {
        const t = d.temporadas.findIndex(x => x.Id === d.alvo!.SeasonId);
        if (t >= 0) { f.temporada = t; pendente.current = d.alvo.Id; }
      }
      f.temporada = Math.max(0, Math.min(f.temporada, d.temporadas.length - 1));
      setDados(d); setFav(!!d.titulo.UserData?.IsFavorite);
      void similares(sessao, d.titulo.Id).then(l => {
        if (vivo) { similaresProntos.current = true; setParecidos(l.filter(i => i.Id !== d.titulo.Id).slice(0, 12)); }
      }, () => {});
    }, () => { if (vivo) setErro('Não foi possível carregar este título.'); });
    return () => { vivo = false; };
  }, [chave, tentativa]);

  function carregarEpisodios() {
    const temp = dados?.temporadas[f.temporada];
    const n = ++pedido.current;
    if (!dados || !temp) { setEps([]); return; }
    const serieId = dados.titulo.Id;
    function receber(l: Item[]) {
      if (!montada.current || n !== pedido.current) return;
      if (pendente.current) {
        const i = l.findIndex(e => e.Id === pendente.current);
        if (i >= 0) f.episodio = i;
        pendente.current = null;
      }
      if (!alternativa.current && l.length) alternativa.current = l[0];
      ajustarEpisodios(f, l.length); f.memoria[f.temporada] = f.episodio; setEps(l);
    }
    const pronta = cache.current.get(temp.Id);
    if (pronta) { receber(pronta); return; }
    setEps(null);
    void episodiosDa(sessao, serieId, temp.Id).then(l => {
      if (cache.current.size >= 8) cache.current.clear();
      cache.current.set(temp.Id, l); receber(l);
    }, () => receber([]));
  }
  useEffect(() => { if (dados?.titulo.Type === 'Series') carregarEpisodios(); }, [dados]);

  const serie = dados?.titulo.Type === 'Series';
  const temps = dados?.temporadas || [];
  const elenco = (dados?.titulo.People || []).filter(x => !x.Type || x.Type === 'Actor').slice(0, 15);
  if (dados) f.elenco = Math.max(0, Math.min(f.elenco, elenco.length - 1));
  if (similaresProntos.current) f.similar = Math.max(0, Math.min(f.similar, parecidos.length - 1));
  if (dados && !elenco.length && f.zona === 'elenco') f.zona = 'botoes';
  if (similaresProntos.current && !parecidos.length && f.zona === 'similares') f.zona = 'botoes';
  const alvo = dados ? (serie ? dados.alvo || alternativa.current : dados.titulo) : null;
  const botoes: Acao[] = [];
  if (alvo && TOCAVEIS.indexOf(alvo.Type) >= 0) {
    botoes.push('principal'); if (posicao(alvo)) botoes.push('comeco');
  }
  if (dados && pode(sessao, 'favoritos')) botoes.push('favorito');
  botoes.push('detalhes');
  f.botao = Math.min(f.botao, botoes.length - 1);
  const atual = () => previaTitulo(f.zona, alvo, eps || [], f.episodio);
  const dEp = () => Math.round(deslocX(f.episodio, EP_PASSO, eps?.length || 0, 32, VIS));
  const janelaEp = () => janelaTitulo(dEp(), EP_PASSO, eps?.length || 0, VIS);
  const renderEp = janelaEp();
  const tempNos = useRef<HTMLDivElement>(null);
  const ultimaPrevia = useRef('');
  const textoEp = useRef<HTMLDivElement>(null);
  const textoSinopse = useRef<HTMLParagraphElement>(null);
  const textoCurto = useRef<HTMLDivElement>(null);
  const barra = useRef<HTMLDivElement>(null);

  function aplicarFoco() {
    const el = raiz.current;
    if (!el) return;
    el.classList.toggle('plano-dois', planoTitulo(f.zona) === 2);
    el.querySelectorAll('.foco').forEach(e => e.classList.remove('foco'));
    const seletor = f.zona === 'botoes' ? `[data-botao="${f.botao}"]` : f.zona === 'temporadas' ? `[data-temp="${f.temporada}"]`
      : f.zona === 'episodios' ? `[data-ep="${f.episodio}"]` : f.zona === 'elenco' ? `[data-elenco="${f.elenco}"]` : `[data-similar="${f.similar}"]`;
    el.querySelector(seletor)?.classList.add('foco');
    const ep = atual();
    if (textoEp.current) textoEp.current.textContent = ep ? `${rotuloEp(ep)} · ${ep.Name}` : '';
    if (textoSinopse.current) textoSinopse.current.textContent = (serie ? ep?.Overview : dados?.titulo.Overview) || 'Sinopse não disponível.';
    if (ep && ultimaPrevia.current && ultimaPrevia.current !== ep.Id) {
      aparecerTexto(textoEp.current); aparecerTexto(textoSinopse.current); aparecerTexto(textoCurto.current);
    }
    ultimaPrevia.current = ep?.Id || '';
    const pos = posicao(ep);
    const resto = ep?.RunTimeTicks && pos ? Math.max(0, ep.RunTimeTicks - pos) : 0;
    if (textoCurto.current) textoCurto.current.textContent = resto ? `Restam ${duracao(resto) || 'menos de 1 min'}`
      : [serie ? duracao(ep?.RunTimeTicks) : '', linhaCurta(ep?.MediaStreams || dados?.titulo.MediaStreams || [])].filter(Boolean).join(' · ');
    if (barra.current) {
      barra.current.style.visibility = pos ? 'visible' : 'hidden';
      const feita = barra.current.firstElementChild as HTMLElement | null;
      if (feita) feita.style.transform = `scaleX(${ep ? progressoEpisodio(ep) / 100 : 0})`;
    }
    const trilho = el.querySelector<HTMLElement>('.trilho-eps');
    if (trilho) trilho.style.transform = `translate3d(${-dEp()}px,0,0)`;
    const temp = tempNos.current;
    const escolhida = temp?.children[f.temporada] as HTMLElement | undefined;
    if (temp && escolhida) {
      // Larguras das abas, sem posição vertical da página.
      let x = 0; for (let i = 0; i < f.temporada; i++) x += (temp.children[i] as HTMLElement).offsetWidth + 16;
      temp.style.transform = `translate3d(${-Math.max(0, x - 500)}px,0,0)`;
    }
    for (const [classe, indice, total, passo, vao] of [['elenco', f.elenco, elenco.length, 248, 16], ['similares', f.similar, parecidos.length, 272, 32]] as const) {
      const tr = el.querySelector<HTMLElement>(`.titulo-${classe} .titulo-trilho`);
      if (tr) tr.style.transform = `translate3d(${-Math.round(deslocX(indice, passo, total, vao, VIS))}px,0,0)`;
    }
    const bg = el.querySelector('.fundo-comum');
    bg?.classList.toggle('apagado', planoTitulo(f.zona) === 2);
  }
  function atualizar() {
    const j = janelaEp();
    if (j[0] !== renderEp[0] || j[1] !== renderEp[1]) redesenhar(n => n + 1);
    else aplicarFoco();
  }
  useLayoutEffect(aplicarFoco);
  async function assistirCartao(it: Item) {
    if (resolvendo.current) return;
    resolvendo.current = true;
    try {
      const a = await alvoAssistir(sessao, it);
      if (!montada.current || !ativa.current) return;
      if (a) p.aoTocar(a.Id, posicao(a)); else setErro('Nenhum episódio disponível para assistir.');
    } catch { if (montada.current) setErro('Não deu para abrir o vídeo. Tente novamente.'); }
    finally { resolvendo.current = false; }
  }
  function acionar(a: Acao) {
    if (a === 'detalhes') setDetalhes(true);
    else if (a === 'favorito' && dados) {
      const antes = fav; setFav(!antes);
      void favoritar(sessao, dados.titulo.Id, !antes).catch(() => { if (montada.current) setFav(antes); });
    } else if (alvo) p.aoTocar(alvo.Id, a === 'comeco' ? 0 : posicao(alvo));
  }
  useTela({ ...p, oculto: p.oculto || !dados }, t => {
    if (detalhes) {
      if (t === 'ok') setDetalhes(false);
      else if (sinopse.current && (t === 'cima' || t === 'baixo')) {
        const el = sinopse.current;
        el.scrollTop = Math.max(0, Math.min(el.scrollHeight - el.clientHeight, el.scrollTop + (t === 'baixo' ? 120 : -120)));
      }
      return;
    }
    if (!dados) return;
    if (t === 'cima' || t === 'baixo' || t === 'esquerda' || t === 'direita') {
      const m = moverTitulo(f, t, { botoes: botoes.length, temporadas: temps.length, episodios: eps?.length || 0, elenco: elenco.length, similares: parecidos.length });
      if (m === 'temporada') carregarEpisodios();
      if (m !== 'nada') atualizar();
      return;
    }
    const play = t === 'tocar' || t === 'tocarPausar';
    if (t !== 'ok' && !play) return;
    if (f.zona === 'episodios') { const ep = eps?.[f.episodio]; if (ep) p.aoTocar(ep.Id, posicao(ep)); return; }
    if (f.zona === 'similares') { const it = parecidos[f.similar]; if (it) { if (play) void assistirCartao(it); else p.aoTitulo(it); } return; }
    if (f.zona === 'elenco') return;
    if (play && alvo) { p.aoTocar(alvo.Id, posicao(alvo)); return; }
    if (f.zona === 'botoes') acionar(botoes[f.botao]);
    else if (f.zona === 'temporadas') { moverTitulo(f, 'baixo', { botoes: botoes.length, temporadas: temps.length, episodios: eps?.length || 0 }); atualizar(); }
  });
  useEffect(() => {
    if (detalhes && !p.oculto) return pilhaVoltar.empilhar(() => setDetalhes(false));
  }, [detalhes, p.oculto]);

  const classe = 'tela titulo' + (p.oculto ? ' oculto' : '') + (serie ? ' com-episodios' : '') + (planoTitulo(f.zona) === 2 ? ' plano-dois' : '');
  if (!dados) return <div class={classe}>{erro ? <EstadoTela oculto={p.oculto} aoVoltar={p.aoFechar} texto={erro} acoes={[
    { nome: 'Tentar de novo', fazer: () => setTentativa(n => n + 1) },
    { nome: p.aoServidores ? 'Trocar de servidor' : 'Voltar', fazer: p.aoServidores || p.aoFechar },
  ]} /> : <Esqueleto />}</div>;
  const it = dados.titulo;
  const semImg = p.semImagens || p.oculto;
  const previa = atual();
  const [e0, e1] = renderEp;
  const rotulo = (a: Acao) => a === 'principal' ? rotuloPrincipal(alvo, posicao(alvo), !!serie) : a === 'comeco' ? 'Do início' : a === 'detalhes' ? 'Detalhes' : fav ? 'Na minha lista' : 'Minha lista';
  const dadosLinha = [it.ProductionYear, !serie ? duracao(it.RunTimeTicks) : '', it.OfficialRating ? <b class="classificacao">{classificacao(it.OfficialRating)}</b> : '', (it.Genres || []).slice(0, 2).join(', '), it.CommunityRating ? `★ ${it.CommunityRating.toFixed(1).replace('.', ',')}` : ''].filter(Boolean);
  const fluxos = alvo?.MediaStreams || it.MediaStreams || [];
  const tamanho = alvo?.Versoes?.[0]?.tamanho || it.Versoes?.[0]?.tamanho || (it as Item & { Size?: number }).Size;
  const idiomas = (tipo: string) => [...new Set(fluxos.filter(f => f.Type === tipo).map(f => nomeIdioma(f.Language, f.Title || f.DisplayTitle)))];
  const subs = idiomas('Subtitle');
  return <div ref={raiz} class={classe}>
    <Fundo url={fundo(sessao, it, 1280)} suspenso={semImg} apagado={planoTitulo(f.zona) === 2} />
    <div class="titulo-plano-um">
      <div class="titulo-info">
        <MarcaObra url={logo(sessao, it, 500)} nome={it.Name} suspenso={semImg} />
        <div class="titulo-ficha">{dadosLinha.map((s, i) => <span key={i}>{s}</span>)}</div>
        {serie && <div class="titulo-episodio" ref={textoEp}>{previa?.Name}</div>}
        <p class="titulo-sinopse" ref={textoSinopse} />
        <div class="titulo-curta"><div ref={barra} class="progresso-titulo"><i /></div><div ref={textoCurto} /></div>
        <div class="titulo-botoes">{botoes.map((a, i) => <div data-botao={i} data-acao={a} aria-label={rotulo(a)} class={'botao' + (a === 'principal' ? ' principal' : ' redondo')} key={a}>
          <Icone nome={a === 'principal' ? 'tocar' : a === 'comeco' ? 'reiniciar' : a === 'detalhes' ? 'info' : fav ? 'ok' : 'mais'} />
          <span class={a === 'principal' ? '' : 'rotulo-foco'}>{rotulo(a)}</span>
        </div>)}</div>
      </div>
      {serie && temps.length > 1 && <div class="titulo-temps" data-total={temps.length}><div class="trilho-temps" ref={tempNos}>{temps.map((t, i) => <div data-temp={i} key={t.Id} class={'temp' + (f.temporada === i ? ' escolhida' : '')}><span class="temp-nome">{t.Name}</span></div>)}</div></div>}
      {serie && <div class="titulo-eps">{eps === null ? <p>Carregando os episódios…</p> : !eps.length ? <p>Nenhum episódio nesta temporada.</p> : <div class="trilho-eps">{eps.slice(e0, e1 + 1).map((ep, j) => {
        const i = e0 + j, img = semImg ? '' : paisagem(sessao, ep, 368) || paisagem(sessao, it, 368);
        return <div class="ep" data-ep={i} key={ep.Id} style={{ left: `${i * EP_PASSO}px` }}>
          <div class="ep-img">{img && <img src={img} alt="" decoding="async" />}{ep.UserData?.Played && <span class="ep-visto"><Icone nome="ok" /></span>}
            {posicao(ep) > 0 && !ep.UserData?.Played && <div class="ep-barra"><div class="ep-barra-feita" style={{ transform: `scaleX(${progressoEpisodio(ep) / 100})` }} /></div>}
          </div><div class="ep-nome">{nomeEpisodio(ep)}</div><div class="ep-estado">{duracao(ep.RunTimeTicks)}</div>
        </div>;
      })}</div>}</div>}

    </div>
    <div class={'titulo-plano-dois' + (!elenco.length ? ' sem-elenco' : '')}>
      {!!elenco.length && <section class="titulo-elenco"><h2>Elenco</h2><div class="titulo-janela"><div class="titulo-trilho">{elenco.map((pessoa, i) => <div class="titulo-pessoa" data-elenco={i} key={pessoa.Id}>
        <div class="pessoa-foto"><span>{pessoa.Name.split(/\s+/).map(n => n[0]).slice(0, 2).join('')}</span>{!semImg && pessoa.PrimaryImageTag && sessao.tipo !== 'plex' && <img src={`${sessao.servidor}/Items/${encodeURIComponent(pessoa.Id)}/Images/Primary?fillWidth=160&fillHeight=160&tag=${encodeURIComponent(pessoa.PrimaryImageTag)}`} alt="" onError={e => { e.currentTarget.style.display = 'none'; }} />}</div>
        <div>{pessoa.Name}</div><small>{(pessoa.Role || '').replace(/\(voice\)/gi, '(voz)')}</small>
      </div>)}</div></div></section>}
      {!!parecidos.length && <section class="titulo-similares"><h2>Mais como este</h2><div class="titulo-janela"><div class="titulo-trilho">{parecidos.map((i, n) => <div class="titulo-similar" data-similar={n} key={i.Id}>
        <div class="similar-img">{!semImg && capa(sessao, i) && <img src={capa(sessao, i)} alt="" decoding="async" />}</div><div class="similar-nome">{i.Name}</div>
      </div>)}</div></div></section>}
    </div>
    {erro && <p class="titulo-erro" role="status">{erro}</p>}
    {detalhes && <div class="titulo-detalhes"><Fundo url={fundo(sessao, it, 1280)} suspenso={semImg} /><div class="detalhes-esquerda"><MarcaObra url={semImg ? '' : logo(sessao, it, 500)} nome={it.Name} /><div class="detalhes-sinopse" ref={sinopse} data-rolavel="true"><p>{it.Overview || 'Sinopse não disponível.'}</p></div></div><div class="detalhes-direita">
      {[
        ['Direção', (it.People || []).filter(p => p.Type === 'Director').map(p => p.Name).join(', ')],
        ['Gêneros', it.Genres?.join(', ')], ['Estúdio', it.Studios?.map(s => s.Name).join(', ')],
        ['Vídeo', resumoMidia(fluxos.filter(f => f.Type === 'Video'))], ['Áudio', idiomas('Audio').join(', ')],
        ['Legendas', subs.some(s => s.startsWith('Português')) ? `Português${subs.length > 1 ? ` e mais ${subs.length - 1}` : ''}` : subs.join(', ')],
        ['Tamanho', tamanho ? `${(tamanho / 1073741824).toFixed(1).replace('.', ',')} GB` : 'Não informado'],
      ].map(([nome, valor]) => <section key={nome}><h2>{nome}</h2><p>{valor || 'Não informado'}</p></section>)}
    </div></div>}
  </div>;
}
