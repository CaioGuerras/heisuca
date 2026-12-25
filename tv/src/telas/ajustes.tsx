/* Tela de Ajustes (etapa 4): permissão de envio de diagnóstico, tema, áudio e legenda preferidos (valem no próximo vídeo aberto), as últimas reproduções
   (diagnóstico), as Medidas, o Sobre (mesmo texto e ordem do site, sem links: o endereço vai escrito) e Sair da conta.
   ↑/↓ andam; ←/→ ou OK trocam o valor; OK abre as outras. Painel aberto: ↑/↓ rolam e Voltar fecha.
   No Estável as ferramentas de teste do Diagnóstico ficam escondidas: → 7 vezes seguidas com o Sobre aberto liga e
   desliga nesta TV (nucleo/ferramentas.ts). */
import { useEffect, useRef, useState } from 'preact/hooks';
import { AUDIOS, LEGENDAS, TEMAS, ENVIOS, girar, type Opcao, type Preferencias } from '../nucleo/ajustes.ts';
import { linhasDoHistorico } from '../nucleo/historico.ts';
import { historico, mudarPreferencia, preferencias } from '../preferencias.ts';
import { aoMudar, estado } from '../medidas.ts';
import { abrirProva } from '../diagnostico.ts';
import { pilhaVoltar } from '../teclado.ts';
import type { Rota } from '../rotas.ts';
import { useFocoLembrado, useTela, type PropsTela } from './casca.tsx';
import { canalTv, novidadeAtual, ouvirNovidade } from '../atualizacao.ts';
import { pastaDoCanal, type Novidade } from '../nucleo/versao.ts';
import { LG } from '../nucleo/lg.ts';
import { BASICAS, EXTRAS, contarToque, novaSequencia, soltar, TOQUES } from '../nucleo/ferramentas.ts';
import { FERRAMENTAS_ESCONDIDAS, alternarFerramentas, ferramentas } from '../ferramentas.ts';

type Linha = 'envio' | 'diagnostico' | 'roteiro' | 'autoteste' | 'player' | 'fps' | 'tema' | 'audio' | 'legenda' | 'historico' | 'medidas' | 'sobre' | 'sair';
export const LINHAS: Linha[] = ['audio', 'legenda', ...(TEMAS.length > 1 ? ['tema'] as Linha[] : []), 'envio', 'diagnostico', 'sobre', 'sair'];
export const DIAGNOSTICO: Linha[] = [...BASICAS, ...(ferramentas.ligadas ? EXTRAS : [])];
/** Refaz o Diagnóstico depois da sequência; o mesmo array, porque o Teste completo lê DIAGNOSTICO.indexOf. */
function aplicarFerramentas() { DIAGNOSTICO.length = 0; DIAGNOSTICO.push(...BASICAS, ...(ferramentas.ligadas ? EXTRAS : [])); }
const LISTAS: Partial<Record<Linha, Opcao<string>[]>> = { envio: ENVIOS, tema: TEMAS, audio: AUDIOS, legenda: LEGENDAS };
const NOMES: Record<Linha, string> = {
  envio: 'Enviar diagnóstico', diagnostico: 'Diagnóstico', roteiro: 'Teste completo', autoteste: 'Autoteste da grade', player: 'Player de prova', fps: 'Contador de fps', tema: 'Tema', audio: 'Áudio preferido', legenda: 'Legenda preferida', historico: 'Últimas reproduções',
  medidas: 'Medidas', sobre: 'Sobre', sair: 'Sair da conta',
};
const DICAS: Partial<Record<Linha, string>> = {
  historico: 'Como os últimos vídeos abriram nesta TV: direto ou convertido, tempo até tocar, legenda',
  medidas: 'Fluidez da tela, memória e erros',
  sobre: 'Versão, código aberto e agradecimentos',
};
const ROLAR = 120;   // px por toque no painel

interface Props extends PropsTela { aoAbrir(r: Rota): void; aoSairDaConta(): void }

export function Ajustes(p: Props) {
  const foco = useFocoLembrado('ajustes', () => ({ i: 0 }));
  const [i, setI] = useState(foco.current.i);
  const [diagnostico, setDiagnostico] = useState(false);
  const linhas = diagnostico ? DIAGNOSTICO : LINHAS;
  const [pref, setPref] = useState<Preferencias>(preferencias);
  const [painel, setPainel] = useState<'sobre' | 'historico' | null>(null);
  const [aviso, setAviso] = useState<'ligadas' | 'desligadas' | null>(null);
  const seq = useRef(novaSequencia());
  const leitura = useRef<HTMLDivElement>(null);
  const [fps, setFps] = useState(estado.fps);
  useEffect(() => aoMudar(() => setFps(estado.fps)), []);
  const [nova, setNova] = useState<Novidade | null>(novidadeAtual);

  useEffect(() => ouvirNovidade(setNova), []);

  useEffect(() => {
    if (!painel) { setAviso(null); seq.current = novaSequencia(); return; }
    if (leitura.current) leitura.current.scrollTop = 0;
    const tirar = pilhaVoltar.empilhar(() => setPainel(null));
    if (!FERRAMENTAS_ESCONDIDAS || painel !== 'sobre') return tirar;
    const subiu = () => soltar(seq.current);
    document.addEventListener('keyup', subiu);
    return () => { tirar(); document.removeEventListener('keyup', subiu); };
  }, [painel]);

  useEffect(() => {
    if (diagnostico && !painel) return pilhaVoltar.empilhar(() => { setDiagnostico(false); setI(LINHAS.indexOf('diagnostico')); });
  }, [diagnostico, painel]);

  function trocar(l: Linha, passo: 1 | -1) {
    const lista = LISTAS[l];
    if (!lista) return;
    const k = l as keyof Preferencias;
    const v = girar(lista, pref[k] as string, passo) as never;
    mudarPreferencia(k, v);
    setPref({ ...pref, [k]: v });
  }

  useTela(p, (t) => {
    if (painel) {
      if ((t === 'baixo' || t === 'cima') && leitura.current) leitura.current.scrollTop += t === 'baixo' ? ROLAR : -ROLAR;
      else if (t === 'ok') setPainel(null);
      else if (t === 'direita' && painel === 'sobre' && FERRAMENTAS_ESCONDIDAS && contarToque(seq.current, performance.now())) {
        alternarFerramentas(); aplicarFerramentas();
        setAviso(ferramentas.ligadas ? 'ligadas' : 'desligadas');
        if (leitura.current) leitura.current.scrollTop = 0;
      }
      return;
    }
    const l = linhas[i];
    if (t === 'cima' || t === 'baixo') {
      const n = Math.max(0, Math.min(linhas.length - 1, i + (t === 'cima' ? -1 : 1)));
      if (!diagnostico) foco.current.i = n; setI(n);
    } else if (t === 'esquerda' || t === 'direita') trocar(l, t === 'esquerda' ? -1 : 1);
    else if (t === 'ok') {
      if (l === 'diagnostico') { setDiagnostico(true); setI(0); }
      else if (LISTAS[l]) trocar(l, 1);
      else if (l === 'historico' || l === 'sobre') setPainel(l);
      else if (l === 'medidas') p.aoAbrir({ tela: 'medidas' });
      else if (l === 'fps') { mudarPreferencia('fps', !pref.fps); setPref({ ...pref, fps: !pref.fps }); }
      else if (l === 'roteiro' || l === 'autoteste' || l === 'player') { p.aoFechar(); window.setTimeout(() => abrirProva(l), 0); }
      else if (l === 'sair') p.aoSairDaConta();
    }
  });

  return (
    <div class={'tela ajustes' + (p.oculto ? ' oculto' : '')}>
      <h1>{diagnostico ? 'Diagnóstico' : 'Ajustes'}</h1>
      <div class="ajustes-lista"><div style={{ transform: `translate3d(0,${-Math.max(0, i - 9) * 76}px,0)` }}>
        {linhas.map((l, n) => {
          const lista = LISTAS[l];
          const op = lista && lista.find(o => o.valor === pref[l as keyof Preferencias]);
          return (
            <div key={l}>
              {!diagnostico && (l === 'audio' || l === 'tema' || (l === 'envio' && TEMAS.length <= 1)) && <div class="ajustes-grupo">{l === 'audio' ? 'Reprodução' : 'Aplicativo'}</div>}
            <div class={'ajustes-linha' + (n === i && !painel && !p.oculto ? ' foco' : '') + (l === 'sair' ? ' perigo' : '')}>
              <div class="ajustes-textos">
                <div class="ajustes-nome">{NOMES[l]}</div>
                <div class={'ajustes-dica' + (l === 'sobre' && nova ? ' ajustes-nova' : '')}>
                  {l === 'envio' && pref.envio === 'nao' && ferramentas.ligadas ? 'As ferramentas de teste estão ligadas nesta TV e enviam mesmo assim' : op ? op.dica : l === 'sobre' && nova ? `Versão nova ${nova.versao} disponível` : DICAS[l] || ''}
                </div>
              </div>
              {['diagnostico', 'sobre', 'historico', 'medidas', 'roteiro', 'autoteste', 'player'].includes(l) && <div class="ajustes-abrir">›</div>}
              {l === 'fps' && <div class="ajustes-valor">{pref.fps ? `${fps} fps` : 'Desligado'}</div>}
              {op && <div class="ajustes-valor"><span class="ajustes-seta">‹</span>{op.nome}<span class="ajustes-seta">›</span></div>}
            </div></div>
          );
        })}
      </div></div>
      {painel && (
        <div class="ajustes-painel">
          <div class="ajustes-painel-trilho" ref={leitura} data-rolavel="true">
            {painel === 'sobre' ? <Sobre nova={nova} aviso={aviso} /> : <Historico />}
          </div>
        </div>
      )}
    </div>
  );
}

function Historico() {
  const l = historico();
  return (
    <>
      <h2>Últimas reproduções</h2>
      {l.length === 0 && <p class="ajustes-fraco">Nada ainda. Cada vídeo aberto nesta TV entra aqui ao fechar.</p>}
      {l.map((r) => {
        const [a, b] = linhasDoHistorico(r);
        return <div key={r.quando} class={'ajustes-hist' + (r.erro ? ' erro' : '')}><div>{a}</div><div class="ajustes-fraco">{b}</div></div>;
      })}
    </>
  );
}

const BIBLIOTECAS = [ ['Preact', 'MIT', 'a base do app'], ['JASSUB', 'MIT', 'legendas ASS'], ['Phosphor Icons', 'MIT', 'ícones do menu']];

/* Mesmo texto e ordem do Sobre do site (src/telas/Paginas.tsx) e do app Android (docs/SOBRE_UNICO.md). */
function Sobre({ nova, aviso }: { nova: Novidade | null; aviso: 'ligadas' | 'desligadas' | null }) {
  const canal = canalTv();
  return (
    <div class="sobre-tv">
      <h1>Sobre</h1>
      <div class="marca">HEISUCA</div>
      <p class="sobre-tv-slogan">O mundo pode esperar.</p>
      <p class="ajustes-fraco">Versão {__HS_TV_VERSAO__}{canal === 'teste' ? ' (teste)' : ''} ({__HS_TV_COMPILACAO__})</p>
      {FERRAMENTAS_ESCONDIDAS && (aviso || ferramentas.ligadas) && (
        <div class="sobre-tv-cartao sobre-tv-ferramentas">
          {ferramentas.ligadas
            ? <><b>Ferramentas de teste ligadas nesta TV</b><p>Teste completo, Autoteste, Player de prova e Contador de fps em Ajustes › Diagnóstico; no Início, a amarela roda o Teste completo. → {TOQUES} vezes aqui desliga.</p></>
            : <><b>Ferramentas de teste desligadas</b><p>O Diagnóstico volta a mostrar só as Últimas reproduções e as Medidas.</p></>}
        </div>
      )}
      {nova && (
        <div class="sobre-tv-cartao sobre-tv-nova">
          <b>Versão nova: {nova.versao}</b>
          {nova.notas && <p>{nova.notas}</p>}
          <p>Para instalar por cima, sem perder a conta, use no computador o mesmo programa da primeira instalação, com o endereço:</p>
          <p class="sobre-tv-endereco">heisuca.docaio.com.br/pacotes/tv/{pastaDoCanal(nova.canal, LG)}/{nova.arquivo}</p>
        </div>
      )}

      <h2>Código aberto</h2>
      <p class="ajustes-fraco">Licença GPL-3.0</p>
      <p>O Heisuca é software livre: qualquer pessoa pode ver, estudar e melhorar o código.</p>
      <p class="sobre-tv-endereco">github.com/CaioGuerras/heisuca</p>

      <h2>Agradecimentos</h2>
      <div class="sobre-tv-cartao"><b>Rosiel Victor</b><p>Por sempre apoiar a fazer essas coisas rsrs.</p><p class="sobre-tv-endereco">all.dev.br</p></div>
      <div class="sobre-tv-cartao"><b>Locadora</b><p>Por até rir às vezes mas sempre me encorajar a evoluir, mesmo que cheio de HnR no site.</p><p class="sobre-tv-endereco">locadora.cc</p></div>

      <h2>Bibliotecas e licenças</h2>
      {BIBLIOTECAS.map(([n, lic, uso]) => <p key={n}><b>{n}</b> · <span class="ajustes-fraco">{uso} · {lic}</span></p>)}

      <h2>Apoiar o Heisuca</h2>
      <p class="ajustes-fraco">No site, em Sobre → Apoiar o Heisuca.</p>

      <p class="sobre-tv-dedicatoria">Feito com amor, para Isis e Heitor</p>
      <p class="ajustes-fraco">Em parceria com IA: Claude, Codex e Gemini.</p>
    </div>
  );
}
