import { EstadoTela, Esqueleto } from '../comp/estado.tsx';
import { useEffect, useRef, useState } from 'preact/hooks';
import type { Sessao } from '../jf.ts';
import { pode } from '../jf.ts';
import { canais, imagemCanal, programas } from '../canais-api.ts';
import { celula, DUAS_HORAS, fimPrograma, focoNoHorario, hora, inicioPrograma, janelaCanais, MEIA_HORA, meiaHora, noAr, rotuloPrograma, type Canal, type Programa } from '../nucleo/canais.ts';
import { useFocoLembrado, useTela, type PropsTela } from './casca.tsx';
import '../estilo/canais.css';

type Zona = 'categorias' | 'guia';
interface Foco { zona: Zona; canal: number; horario: number; base: number; categoria: string; segueAgora: boolean }
const LARGURA = 1412;

export function Canais(p: PropsTela & { sessao: Sessao; aoServidores?(): void; aoTocar(c: Canal, lista: Canal[]): void }) {
  const { sessao, oculto } = p;
  const [lista, setLista] = useState<Canal[]>([]);
  const [epg, setEpg] = useState<Record<string, Programa[]>>({});
  const [erro, setErro] = useState('');
  const [carregando, setCarregando] = useState(true);
  const [erroGuia, setErroGuia] = useState('');
  const [agora, setAgora] = useState(Date.now());
  const [tentativa, setTentativa] = useState(0);
  const leitura = useRef<HTMLParagraphElement>(null);
  const [ficha, setFicha] = useState<Programa | null>(null);
  const [, render] = useState(0);
  const foco = useFocoLembrado<Foco>('canais', () => ({ zona: 'guia', canal: 0, horario: Date.now(), base: meiaHora(Date.now()), categoria: 'Todos', segueAgora: true }));
  const f = foco.current;
  const atualizar = () => render(n => n + 1);
  const geracaoRelogio = meiaHora(agora);
  useEffect(() => {
    if (oculto || !f.segueAgora) return;
    f.horario = agora; f.base = meiaHora(agora); atualizar();
  }, [agora, oculto]);
  useEffect(() => {
    if (oculto) return;
    const t = setInterval(() => setAgora(Date.now()), 30000);
    return () => clearInterval(t);
  }, [oculto, sessao]);
  useEffect(() => {
    if (oculto) return;
    let vivo = true;
    setErro(''); setCarregando(true);
    canais(sessao).then(l => { if (vivo) { setLista(l); setCarregando(false); } }, () => { if (vivo) { setErro('Não foi possível carregar os canais.'); setCarregando(false); } });
    return () => { vivo = false; };
  }, [sessao, oculto, geracaoRelogio, tentativa]);

  const categorias = ['Todos', ...(lista.some(c => c.UserData?.IsFavorite) ? ['Favoritos'] : []), ...new Set(lista.flatMap(c => c.Genres?.length ? c.Genres : c.Tags || []).filter(x => x !== 'Todos' && x !== 'Favoritos'))];
  const filtrados = lista.filter(c => f.categoria === 'Todos' || (f.categoria === 'Favoritos' ? c.UserData?.IsFavorite : (c.Genres?.includes(f.categoria) || c.Tags?.includes(f.categoria))));
  f.canal = Math.min(f.canal, Math.max(0, filtrados.length - 1));
  const j = janelaCanais(filtrados.length, f.canal, 6);
  const linhas = filtrados.slice(j.inicio, Math.min(filtrados.length, j.inicio + 6));
  const ids = linhas.map(c => c.Id).join(',');
  useEffect(() => {
    if (oculto || !ids) return;
    let vivo = true;
    const t = setTimeout(() => {
      programas(sessao, ids.split(','), f.base).then(m => {
        if (!vivo) return;
        setErroGuia('');
        // Somente a janela corrente permanece no estado do componente; o cache tem teto próprio.
        setEpg(m);
      }, () => { if (vivo) setErroGuia('Guia indisponível. OK ainda toca o canal; Amarela tenta de novo.'); });
    }, 120);
    return () => { vivo = false; clearTimeout(t); };
  }, [sessao, oculto, ids, f.base, geracaoRelogio, tentativa]);
  const programaAtual = (c: Canal) => (epg[c.Id] || []).find(p => noAr(p, agora)) || (c.CurrentProgram && noAr(c.CurrentProgram, agora) ? c.CurrentProgram : undefined);
  const canal = filtrados[f.canal];
  const selecionado = canal ? (f.zona === 'guia' ? focoNoHorario((epg[canal.Id] || []).filter(p => fimPrograma(p) > f.base && inicioPrograma(p) < f.base + DUAS_HORAS), f.horario) : programaAtual(canal)) : undefined;
  const chavePrevia = `${canal?.Id}|${selecionado?.Id || ''}`;
  const [previa, setPrevia] = useState<{ canal?: Canal; programa?: Programa }>({});
  const [apagada, setApagada] = useState(false);
  const primeira = useRef(true);
  useEffect(() => {
    if (oculto) return;
    if (primeira.current) { primeira.current = false; setPrevia({ canal, programa: selecionado }); return; }
    setApagada(true);
    const t = setTimeout(() => { setPrevia({ canal, programa: selecionado }); setApagada(false); }, 110);
    return () => clearTimeout(t);
  }, [chavePrevia, oculto]);
  const tocar = () => { if (canal) p.aoTocar(canal, filtrados); };
  useTela({ oculto: oculto || !!erro || !pode(sessao, 'tvaovivo'), aoFechar: () => { if (ficha) setFicha(null); else p.aoFechar(); } }, t => {
    if (ficha) { if (t === 'ok') setFicha(null); else if (leitura.current && (t === 'baixo' || t === 'cima')) leitura.current.scrollTop += t === 'baixo' ? 120 : -120; return; }
    if (t === 'verde') { f.segueAgora = true; f.horario = Date.now(); f.base = meiaHora(f.horario); f.zona = 'guia'; atualizar(); return; }
    if (t === 'amarela') { setTentativa(n => n + 1); return; }
    if (!filtrados.length && f.zona !== 'categorias') {
      if (t === 'cima') { f.zona = 'categorias'; atualizar(); }
      else if (t === 'esquerda' || t === 'direita') { f.categoria = 'Todos'; atualizar(); }
      return;
    }
    if (t === 'tocar' || t === 'tocarPausar') { tocar(); return; }
    if (t === 'ok') {
      if (f.zona === 'categorias') { f.zona = 'guia'; atualizar(); }
      else if (f.zona !== 'guia' || !selecionado || noAr(selecionado, agora)) tocar();
      else setFicha(selecionado);
      return;
    }
    if (f.zona === 'categorias') {
      if (t === 'baixo') { f.zona = 'guia'; }
      if (t === 'esquerda' || t === 'direita') {
        const i = categorias.indexOf(f.categoria);
        f.categoria = categorias[Math.max(0, Math.min(categorias.length - 1, i + (t === 'direita' ? 1 : -1)))];
        f.canal = 0;
      }
    } else {
      if (t === 'cima' && f.canal === 0) { f.zona = 'categorias'; }
      else if (t === 'cima' || t === 'baixo') f.canal = Math.max(0, Math.min(filtrados.length - 1, f.canal + (t === 'baixo' ? 1 : -1)));
      if (t === 'esquerda' || t === 'direita') {
        f.segueAgora = false;
        const ps = canal ? (epg[canal.Id] || []).filter(p => fimPrograma(p) > f.base && inicioPrograma(p) < f.base + DUAS_HORAS) : [];
        const i = ps.findIndex(p => p.Id === selecionado?.Id);
        const proximo = ps[i + (t === 'direita' ? 1 : -1)];
        f.horario = proximo ? inicioPrograma(proximo) : t === 'direita' ? Math.max(f.horario + MEIA_HORA, selecionado ? fimPrograma(selecionado) : 0) : f.base - MEIA_HORA;
        if (f.horario < f.base || f.horario >= f.base + DUAS_HORAS) f.base = meiaHora(f.horario);
      }
    }
    atualizar();
  });
  const ci = Math.max(0, categorias.indexOf(f.categoria)), c0 = Math.max(0, ci - 4);
  const xAgora = (agora - f.base) / DUAS_HORAS * LARGURA;
  if (!pode(sessao, 'tvaovivo') || erro) return <EstadoTela oculto={oculto} aoVoltar={p.aoFechar} texto={erro || 'Sem acesso à TV ao vivo neste servidor.'} acoes={[
    ...(erro ? [{nome:'Tentar de novo',fazer:()=>setTentativa(n=>n+1)}] : []),
    {nome:p.aoServidores ? 'Trocar de servidor' : 'Voltar',fazer:p.aoServidores || p.aoFechar},
  ]} />;
  if (carregando && !lista.length) return <div class={'tela' + (oculto ? ' oculto' : '')}><Esqueleto /></div>;
  return <div class={'tela canais' + (oculto ? ' oculto' : '')} data-horario={f.horario} data-canal={f.canal} data-zona={f.zona}>
    <header class="canais-topo"><h1>Canais</h1><span>{filtrados.length} canais · TV ao vivo</span></header>
    <nav class="canais-categorias">{categorias.slice(c0, c0 + 7).map(c => <span key={c} class={(c === f.categoria ? ' escolhida' : '') + (f.zona === 'categorias' && c === f.categoria ? ' foco' : '')}>{c}</span>)}</nav>
    <section class={'canais-previa' + (apagada ? ' apagada' : '')}>
      <div><small>{previa.canal?.Name || 'TV AO VIVO'}</small><h2>{previa.programa?.Name || previa.canal?.Name || 'Carregando…'}</h2>
        <p>{previa.programa && `${hora(inicioPrograma(previa.programa))} – ${hora(fimPrograma(previa.programa))}`}</p><p class="canais-sinopse">{previa.programa?.Overview || 'Escolha um canal para assistir.'}</p></div>
      {previa.programa?.ImageTags?.Primary ? <img class="programa-arte" src={`${sessao.servidor}/Items/${encodeURIComponent(previa.programa.Id)}/Images/Primary?maxWidth=600&maxHeight=336`} alt="" /> : previa.canal && imagemCanal(sessao, previa.canal) && <img src={imagemCanal(sessao, previa.canal)} alt="" />}
    </section>
    <>
      <section class="canais-guia"><h2>Guia <small>{hora(f.base)} – {hora(f.base + DUAS_HORAS)}</small></h2>
        <div class="canais-horas">{[0,1,2,3].map(i => <span key={i} style={{ left: i * LARGURA / 4, opacity: Math.abs(i * LARGURA / 4 - xAgora) < 90 ? 0 : 1 }}>{hora(f.base + i * MEIA_HORA)}</span>)}
          {xAgora >= 0 && xAgora < LARGURA && <b class="canais-agora-hora" style={{ transform: `translateX(${xAgora}px)` }}>{hora(agora)}</b>}</div>
        <div class="canais-linhas">{linhas.map((c, i) => {
          const ps = (epg[c.Id] || []).filter(p => fimPrograma(p) > f.base && inicioPrograma(p) < f.base + DUAS_HORAS), focado = f.zona === 'guia' && f.canal === j.inicio + i;
          const atual = programaAtual(c), seguinte = ps.find(p => inicioPrograma(p) >= (atual ? fimPrograma(atual) : agora));
          const sel = focoNoHorario(ps, f.horario), img = imagemCanal(sessao,c);
          return <div class="canal-linha" key={c.Id} data-id={c.Id}><div class="canal-nome">{img && <img src={img} alt="" />}<span>{c.ChannelNumber || c.Number} {c.Name}</span></div>
            <div class="canal-programas">{ps.length ? ps.map(pr => {
              const g = celula(pr, f.base, LARGURA); if (!g.largura) return null;
              return <div key={pr.Id} data-programa={pr.Id} class={'canal-programa' + (focado && sel?.Id === pr.Id ? ' foco' : '') + (noAr(pr, agora) ? ' no-ar' : '') + (fimPrograma(pr) <= agora ? ' passado' : '')} style={{ left: g.x, width: Math.max(0, g.largura - 4) }}>
                {g.largura >= 96 && <><small>{rotuloPrograma(pr, agora, seguinte) || hora(inicioPrograma(pr))}</small><strong>{pr.Name}</strong></>}</div>;
            }) : <div class={'canal-programa sem-epg' + (focado ? ' foco' : '')}>Programação indisponível · OK para assistir</div>}</div>
          </div>;
        })}
        </div>
        {erroGuia && <p class="canais-aviso">{erroGuia}</p>}
      </section>
      {!filtrados.length && <p>{lista.length ? 'Nenhum canal nesta categoria. Escolha Todos.' : 'Nenhum canal disponível neste servidor.'}</p>}
    </>

    {ficha && <div class="canais-ficha" role="dialog" aria-label="Programa"><small>{hora(inicioPrograma(ficha))} – {hora(fimPrograma(ficha))}</small><h1>{ficha.Name}</h1><p data-rolavel="true" ref={leitura}>{ficha.Overview || 'Sinopse indisponível.'}</p></div>}
  </div>;
}
