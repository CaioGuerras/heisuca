import { LG } from '../nucleo/lg.ts';
import { medirLogo, alinharLogo } from '../comp/marca-obra.tsx';
import { lembrarCanal, programas } from '../canais-api.ts';
import { fimPrograma, hora, inicioPrograma, meiaHora, noAr, terminaPrograma, type Canal, type Programa } from '../nucleo/canais.ts';
import { modoTeste } from '../modo-teste.ts';
import { nomeIdioma } from '../nucleo/midia.ts';
import { linhasInformacoes, versoesInformacoes, focoInicialInformacoes, juntarFontes, montarInformacoes, moverInfo, type Informacoes } from '../nucleo/informacoes.ts';
/* Player (etapas 3 e 4): AVPlay (plano de vídeo abaixo da página) com o caminho que o servidor escolheu (direto ou HLS),
   estados, painel de Áudio e Legendas e relato ao Jellyfin (Continuar assistindo).
   Etapa 4: faixas iniciais pela preferência dos Ajustes, protetor de tela desligado enquanto o player está aberto, pausa
   quando a TV troca de app, Pular abertura/créditos pelos capítulos, Próximo episódio com contagem e um resumo de cada
   reprodução (histórico nos Ajustes e telemetria sem o título).
   Legenda: toda nossa. ASS pelo JASSUB (um só por app, legenda.ts), texto (SRT/VTT) em DOM pelo relógio do AVPlay,
   imagem (PGS) o servidor grava no vídeo, reabrindo em HLS no mesmo ponto.
   Teclas: OK/Tocar-pausar (com o botão de pulo na tela, OK pula) · ←/→ 10/30/60 s ao segurar (juntadas num salto só) ·
   Áudio e legendas (↑/Azul), Informações (↓/Amarela) · Vermelha/Verde: atraso da legenda −/+100 ms · Amarela: informações · Parar/Voltar sai.
   No fim com próximo episódio: OK assiste já, Voltar cancela a contagem, Tocar recomeça este. */
import { useEffect, useRef, useState } from 'preact/hooks';
import { Icone } from '../comp/icone.tsx';
import { puloEm, textoDoPulo, type Pulo } from '@site/player/capitulos.ts';
import { dadosTitulo, logo, EPISODIO_PROVA, seguinte, type Item, type Sessao } from '../jf.ts';
import { abrir, avplayFalso, avplayReal, faixaAtual, faixas, fechar, Relogio, type AvPlay } from '../avplay.ts';
import { acrescentarFontes, guardarLegenda, prepararLegenda, rodarLegenda, type Legenda } from '../legenda.ts';
import { anotar, comecar, descreverErro, enviar, mascarar, terminar } from '../medidas.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';
import {
  apresentarFaixas, audioDireto, criarFocoPainel, DESLIGADA, faixaTextoAv, falasEm, formatoLegenda, hms, lerVtt, limparFalaAv, moverPainel, opcoesAudio,
  opcoesLegenda, Ritmo, videoSemDecodificador, type Fala, type FluxoMin, type FocoPainel, type OpcaoAudio, type OpcaoLegenda,
} from '../nucleo/player.ts';
import { encerrar, fontes, legendaAss, legendaVtt, LimiteTelas, planejar, relatar, type Fonte, type Pedido, type Plano } from '../reproducao.ts';
import { audioPreferido, legendaPreferida } from '../nucleo/ajustes.ts';
import { eventosAss } from '../nucleo/legenda-ass.ts';
import { dentroDoPrazo, type DentroDoPrazo } from '../nucleo/prazo.ts';
import { comPrazo, enquantoValer, erroDoArquivo, pedidoPassageiro, Ponto, PRAZO_ABRIR_MS, PRAZO_PEDIDO_MS, Reconexao, TRAVADO_S } from '../nucleo/reconexao.ts';
import { paraTelemetria, type Reproducao } from '../nucleo/historico.ts';
import { tempoRestante, terminaAs, proximaVersao, mostrarPausa, Arraste } from '../nucleo/player-hud.ts';
import { teclaDe } from '../nucleo/teclas.ts';
import { guardarReproducao, preferencias } from '../preferencias.ts';

type Estado = 'carregando' | 'tocando' | 'pausado' | 'buscando' | 'fim' | 'erro';
const ROTULO_ESTADO: Record<Estado, string> = {
  carregando: 'Carregando…', tocando: '', pausado: 'Pausado', buscando: 'Buscando…', fim: 'Terminou', erro: 'Erro',
};
const SEM_CONEXAO = 'A conexão com o servidor caiu e não voltou. Confira a internet e tente de novo.';

interface Vista {
  episodio: boolean; logo: string; pausaInfo: boolean; infoFoco: number; ficha: Informacoes | null; erroFoco: number; versoes: string[];
  titulo: string; sub: string; estado: Estado; religando: boolean; alvo: number; visivel: boolean;
  aviso: string; erro: string; fala: string; atraso: number;
  painel: boolean; foco: FocoPainel; audios: OpcaoAudio[]; legendas: OpcaoLegenda[]; audioSel: number; legendaSel: number;
  info: boolean;
  pulo: Pulo | null; prox: string; conta: number;   // prox: nome do próximo episódio ('' = sem); conta: segundos (-1 = parada)
}

const PRAZO_FONTES_MS = 1500; // a legenda não espera mais que isto pelas fontes; o resto entra depois
const CONTAGEM = 10; // s até abrir o próximo episódio sozinho
const mesmoPulo = (a: Pulo | null, b: Pulo | null) => a === b || !!a && !!b && a.tipo === b.tipo && a.ate === b.ate;

/** Protetor de tela da TV (webapis.appcommon). Fora da TV não faz nada. */
function protetorDeTela(ligado: boolean) {
  try {
    const ac = (window as unknown as { webapis?: { appcommon?: { setScreenSaver(s: number): void; AppCommonScreenSaverState: Record<string, number> } } }).webapis?.appcommon;
    if (ac) ac.setScreenSaver(ac.AppCommonScreenSaverState[ligado ? 'SCREEN_SAVER_ON' : 'SCREEN_SAVER_OFF']);
  } catch (e) { anotar('protetor.falha', descreverErro(e)); }
}

function rotular(f: FluxoMin) {
  const idioma = nomeIdioma(f.Language, [f.Title, f.DisplayTitle].filter(Boolean).join(' '));
  return {
    nome: (idioma === 'Idioma não informado' ? f.Title || f.DisplayTitle || 'Faixa sem nome' : idioma) + (f.IsForced ? ' (forçada)' : ''),
    detalhe: f.IsForced ? 'Somente partes do vídeo' : /\b(aac|e?ac3|dts|truehd|flac|opus|h264|hevc|stereo|estéreo)\b/i.test(f.Title || f.DisplayTitle || '') ? '' : f.Title || f.DisplayTitle || '',
  };
}
const VISIVEIS = Math.max(1, Math.floor((1080 - 250) / 72)); // linhas por coluna no painel

/** Janela de até VISIVEIS opções em volta do foco (o painel não rola). */
function janela<T>(l: T[], foco: number): [T[], number] {
  const ini = Math.max(0, Math.min(foco - (VISIVEIS >> 1), l.length - VISIVEIS));
  return [l.slice(ini, ini + VISIVEIS), ini];
}

function tituloDe(p: Plano): [string, string] {
  const i = p.item;
  if (i.Type === 'Episode' && i.SeriesName) {
    const ep = i.ParentIndexNumber !== undefined && i.IndexNumber !== undefined ? `T${i.ParentIndexNumber}:E${i.IndexNumber} · ` : '';
    return [i.SeriesName, ep + i.Name];
  }
  return [i.Name, i.ProductionYear ? String(i.ProductionYear) : ''];
}

export function Player({ sessao, id, inicio, aoVivo, aoSair, aoProximo }: {
  sessao: Sessao; id?: string; inicio?: number; aoVivo?: { canal: Canal; lista: Canal[] }; aoSair(): void; aoProximo?(id: string): void;
}) {
  const [canalVivo, setCanalVivo] = useState(aoVivo?.canal);
  const [programacaoViva, setProgramacaoViva] = useState<Programa[]>([]);
  const [agoraVivo, setAgoraVivo] = useState(Date.now());
  const atualVivo = programacaoViva.find(p => noAr(p, agoraVivo)) || (canalVivo?.CurrentProgram && noAr(canalVivo.CurrentProgram, agoraVivo) ? canalVivo.CurrentProgram : undefined);
  const proximoVivo = programacaoViva.find(p => inicioPrograma(p) >= (atualVivo ? fimPrograma(atualVivo) : agoraVivo));
  const casaLegenda = useRef<HTMLDivElement>(null);
  const tempoDom = useRef<HTMLSpanElement>(null);
  const totalDom = useRef<HTMLSpanElement>(null);
  const horaDom = useRef<HTMLDivElement>(null);
  const fimDom = useRef<HTMLSpanElement>(null);
  const barraDom = useRef<HTMLDivElement>(null);
  const cursorDom = useRef<HTMLDivElement>(null);
  const acoes = useRef<(acao: string) => void>(() => {});
  const real = useRef(avplayReal());
  const [v, setV] = useState<Vista>({
    episodio: false, logo: '', pausaInfo: false, infoFoco: 0, ficha: null, erroFoco: 0, versoes: [],
    titulo: 'Carregando…', sub: '', estado: 'carregando', religando: false, alvo: -1, visivel: true, aviso: '', erro: '',
    fala: '', atraso: 0, painel: false, foco: criarFocoPainel(0, 0), audios: [], legendas: [DESLIGADA], audioSel: -1,
    legendaSel: -1, info: false, pulo: null, prox: '', conta: -1,
  });
  const vr = useRef(v);
  const mudar = (p: Partial<Vista>) => { vr.current = { ...vr.current, ...p }; setV(vr.current); };

  useEffect(() => {
    const raiz = document.documentElement;
    raiz.classList.add('modo-player');
    if (LG) raiz.classList.add('sem-plano');
    const av: AvPlay = real.current || avplayFalso();
    anotar('avplay', real.current ? 'real' : 'falso');
    const relogio = new Relogio(av);
    const ritmo = new Ritmo(10_000);
    let alvoId = id || EPISODIO_PROVA;
    let canalAtual = aoVivo?.canal;
    let vivo = true;
    let ultimaAtividade = performance.now();
    let fonteEscolhida: string | undefined;
    let plano: Plano | null = null;
    let geracao = 0;            // cada abertura (e reabertura) tem a sua; resposta de uma antiga é descartada
    let bufferizando = false;
    let terminou = false;
    let audioSel = -1, legendaSel = -1;   // índices do Jellyfin; sobrevivem à reabertura
    let escolhido = false;
    let ultimoPedido: Pedido = {};
    let retomarEm = 0;   // onde o OK da tela de erro retoma                 // a escolha inicial (preferência PT) já foi feita
    let atrasoMs = 0;
    let leg: Legenda | null = null;
    let falas: Fala[] | null = null;
    // legenda embutida do Plex no direto: o AVPlay lê a faixa do próprio arquivo e entrega a fala na hora; vale até o
    // texto do servidor chegar (a extração no servidor lê o arquivo inteiro e passou de 1 min num servidor remoto)
    let textoAv: { desde: number; eventos: number; primeiroMs: number } | null = null;
    let falaAv: Fala | null = null;
    let filaLegenda: Promise<void> = Promise.resolve();
    let geracaoLegenda = 0;
    let tirarPainel: (() => void) | null = null;
    let tirarInfo: (() => void) | null = null;
    let prox: Item | null = null;      // episódio seguinte (pedido depois da 1ª abertura)
    let pediuProx = false;
    let ultimoPlano: Plano | null = null;
    // resumo da reprodução (histórico e telemetria)
    let inicioAbertura = -1; // 1º pedido de reprodução; abriuMs conta as tentativas (replanejar, HLS) juntas
    let abriuMs = -1, assistiuS = 0, saltos = 0, trocasAudio = 0, reaberturas = 0, quadros = 0, pulados = 0, ultimoErro = '';
    let tiqueAnterior = 0;
    // troca de áudio que reabriu: o pedido que tocava antes, para voltar a ele se o servidor recusar o novo
    // (g = geração da abertura com o áudio novo: outra abertura no meio invalida a volta)
    let voltarAudio: { pedido: Pedido; audio: number; g: number } | null = null;
    /** A abertura `g` era a troca de áudio e falhou: volta ao áudio anterior (pedido explícito: o PUT da tentativa
     *  recusada já mudou o áudio marcado na parte do Plex). */
    const voltarAoAudio = (g: number, e: unknown, desde: number, pausado: boolean): boolean => {
      const volta = voltarAudio;
      if (!volta || volta.g !== g || e instanceof LimiteTelas) return false;
      voltarAudio = null;
      anotar('audio.troca_recusada', mascarar(descreverErro(e)));
      audioSel = volta.audio;
      mudar({ audioSel });
      avisar('O servidor não liberou este áudio na TV. Voltei ao anterior.');
      void iniciar({ ...volta.pedido, audio: volta.audio >= 0 ? volta.audio : undefined }, desde, pausado);
      return true;
    };
    comecar('player');
    protetorDeTela(false);

    const posicao = () => ({ segundos: relogio.segundos(), pausado: estadoAv() === 'PAUSED', audio: audioSel >= 0 ? audioSel : undefined,
      legenda: legendaSel >= 0 ? legendaSel : undefined });
    const estadoAv = () => { try { return av.getState(); } catch { return 'NONE'; } };
    const chaveRitmo = () => `${estadoAv() === 'PAUSED' ? 'pausado' : 'tocando'}|${audioSel}|${legendaSel}`;
    /** Relata agora (troca de faixa, salto) e zera o ritmo com a chave atual, para o tique seguinte não repetir. */
    const relatarJa = () => {
      if (!plano) return;
      ritmo.deve(performance.now(), chaveRitmo(), true);
      void relatar(sessao, plano, 'progresso', posicao());
    };
    const semResposta = new Map<Plano, ReturnType<typeof posicao>>();   // fins de sessão que o servidor ainda não confirmou
    /** Encerra a sessão de reprodução no servidor (Stopped e, no HLS, a conversão) uma vez só. */
    const fecharPlano = (pos = posicao()) => {
      const p = plano;
      plano = null;
      if (!p) return;
      semResposta.set(p, pos);
      void encerrar(sessao, p, pos).then(chegou => { if (chegou) semResposta.delete(p); });
    };
    /** O servidor voltou: repete, uma vez, o fim que se perdeu na queda (senão ele segue contando a tela e convertendo). */
    const repetirFins = () => {
      semResposta.forEach((pos, p) => { void encerrar(sessao, p, pos); });
      semResposta.clear();
    };
    const falhar = (msg: string, e?: unknown) => {
      anotar('player.falha', { msg, erro: e ? mascarar(descreverErro(e)) : undefined });
      ultimoErro = msg;
      mudar({ estado: 'erro', religando: false, erro: msg, visivel: true, pausaInfo: false, painel: false, info: false, erroFoco: 0 });
      fecharPainel(); fecharInfo();
      if (!ultimoPlano) {
        void dadosTitulo(sessao, alvoId).then(d => {
          if (!vivo || ultimoPlano) return;
          const i = d.alvo || d.titulo;
          const [titulo, sub] = tituloDe({ item: i } as Plano);
          mudar({ titulo, sub, episodio: i.Type === 'Episode', logo: logo(sessao, i, 480),
            versoes: sessao.tipo === 'plex' ? [] : (i.Versoes || []).map(v => v.id) });
        }).catch(() => {});
      }
    };

    let apagarAviso = 0;
    const avisar = (aviso: string) => {
      mudar({ aviso });
      if (aviso) mostrarOsd();   // o aviso mora na barra: recolhida, ele não apareceria (ex.: falha da legenda)
      clearTimeout(apagarAviso);
      if (aviso) apagarAviso = window.setTimeout(() => { if (vivo) mudar({ aviso: '' }); }, 3500);
    };

    const ouvintes = {
      onbufferingstart: () => { bufferizando = true; },
      onbufferingcomplete: () => { bufferizando = false; },
      onsubtitlechange: (duracao: string, texto: string, tipo?: string) => {
        const a = textoAv;
        if (!a || falas || String(tipo) === '1') return;
        const t = limparFalaAv(texto);
        if (!t) { falaAv = null; return; }
        a.eventos++;
        if (a.primeiroMs < 0) a.primeiroMs = Math.round(performance.now() - a.desde);
        const ini = relogio.segundos(), ms = Number(duracao);
        falaAv = { ini, fim: ini + (ms > 0 && ms < 60_000 ? ms / 1000 : 4), texto: t };
      },
      onstreamcompleted: () => {
        terminou = true;
        // encerra já (Stopped no fim + para a conversão); recomeçar abre uma sessão nova
        const p = plano;
        if (p) fecharPlano({ ...posicao(), segundos: p.duracao || relogio.segundos() });
        geracaoLegenda++;   // legenda ainda baixando não volta depois do fim
        soltarLegenda();
        mudar({ estado: 'fim', visivel: true, pulo: null });
        if (prox) comecarContagem();
      },
      onerror: (e: string) => {
        // erro no meio: guarda o ponto e para tudo (Stopped + conversão + stop/close). Queda de rede volta sozinha;
        // o resto, e a queda que não voltou, espera o OK para tentar de novo
        if (!plano) return;
        const pausado = vr.current.religando && vr.current.estado === 'carregando' ? voltarPausado : vr.current.estado === 'pausado';
        retomarEm = (saltando || alvoMs >= 0) && vr.current.alvo >= 0 ? vr.current.alvo : ponto.segundos;
        geracao++;
        cancelarSalto();
        geracaoLegenda++;
        soltarLegenda();
        fecharPlano({ ...posicao(), segundos: retomarEm });   // o relógio do player já pode ter voltado a zero
        fechar(av);
        if (religacao.cabe && !erroDoArquivo(e)) {
          if (!religar(retomarEm, pausado, e)) falhar(SEM_CONEXAO, e);
          return;
        }
        falhar('A reprodução foi interrompida. Tente de novo ou escolha outra versão, se disponível.', e);
      },
    };
    /** Avisos presos à abertura `g`: o player antigo ainda pode falar depois de fechado, e não é sobre o vídeo novo. */
    function daAbertura(g: number): typeof ouvintes {
      const so = <A extends unknown[]>(f: (...a: A) => void) => (...a: A) => { if (vivo && g === geracao) f(...a); };
      return {
        onbufferingstart: so(ouvintes.onbufferingstart),
        onbufferingcomplete: so(ouvintes.onbufferingcomplete),
        onsubtitlechange: so(ouvintes.onsubtitlechange),
        onstreamcompleted: so(ouvintes.onstreamcompleted),
        onerror: so(ouvintes.onerror),
      };
    }

    /* ---------- legenda ---------- */

    function soltarLegenda() {
      if (leg) {
        anotar('jassub.quadros', { quadros: leg.quadros, pulados: leg.pulados });
        quadros += leg.quadros; pulados += leg.pulados;
        leg.parar(); leg = null;
      }
      if (casaLegenda.current) {
        casaLegenda.current.dataset.evento = '';
        guardarLegenda(casaLegenda.current);
      }
      pararTextoAv('solta');
      falas = null;
      if (vr.current.fala) mudar({ fala: '' });
    }

    /** Liga a faixa embutida no AVPlay (Plex, direto, legenda sem arquivo próprio). Devolve se ligou. */
    function ligarTextoAv(p: Plano, jf: number): boolean {
      if (p.tipo !== 'direto' || !p.plex) return false;
      const f = p.plex.faixas.find(x => x.id === jf && x.streamType === 3);
      if (!f || f.key) return false;   // externa: o arquivo vem pronto e rápido
      const textos = faixas(av).filter(x => x.tipo === 'TEXT');
      const i = faixaTextoAv(p.plex.faixas, jf, textos.map(x => x.indice));
      let formato = '';
      try { const x = JSON.parse(textos.find(y => y.indice === i)?.extra || '{}'); formato = String(x.fourCC || '') + '/' + String(x.subtitle_type ?? ''); } catch { /* extra_info não é JSON */ }
      anotar('legenda.av', { faixasAv: textos.length, embutidas: p.plex.faixas.filter(x => x.streamType === 3 && !x.key).length, escolhida: i, formato });
      if (i < 0) return false;
      try { if (av.setSilentSubtitle) av.setSilentSubtitle(false); av.setSelectTrack('TEXT', i); }
      catch (e) {
        anotar('legenda.av_falha', mascarar(descreverErro(e)));
        try { if (av.setSilentSubtitle) av.setSilentSubtitle(true); } catch { /* segue */ }
        return false;
      }
      textoAv = { desde: performance.now(), eventos: 0, primeiroMs: -1 };
      return true;
    }
    function pararTextoAv(motivo: string) {
      const a = textoAv;
      if (!a) return;
      textoAv = null; falaAv = null;
      anotar('legenda.av_fim', { motivo, eventos: a.eventos, primeiroMs: a.primeiroMs, durouS: Math.round((performance.now() - a.desde) / 1000) });
      try { if (av.setSilentSubtitle) av.setSilentSubtitle(true); } catch { /* segue */ }
    }

    /** Liga a legenda `jf` (índice do Jellyfin; -1 = desligada). Em fila: o JASSUB é um só e não aceita duas trocas ao
     *  mesmo tempo. Imagem não passa por aqui: reabre com o servidor gravando. */
    function ligarLegenda(jf: number) {
      const g = ++geracaoLegenda;
      const p = plano;
      pararTextoAv('troca');   // já: a fila pode esperar o servidor por mais de um minuto
      const vale = () => vivo && g === geracaoLegenda && !!p && p === plano;
      filaLegenda = filaLegenda.then(async () => {
        if (!vale() || !p) return;
        soltarLegenda();
        const op = vr.current.legendas.find(o => o.jf === jf);
        if (!op || op.tipo === 'nenhuma' || op.tipo === 'imagem') return;
        const t = performance.now();
        let vazia = false;
        try {
          if (op.tipo === 'texto') {
            ligarTextoAv(p, jf);
            // a legenda em texto do Plex sai de uma extração no servidor (já levou ~60 s, TV 13/12): avisa que vem
            const lenta = window.setTimeout(() => {
              if (vale() && !(textoAv && textoAv.eventos > 0)) avisar('Preparando a legenda no servidor…');
            }, 5000);
            let l: ReturnType<typeof lerVtt>;
            try { l = lerVtt(await enquantoValer(legendaVtt(sessao, p, jf), vale)); } finally { clearTimeout(lenta); }
            if (!vale()) return;
            falas = l;
            pararTextoAv('servidor');   // o texto do servidor segue o atraso ajustado e o salto
            anotar('legenda.texto', { falas: l.length, ms: Math.round(performance.now() - t) });
            return;
          }
          // ASS embutido no Plex: o AVPlay mostra a faixa (sem estilo) enquanto o servidor extrai (~26 s na TV, 13/12)
          ligarTextoAv(p, jf);
          const lenta = window.setTimeout(() => {
            if (vale() && !(textoAv && textoAv.eventos > 0)) avisar('Preparando a legenda no servidor…');
          }, 5000);
          // fontes: guardadas por anexo em reproducao.ts; o worker só recebe as de conteúdo novo (legenda.ts)
          let ass: string, fts: DentroDoPrazo<Fonte>;
          try {
            const pedidas = fontes(sessao, p);   // já começam junto com a legenda
            ass = await enquantoValer(legendaAss(sessao, p, jf), vale);
            fts = await dentroDoPrazo(pedidas, Math.max(0, PRAZO_FONTES_MS - (performance.now() - t)));
          } finally { clearTimeout(lenta); }
          if (!vale() || !casaLegenda.current) return;
          /** Sem ASS que preste: segue com o texto simples (o que veio, se for VTT/SRT; senão pede o VTT ao servidor). */
          const emTexto = async (motivo: string, veio: string) => {
            const l = veio === 'webvtt' || veio === 'srt' ? lerVtt(ass) : lerVtt(await enquantoValer(legendaVtt(sessao, p, jf), vale));
            if (!vale()) return;
            // nada que se leia: o AVPlay (se mostrando a faixa) segue; o catch abaixo avisa se não estiver
            if (!l.length) throw new Error(`legenda sem falas (${motivo}, ${veio})`);
            falas = l;
            pararTextoAv('servidor');
            anotar('legenda.texto', { falas: l.length, ms: Math.round(performance.now() - t), de: 'ass', motivo });
          };
          // o libass derruba o worker (exit(4)) com o que não é ASS: o Plex devolveu outra coisa na TV real (13/12)
          const formato = formatoLegenda(ass);
          if (formato !== 'ass') {
            anotar('legenda.ass_invalida', { bytes: ass.length, formato });   // só formato e tamanho: o texto nunca sai
            await emTexto('formato', formato);
            return;
          }
          // faixa só com cabeçalho (o servidor extraiu errado): tenta o texto simples e, se também vier vazio, diz isso
          if (!eventosAss(ass).length) {
            anotar('legenda.ass_vazia', { bytes: ass.length });
            vazia = true;
            await emTexto('vazia', formato);
            return;
          }
          const tj = performance.now();
          let r: Awaited<ReturnType<typeof prepararLegenda>>;
          try { r = await prepararLegenda(casaLegenda.current, ass, fts.prontas); }
          catch (e) {
            anotar('legenda.ass_falha', { bytes: ass.length, ms: Math.round(performance.now() - tj), erro: mascarar(descreverErro(e)) });
            if (!vale()) return;
            await emTexto('jassub', formato);
            return;
          }
          if (!vale()) { if (casaLegenda.current) guardarLegenda(casaLegenda.current); return; }
          pararTextoAv('ass');   // o JASSUB desenha com estilo: o texto do AVPlay sai
          anotar('legenda.ass', { bytes: ass.length, fontes: fts.prontas.length, faltam: fts.faltam, baixar_ms: Math.round(tj - t),
            jassub_ms: Math.round(performance.now() - tj), reaproveitou: r.reaproveitou, novas: r.novas });
          leg = rodarLegenda(r.j, () => relogio.segundos(), ass);
          leg.atrasoMs = atrasoMs;
          // o resto das fontes entra quando chegar, na mesma fila das trocas de legenda (o JASSUB é um só)
          if (fts.faltam) void fts.resto.then(tarde => {
            filaLegenda = filaLegenda.then(async () => {
              if (!vale() || !tarde.length) return;
              const novas = await acrescentarFontes(r.j, tarde);
              anotar('legenda.fontes_depois', { novas, ms: Math.round(performance.now() - t) });
            }).catch(e => { anotar('legenda.fontes_depois', { erro: mascarar(descreverErro(e)) }); });
          });
        } catch (e) {
          anotar('legenda.falha', `${op.tipo} ${Math.round(performance.now() - t)} ms ; ${vale() ? 'aberto' : 'fechado'} ; ` + mascarar(descreverErro(e)));
          // o AVPlay já mostrando a faixa embutida: segue com ele, sem aviso
          if (vale() && !(textoAv && textoAv.eventos > 0)) avisar(vazia ? 'Esta legenda está vazia no servidor.' : 'Não deu para carregar esta legenda.');
        }
      }).catch(() => { /* a fila segue */ });
    }

    /* ---------- abrir e reabrir ---------- */

    const religacao = new Reconexao();
    const ponto = new Ponto();
    let esperaReligar = 0;
    let voltarPausado = false;
    /** Queda da conexão: espera e abre de novo em `desde`, com o mesmo áudio e a mesma legenda. false = acabaram as tentativas. */
    function religar(desde: number, pausado: boolean, e: unknown): boolean {
      const s = religacao.proxima(e);
      if (s < 0) return false;
      anotar('player.religa', { tentativa: religacao.tentativa, espera: s, erro: mascarar(descreverErro(e)) });
      fecharPainel(); fecharInfo();
      mudar({ estado: 'carregando', religando: true, visivel: true, pausaInfo: false, pulo: null });
      voltarPausado = pausado;
      const g = geracao;
      clearTimeout(esperaReligar);
      esperaReligar = window.setTimeout(() => { if (vivo && g === geracao) void iniciar(ultimoPedido, desde, pausado); }, s * 1000);
      return true;
    }
    /** A pessoa pediu outra abertura: a contagem da queda anterior não vale mais. */
    function pararReligar() {
      clearTimeout(esperaReligar);
      religacao.zerar();
      mudar({ religando: false });
    }

    let aberto = false;     // esta abertura já chegou ao play
    let tempoVisto = -1;    // última leitura do relógio do vídeo e há quantos segundos ele não anda
    let paradoS = 0;
    /** Abre no ponto `desde` (s). `pedido` vai ao servidor (áudio no HLS, legenda gravada, forçar HLS). */
    async function iniciar(pedido: Pedido, desde: number, pausado = false) {
      const g = ++geracao;
      pedido = { ...pedido, fonteId: fonteEscolhida, aoVivo: canalAtual };
      if (canalAtual) desde = 0;
      ultimoPedido = pedido;
      retomarEm = desde;
      ponto.abriu(desde);
      aberto = false;
      paradoS = 0;
      const religando = religacao.tentativa > 0;
      const t0 = performance.now();
      if (inicioAbertura < 0) inicioAbertura = t0;
      terminou = false;
      bufferizando = false;   // a conexão que caiu não avisa mais
      ultimaAtividade = performance.now();
      mudar({ estado: 'carregando', erro: '', visivel: true, pausaInfo: false });
      let p: Plano;
      try {
        const plan = planejar(sessao, alvoId, pedido);
        p = await (religando ? comPrazo(plan, PRAZO_PEDIDO_MS, tarde => { void encerrar(sessao, tarde, { segundos: desde, pausado: false }); }) : plan);
      } catch (e) {
        if (!vivo || g !== geracao) return;
        // na reconexão, o limite de telas costuma ser a sessão que caiu e o servidor ainda não soltou
        const rede = religando && pedidoPassageiro(e);
        if (e instanceof LimiteTelas) repetirFins();
        if ((rede || religando && e instanceof LimiteTelas) && religar(desde, pausado, e)) return;
        if (rede) { falhar(SEM_CONEXAO, e); return; }
        if (voltarAoAudio(g, e, desde, pausado)) return;
        if (e instanceof LimiteTelas) falhar('Seu usuário já está assistindo no limite de telas. Feche outra tela e tente de novo.');
        else falhar('Não deu para abrir este vídeo.', e);
        return;
      }
      // plano que ninguém mais espera: encerra no ponto pedido (com zero, o servidor apagaria o Continuar assistindo)
      if (!vivo || g !== geracao) { void encerrar(sessao, p, { segundos: desde, pausado: false }); return; }
      repetirFins();
      if (!escolhido) {
        escolhido = true;
        const pref = preferencias();
        audioSel = audioPreferido(p.fluxos, pref.audio, p.audioPadrao);
        legendaSel = legendaPreferida(p.fluxos, audioSel, pref.legenda, p.legendaPadrao);
        // o servidor montou o plano com o áudio padrão do arquivo; se a nossa escolha é outra e não dá para trocar
        // depois com setSelectTrack (HLS, ou codec que a TV não toca), pede de novo já com o áudio certo
        const doServidor = p.audio !== undefined ? p.audio : p.audioPadrao;
        const fl = p.fluxos.find(f => f.Index === audioSel);
        if (audioSel >= 0 && audioSel !== doServidor && (p.tipo === 'hls' || !audioDireto(fl && fl.Codec))) {
          anotar('player.replaneja_audio', { de: doServidor, para: audioSel });
          if (p.aoVivo) void encerrar(sessao, p, { segundos: 0, pausado: false });
          void iniciar({ ...pedido, audio: audioSel }, desde, pausado);
          return;
        }
      }
      plano = p;
      ultimoPlano = p;
      fonteEscolhida = p.fonteId;
      const [titulo, sub] = tituloDe(p);
      if (p.gravada >= 0) legendaSel = p.gravada;
      anotar('player.plano', { tipo: p.tipo, metodo: p.metodo, como: p.como, audio: audioSel, legenda: legendaSel });
      mudar({ titulo, sub, episodio: p.item.Type === 'Episode', logo: logo(sessao, p.item, 480),
        versoes: sessao.tipo === 'plex' ? [] : (p.item.Versoes || []).map(v => v.id), legendas: apresentarFaixas(opcoesLegenda(p.fluxos, rotular)), legendaSel, audioSel });
      try {
        const abertura = abrir(av, p.url, daAbertura(g));
        await (religando ? comPrazo(abertura, PRAZO_ABRIR_MS) : abertura);
      } catch (e) {
        if (!vivo || g !== geracao) return;
        fechar(av);
        fecharPlano({ ...posicao(), segundos: desde });   // no HLS a conversão já pode ter começado no servidor
        // este arquivo já tocava: na reconexão, pedir conversão ao servidor não ajuda
        if (religando) {
          if (erroDoArquivo(e)) falhar('A TV não conseguiu abrir este vídeo.', e);
          else if (!religar(desde, pausado, e)) falhar(SEM_CONEXAO, e);
          return;
        }
        // direto que a TV recusou: o servidor tenta pelo HLS uma vez
        if (p.tipo === 'direto' && !pedido.semDireto) {
          anotar('player.direto_recusado', mascarar(descreverErro(e)));
          if (voltarAudio && voltarAudio.g === g) voltarAudio.g = g + 1;   // a volta vale também para a tentativa pelo HLS
          void iniciar({ ...pedido, semDireto: true, audio: audioSel }, desde, pausado);
        }
        else if (!voltarAoAudio(g, e, desde, pausado)) {
          // H.264 de 10 bits: o decodificador da TV não abre e o servidor (sem conversão de vídeo) só remonta o arquivo
          const sem = videoSemDecodificador(p.fluxos);
          falhar(sem ? 'Esta versão não é compatível com a TV. Tente outra versão ou peça uma versão convertida no servidor.'
            : 'A TV não conseguiu abrir este vídeo.', e);
        }
        return;
      }
      if (voltarAudio && voltarAudio.g === g) voltarAudio = null;   // o áudio novo abriu
      // saiu (ou reabriu) durante o prepareAsync: a limpeza já fechou, mas o preparo pode ter terminado depois
      if (!vivo) { fechar(av); return; }
      if (g !== geracao) return;
      const audiosAv = p.tipo === 'direto' ? faixas(av).filter(x => x.tipo === 'AUDIO').map(x => x.indice) : [];
      const audios = apresentarFaixas(opcoesAudio(p.fluxos, audiosAv, rotular));
      mudar({ audios });
      if (desde > 1) { try { av.seekTo(Math.floor(desde * 1000)); } catch (e) { anotar('player.inicio', descreverErro(e)); } }
      av.play();
      aberto = true;
      // a TV pode ter trocado de app enquanto abria: aí já começa pausado
      if (pausado || document.hidden) { try { av.pause(); } catch { /* fica tocando */ } }
      // no direto, o AVPlay começa no áudio marcado no arquivo; a preferência do usuário pode ser outra
      if (p.tipo === 'direto') {
        const op = audios.find(o => o.jf === audioSel);
        if (op && op.av >= 0 && faixaAtual(av, 'AUDIO') !== op.av) {
          try { av.setSelectTrack('AUDIO', op.av); } catch (e) { anotar('audio.inicial', descreverErro(e)); }
        }
      }
      if (canalAtual && !modoTeste.ativo) lembrarCanal(sessao, canalAtual.Id);
      anotar('player.abriu_ms', Math.round(performance.now() - t0));
      if (abriuMs < 0) abriuMs = Math.round(performance.now() - inicioAbertura);
      if (!pediuProx && p.item.Type === 'Episode' && p.item.SeriesId) {
        pediuProx = true;
        seguinte(sessao, p.item).then((i) => {
          if (!vivo || !i) return;
          prox = i;
          const ep = i.ParentIndexNumber !== undefined && i.IndexNumber !== undefined ? `T${i.ParentIndexNumber}:E${i.IndexNumber} · ` : '';
          mudar({ prox: ep + i.Name });
          if (vr.current.estado === 'fim') comecarContagem();
        }).catch((e) => anotar('proximo.falha', mascarar(descreverErro(e))));
      }
      void relatar(sessao, p, 'inicio', posicao());
      ritmo.deve(performance.now(), chaveRitmo(), true);
      if (p.gravada < 0) ligarLegenda(legendaSel); else soltarLegenda();
      mostrarOsd();
    }

    /** Fecha e abre de novo no mesmo ponto, com outro pedido ao servidor (sessão de reprodução nova). */
    function reabrir(pedido: Pedido, desde = relogio.segundos()) {
      const pausado = estadoAv() === 'PAUSED';
      reaberturas++;
      pararReligar();
      pararContagem();
      cancelarSalto();
      geracaoLegenda++;
      soltarLegenda();
      fecharPlano();
      fechar(av);
      void iniciar(pedido, desde, pausado);
    }
    /** Play da pessoa. O estado muda na hora: depois de pausa longa a conexão pode já ter caído, e a volta tem de ser tocando. */
    function tocar() {
      if (vr.current.estado === 'pausado') mudar({ estado: 'tocando' });
      const est = estadoAv();
      if (plano && (est === 'IDLE' || est === 'NONE')) { ouvintes.onerror('SEM_DADOS'); return; }   // morreu calado na pausa
      try { av.play(); } catch (e) { ouvintes.onerror(descreverErro(e)); }
    }

    /* ---------- escolhas do painel ---------- */

    async function escolherAudio(op: OpcaoAudio) {
      const p = plano;
      if (!p || op.jf === audioSel) return;
      const de = audioSel;
      trocasAudio++;
      const fl = p.fluxos.find(f => f.Index === op.jf);
      audioSel = op.jf;
      mudar({ audioSel });
      if (p.tipo === 'direto' && op.av >= 0 && audioDireto(fl && fl.Codec)) {
        const t = performance.now();
        try {
          av.setSelectTrack('AUDIO', op.av);
          anotar('audio.troca', { de, para: op.jf, ms: Math.round(performance.now() - t), reabriu: false });
          relatarJa();
          return;
        } catch (e) {
          anotar('audio.troca', { de, para: op.jf, erro: mascarar(descreverErro(e)), reabriu: true });
          voltarAudio = { pedido: ultimoPedido, audio: de, g: geracao + 1 };
          reabrir({ audio: op.jf, semDireto: true });   // plano B: o servidor entrega só esse áudio
          return;
        }
      }
      // HLS, ou áudio que a TV não toca (DTS, TrueHD): o servidor monta de novo com esse áudio
      anotar('audio.troca', { de, para: op.jf, reabriu: true, hls: p.tipo === 'hls', codec: String(fl && fl.Codec || ''), av: op.av });
      // se o servidor recusar (Plex de amigo sem conversão liberada, TV 13/12), volta ao que tocava em vez de fechar
      voltarAudio = { pedido: ultimoPedido, audio: de, g: geracao + 1 };   // reabrir → iniciar: a próxima geração
      reabrir({ audio: op.jf, gravar: p.gravada >= 0 ? p.gravada : undefined });
    }

    function escolherLegenda(op: OpcaoLegenda) {
      const p = plano;
      if (!p || op.jf === legendaSel) return;
      anotar('legenda.escolha', { de: legendaSel, para: op.jf, tipo: op.tipo });
      legendaSel = op.jf;
      mudar({ legendaSel });
      soltarLegenda(); // a faixa anterior não pode aparecer como prova da escolha nova enquanto a fila espera
      avisar('');
      if (op.tipo === 'imagem') { reabrir({ audio: audioSel, gravar: op.jf }); return; }
      // saindo de uma legenda gravada: volta a pedir ao servidor sem ela (pode voltar a ser direto)
      if (p.gravada >= 0) { reabrir({ audio: audioSel }); return; }
      ligarLegenda(op.jf);
      relatarJa();
    }

    /* ---------- salto: ←/→ juntadas num seekTo só ----------
       Na TV, jumpForward sem callback trava a página até o vídeo achar o ponto (0.0.2: 1,5 a 3,2 s). As teclas mudam o
       alvo; confirma 500 ms após keyup, ou 1200 ms sem repetição se não vier keyup. Um seek já em curso termina antes do próximo. */
    let alvoMs = -1;
    let esperaSalto = 0, esperaBusca = 0;
    let saltando = false;
    const arraste = new Arraste();
    let tirarArraste: (() => void) | null = null;
    const totalMs = () => { try { return av.getDuration(); } catch { return 0; } };
    function saltar(delta: number) {
      if (aoVivo) { avisar('Ao vivo'); return; }
      if (!plano || !['tocando', 'pausado', 'buscando'].includes(vr.current.estado)) return;
      const base = vr.current.alvo >= 0 ? vr.current.alvo * 1000 : relogio.segundos() * 1000;
      const alvo = arraste.mover(Math.sign(delta), performance.now(), base, totalMs());
      mudar({ alvo: alvo / 1000 });
      if (!tirarArraste) tirarArraste = pilhaVoltar.empilhar(() => { cancelarPrevia(); mostrarOsd(); });
      agendarArraste();
    }
    function agendarArraste() {
      clearTimeout(esperaSalto);
      esperaSalto = window.setTimeout(confirmarArraste, Math.ceil(arraste.espera(performance.now())) + 1);
    }
    function confirmarArraste() {
      const alvo = arraste.confirmar(performance.now());
      if (alvo === null) { if (arraste.alvo >= 0) agendarArraste(); return; }
      if (tirarArraste) { tirarArraste(); tirarArraste = null; }
      alvoMs = alvo;
      fazerSalto();
    }
    function cancelarPrevia() {
      arraste.cancelar();
      if (tirarArraste) { tirarArraste(); tirarArraste = null; }
      clearTimeout(esperaSalto);
      if (vr.current.alvo >= 0) mudar({ alvo: -1 });
    }
    function cancelarSalto() {
      cancelarPrevia();
      clearTimeout(esperaBusca);
      alvoMs = -1;
      saltando = false;
    }
    function fazerSalto() {
      if (!vivo || saltando || alvoMs < 0) return;
      const ms = Math.round(alvoMs);
      const gs = geracao;
      alvoMs = -1;
      saltando = true;
      saltos++;
      terminou = false;
      const t = performance.now();
      const acabou = (erro?: unknown) => {
        if (!vivo || gs !== geracao) return;   // a reabertura já zerou o salto
        saltando = false;
        anotar('player.salto', { ms: Math.round(performance.now() - t), para: ms, erro: erro ? descreverErro(erro) : undefined });
        if (erro) avisar('O salto falhou.');
        else ponto.saltou(ms / 1000);
        if (alvoMs >= 0) { clearTimeout(esperaBusca); esperaBusca = window.setTimeout(fazerSalto, 150); }
        else {
          if (arraste.alvo < 0) mudar({ alvo: -1 });
          relatarJa();
        }
      };
      try { av.seekTo(ms, () => acabou(), (e) => acabou(e || 'erro')); } catch (e) { acabou(e); }
    }

    /* ---------- pulo e próximo episódio ---------- */

    function fazerPulo(pl: Pulo) {
      cancelarPrevia();
      anotar('player.pulo', { tipo: pl.tipo, ate: pl.ate });
      mudar({ pulo: null });
      if (pl.ate === 'proximo') irProximo();
      else if (pl.ate === 'fim') aoSair();
      else {
        // com um salto em andamento, o fazerSalto espera ele acabar e segue para este alvo
        clearTimeout(esperaSalto);
        alvoMs = pl.ate * 1000;
        mudar({ alvo: pl.ate });
        fazerSalto();
      }
    }

    let contagem = 0;
    let tirarContagem: (() => void) | null = null;
    function comecarContagem() {
      if (contagem || !prox || !aoProximo || document.hidden) return;
      mudar({ conta: CONTAGEM, visivel: true });
      tirarContagem = pilhaVoltar.empilhar(() => { anotar('proximo.cancelou', true); pararContagem(); });
      contagem = window.setInterval(() => {
        const n = vr.current.conta - 1;
        if (n <= 0) irProximo(); else mudar({ conta: n });
      }, 1000);
    }
    function pararContagem() {
      clearInterval(contagem);
      contagem = 0;
      if (tirarContagem) { const t = tirarContagem; tirarContagem = null; t(); }
      if (vivo && vr.current.conta >= 0) mudar({ conta: -1 });
    }
    function irProximo() {
      pararContagem();
      if (prox && aoProximo) { anotar('proximo.abriu', true); aoProximo(prox.Id); }
    }

    /* ---------- OSD, painel e informação ---------- */

    // recolhe depois de 6 s sem tecla; fica fixo na pausa, no fim, no erro e com painel ou informação abertos
    let recolher = 0;
    function mostrarOsd() {
      if (!vivo) return;
      if (!vr.current.visivel) mudar({ visivel: true });
      clearTimeout(recolher);
      recolher = window.setTimeout(() => {
        const x = vr.current;
        if (x.estado === 'tocando' && !x.painel && !x.info && x.alvo < 0) mudar({ visivel: false });
      }, 6000);
    }

    function abrirPainel() {
      if (vr.current.painel || !plano || vr.current.estado === 'carregando') return;
      const x = vr.current;
      const ia = x.audios.findIndex(o => o.jf === audioSel);
      const il = x.legendas.findIndex(o => o.jf === legendaSel);
      fecharInfo();
      cancelarPrevia();
      mudar({ painel: true, infoFoco: 0, foco: criarFocoPainel(x.audios.length ? Math.max(0, ia) : -1, Math.max(0, il)) });
      tirarPainel = pilhaVoltar.empilhar(fecharPainel);
    }
    function fecharPainel() {
      if (tirarPainel) { const t = tirarPainel; tirarPainel = null; t(); }
      if (vr.current.painel) mudar({ painel: false });
      mostrarOsd();
    }
    function ajustarAtraso(delta: number) {
      if (legendaSel < 0 || !(leg || falas)) { avisar('Sem legenda ligada para ajustar.'); return; }
      atrasoMs += delta;
      if (leg) leg.atrasoMs = atrasoMs;
      anotar('legenda.atraso_ms', atrasoMs);
      mudar({ atraso: atrasoMs });
      avisar(`Legenda ${atrasoMs > 0 ? '+' : ''}${atrasoMs} ms`);
    }
    function teclaPainel(t: string) {
      const x = vr.current;
      if (t === 'cima' || t === 'baixo' || t === 'esquerda' || t === 'direita') {
        const f: FocoPainel = { coluna: x.foco.coluna, linha: [x.foco.linha[0], x.foco.linha[1]] };
        if (moverPainel(f, t, [x.audios.length, x.legendas.length])) {
          if (t === 'esquerda' || t === 'direita') f.linha[f.coluna] = Math.max(0, f.coluna === 0
            ? x.audios.findIndex(o => o.jf === audioSel) : x.legendas.findIndex(o => o.jf === legendaSel));
          mudar({ foco: f });
        }
      } else if (t === 'ok') {
        // reabrindo: uma 2ª escolha agora perderia o ponto e a pausa guardados pela 1ª
        if (x.estado === 'carregando' || !plano) { avisar('Aguarde, ainda abrindo…'); return; }
        if (x.foco.coluna === 0) { const op = x.audios[x.foco.linha[0]]; if (op) void escolherAudio(op); }
        else { const op = x.legendas[x.foco.linha[1]]; if (op) escolherLegenda(op); }
      } else if (t === 'vermelha' || t === 'verde') ajustarAtraso(t === 'verde' ? 100 : -100);
      else if (t === 'azul') fecharPainel();
    }

    function abrirInfo() {
      if (vr.current.info) { fecharInfo(); return; }
      if (!plano || vr.current.estado === 'carregando') return;
      fecharPainel();
      cancelarPrevia();
      mudar({ info: true, pausaInfo: false, infoFoco: 0, ficha: montarInformacoes({ fontes: plano.fontesMidia || juntarFontes(plano.item.Versoes || [], []), fonteId: plano.fonteId, fluxos: plano.fluxos, audio: audioSel, legenda: legendaSel, metodo: plano.metodo, como: plano.como }) });
      const ficha = vr.current.ficha;
      if (ficha) mudar({ infoFoco: focoInicialInformacoes(ficha) });
      tirarInfo = pilhaVoltar.empilhar(fecharInfo);
    }
    function fecharInfo() {
      if (tirarInfo) { const t = tirarInfo; tirarInfo = null; t(); }
      if (vr.current.info) mudar({ info: false });
    }

    /* ---------- teclas ---------- */

    function sairDaPausa(): boolean {
      ultimaAtividade = performance.now();
      if (!vr.current.pausaInfo) return false;
      mudar({ pausaInfo: false, visivel: true });
      mostrarOsd();
      return true;
    }
    function executar(acao: string) {
      ultimaAtividade = performance.now();
      mostrarOsd();
      if (acao === 'voltar') { aoSair(); return; }
      if (acao === 'tentar') { reabrir(ultimoPedido, retomarEm); return; }
      if (acao === 'versao' || acao.startsWith('fonte:')) {
        const fonte = acao.startsWith('fonte:') ? acao.slice(6) : proximaVersao(vr.current.versoes, fonteEscolhida);
        if (!fonte || fonte === fonteEscolhida) return;
        fecharInfo();
        fonteEscolhida = fonte;
        escolhido = false; audioSel = -1; legendaSel = -1;
        reabrir({ fonteId: fonte }, vr.current.estado === 'erro' || vr.current.religando ? retomarEm : relogio.segundos());
        return;
      }
      if (vr.current.estado === 'erro' || vr.current.estado === 'carregando') return;
      if (acao === 'recuar') saltar(-10000);
      else if (acao === 'avancar') saltar(10000);
      else if (acao === 'faixas') abrirPainel();
      else if (acao === 'info') abrirInfo();
      else if (acao === 'proximo') irProximo();
      else if (acao === 'play') {
        const est = estadoAv();
        if (est === 'PLAYING') av.pause(); else if (est === 'PAUSED' || est === 'READY' || vr.current.estado === 'pausado') tocar();
      }
    }
    acoes.current = acao => {
      sairDaPausa();
      executar(acao);
    };
    // Voltar desempilha antes de chamar: ao dispensar só a pausa, mantém a saída para a próxima tecla.
    let tirarSaida: () => void;
    function voltarPlayer() {
      if (sairDaPausa()) tirarSaida = pilhaVoltar.empilhar(voltarPlayer);
      else aoSair();
    }
    tirarSaida = pilhaVoltar.empilhar(voltarPlayer);
    // Teclas sem função no app também dispensam a pausa e reiniciam a inatividade.
    const teclaDesconhecida = (e: KeyboardEvent) => {
      ultimaAtividade = performance.now();
      if (!teclaDe(e)) sairDaPausa();
    };
    document.addEventListener('keydown', teclaDesconhecida);
    const pararTeclas = ouvir((t) => {
      if (aoVivo && (t === 'canalMais' || t === 'canalMenos') && !vr.current.painel && !vr.current.info) {
        if (vr.current.estado === 'carregando' && !vr.current.religando) { avisar('Abrindo canal…'); return; }
        const lista = aoVivo.lista;
        const i = lista.findIndex(c => c.Id === canalAtual?.Id);
        const novo = lista[(i + (t === 'canalMais' ? 1 : -1) + lista.length) % lista.length];
        if (novo && novo.Id !== canalAtual?.Id) {
          canalAtual = novo; alvoId = novo.Id; setCanalVivo(novo); setProgramacaoViva([]);
          fonteEscolhida = undefined; escolhido = false;
          reabrir({}, 0);
        }
        return;
      }
      const estavaNaPausa = sairDaPausa();
      mostrarOsd();
      const info = vr.current;
      if (info.info) {
        const versoes = versoesInformacoes(info.ficha);
        const total = versoes.length + (info.prox ? 1 : 0);
        if (t === 'esquerda' || t === 'direita') document.querySelector<HTMLElement>('.cinema-info-grid, .player-info[data-rolavel]')?.scrollBy({ top: t === 'direita' ? 160 : -160 });
        else if (t === 'cima' || t === 'baixo') mudar({ infoFoco: moverInfo(info.infoFoco,t,total) });
        else if (t === 'ok') {
          const fonte = versoes[info.infoFoco];
          if (fonte && !fonte.atual) executar('fonte:' + fonte.id);
          else if (!fonte && info.prox) { fecharInfo(); executar('proximo'); }
        } else if (t === 'amarela') fecharInfo();
        else if (t === 'azul') abrirPainel();
        return;
      }
      if (estavaNaPausa && (t === 'ok' || t === 'tocar' || t === 'tocarPausar')) { tocar(); return; }
      const x = vr.current;
      if (t === 'parar') { aoSair(); return; }
      if (x.painel) { teclaPainel(t); return; }
      if (x.estado === 'erro') {
        const ops = proximaVersao(x.versoes, fonteEscolhida) ? ['tentar', 'versao', 'voltar'] : ['tentar', 'voltar'];
        if (t === 'esquerda' || t === 'direita') mudar({ erroFoco: Math.max(0, Math.min(ops.length - 1, x.erroFoco + (t === 'direita' ? 1 : -1))) });
        else if (t === 'ok') executar(ops[x.erroFoco] || 'tentar');
        return;
      }
      if (x.estado === 'fim') {
        if (t === 'ok' && prox && aoProximo) irProximo();
        else if (t === 'ok' || t === 'tocarPausar' || t === 'tocar') reabrir(ultimoPedido, 0);
        return;
      }
      const est = estadoAv();
      if (t === 'ok' && x.pulo) fazerPulo(x.pulo);
      else if (t === 'ok' || t === 'tocarPausar') {
        if (est === 'PLAYING') av.pause(); else if (est === 'PAUSED' || est === 'READY' || vr.current.estado === 'pausado') tocar();
      } else if (t === 'pausar') { if (est === 'PLAYING') av.pause(); }
      else if (t === 'tocar') { if (est === 'PAUSED' || est === 'READY' || vr.current.estado === 'pausado') tocar(); }
      else if (t === 'direita' || t === 'avancar') saltar(10000);
      else if (t === 'esquerda' || t === 'recuar') saltar(-10000);
      else if (t === 'cima' || t === 'azul') abrirPainel();
      else if (t === 'baixo' || t === 'amarela') abrirInfo();
      else if (t === 'vermelha' || t === 'verde') ajustarAtraso(t === 'verde' ? 100 : -100);
    }, t => {
      const direcao = t === 'direita' || t === 'avancar' ? 1 : t === 'esquerda' || t === 'recuar' ? -1 : 0;
      if (!direcao || arraste.alvo < 0) return;
      if (arraste.soltar(direcao, performance.now())) agendarArraste();
    });

    /* ---------- relógios ---------- */

    // Tempos/barra no DOM a 4 Hz; Preact só recebe mudanças de estado/conteúdo.
    const relogioOsd = window.setInterval(() => {
      const x = vr.current;
      if (x.estado === 'erro' || !plano) return;
      const est = estadoAv();
      const estado: Estado = terminou ? 'fim' : alvoMs >= 0 || saltando ? 'buscando' : est === 'IDLE' && x.estado === 'pausado' ? 'pausado' : bufferizando || est === 'IDLE' || est === 'READY' && x.estado === 'carregando' ? 'carregando'
        : est === 'PAUSED' ? 'pausado' : est === 'PLAYING' ? 'tocando' : x.estado;
      const tempo = relogio.segundos();
      const total = plano.duracao || totalMs() / 1000;
      const visto = x.alvo >= 0 ? x.alvo : tempo;
      const fracao = total > 0 ? Math.max(0, Math.min(1, visto / total)) : 0;
      if (tempoDom.current) {
        tempoDom.current.textContent = aoVivo ? 'Ao vivo' : hms(tempo);
        // O roteiro lê o relógio real, nunca o alvo otimista mostrado no HUD.
        tempoDom.current.dataset.tempo = String(tempo);
        tempoDom.current.dataset.estado = estado;
      }
      if (casaLegenda.current) {
        const e = leg?.evento;
        const t = tempo + atrasoMs / 1000;
        casaLegenda.current.dataset.evento = e && t >= e.ini && t < e.fim ? `${e.ini}–${e.fim} s` : '';
      }
      if (totalDom.current) totalDom.current.textContent = aoVivo ? '' : tempoRestante(total, tempo);
      if (horaDom.current) horaDom.current.textContent = hora(Date.now());
      if (!aoVivo && fimDom.current) fimDom.current.textContent = terminaAs(total, tempo);
      if (barraDom.current) barraDom.current.style.transform = `scaleX(${total > 0 ? Math.max(0, Math.min(1, tempo / total)) : 0})`;
      if (cursorDom.current) cursorDom.current.style.transform = `translateX(${fracao * 1728}px)`;
      const p: Partial<Vista> = {};
      if (estado !== x.estado) {
        p.estado = estado;
        ultimaAtividade = performance.now();
      }
      const pausaInfo = mostrarPausa(estado, x.painel, x.info, performance.now() - ultimaAtividade);
      if (pausaInfo !== x.pausaInfo) { p.pausaInfo = pausaInfo;  }
      const agora = performance.now();
      const passou = tiqueAnterior ? Math.min(1, (agora - tiqueAnterior) / 1000) : 0;
      if (est === 'PLAYING' && estado === 'tocando') assistiuS += passou;
      tiqueAnterior = agora;
      const parado = tempo === tempoVisto;
      tempoVisto = tempo;
      if (estado === 'tocando' || estado === 'pausado') {
        ponto.viu(tempo);
        religacao.tocou(estado === 'tocando' && (aoVivo || !parado) ? passou : 0);
      }
      // conexão que congela sem erro (o AVPlay pode ficar calado para sempre): parado demais vale como queda
      const devia = aoVivo ? bufferizando : estado === 'tocando' || estado === 'carregando' || saltando;
      const noFim = !aoVivo && total > 0 && tempo > total - 5;
      paradoS = aberto && religacao.cabe && devia && (aoVivo || parado) && !noFim ? paradoS + passou : 0;
      if (paradoS >= TRAVADO_S) { ouvintes.onerror('SEM_DADOS'); return; }
      if (x.religando && estado !== 'carregando') p.religando = false;
      // o pulo só aparece com o vídeo andando: com o AVPlay ainda carregando o seekTo falha (SEEK_FAILED, TV 13/12)
      const pulo = estado !== 'tocando' && estado !== 'pausado' || x.painel ? null : puloEm(plano.item.Chapters, tempo, !!prox, plano.item.Type === 'Movie');
      if (!mesmoPulo(pulo, x.pulo)) {
        p.pulo = pulo;
        if (pulo) anotar('player.pulo_visto', pulo.tipo);
      }
      if (estado !== x.estado && estado !== 'tocando') p.visivel = true;
      if (Object.keys(p).length) mudar(p);
      if (estado === 'tocando' && x.estado !== 'tocando' || p.pulo) mostrarOsd();
      if ((estado === 'tocando' || estado === 'pausado') && ritmo.deve(performance.now(), chaveRitmo())) {
        void relatar(sessao, plano, 'progresso', posicao());
      }
    }, 250);

    // legenda em texto: a fala do momento (só repinta quando muda)
    const relogioFala = window.setInterval(() => {
      if (!falas && !falaAv && !vr.current.fala) return;
      const t = relogio.segundos();
      const f = falas ? falasEm(falas, t + atrasoMs / 1000) : falaAv && t >= falaAv.ini - 0.3 && t < falaAv.fim ? falaAv.texto : '';
      if (f !== vr.current.fala) mudar({ fala: f });
    }, 100);

    // a TV trocou de app (ou abriu o menu do sistema por cima): pausa, para não seguir tocando escondido
    const aoEsconder = () => {
      if (!document.hidden) return;
      if (estadoAv() === 'PLAYING') { try { av.pause(); anotar('player.pausa_oculto', true); } catch { /* segue */ } }
      if (contagem) { anotar('proximo.oculto', true); pararContagem(); } // não abre o próximo com o app escondido
    };
    document.addEventListener('visibilitychange', aoEsconder);

    /** Resumo desta reprodução: fica nos Ajustes (as 10 últimas) e vai à telemetria sem o título. */
    function resumir() {
      const p = ultimoPlano;
      const vid = p ? p.fluxos.find(f => f.Type === 'Video') : undefined;
      const aud = p ? p.fluxos.find(f => f.Index === audioSel) : undefined;
      const lg = vr.current.legendas.find(o => o.jf === legendaSel);
      const r: Reproducao = {
        quando: Date.now(),
        titulo: [vr.current.titulo, vr.current.sub].filter(Boolean).join(' · '),
        tipo: p ? p.item.Type || '' : '',
        como: p ? p.como : '',
        video: vid ? [vid.Codec, vid.Width && vid.Height ? `${vid.Width}×${vid.Height}` : '', vid.VideoRangeType].filter(Boolean).join(' ') : '',
        audio: aud ? [aud.Codec, aud.Channels ? aud.Channels + 'ch' : '', aud.Language].filter(Boolean).join(' ') : '',
        legenda: !lg || lg.tipo === 'nenhuma' ? 'sem legenda' : lg.tipo === 'ass' ? 'legenda ASS' : lg.tipo === 'texto' ? 'legenda texto' : 'legenda gravada',
        abriuMs, assistiuS: Math.round(assistiuS), saltos, trocasAudio, reaberturas, quadros, pulados, erro: ultimoErro,
      };
      enviar('reproducao', paraTelemetria(r));
      guardarReproducao(r);
    }

    void iniciar({}, inicio && inicio > 0 ? inicio / 1e7 : 0);
    return () => {
      vivo = false;
      geracaoLegenda++;
      pararContagem();
      document.removeEventListener('visibilitychange', aoEsconder);
      document.removeEventListener('keydown', teclaDesconhecida);
      acoes.current = () => {};
      pararTeclas(); tirarSaida();
      if (tirarArraste) tirarArraste();
      if (tirarPainel) tirarPainel();
      if (tirarInfo) tirarInfo();
      clearInterval(relogioOsd); clearInterval(relogioFala);
      clearTimeout(recolher); clearTimeout(esperaReligar); clearTimeout(esperaBusca); clearTimeout(esperaSalto); clearTimeout(apagarAviso);
      if (leg) { anotar('jassub.quadros', { quadros: leg.quadros, pulados: leg.pulados }); quadros += leg.quadros; pulados += leg.pulados; leg.parar(); }
      if (casaLegenda.current) guardarLegenda(casaLegenda.current); // o JASSUB fica vivo para a próxima abertura
      pararTextoAv('fechou');
      fecharPlano();
      fechar(av);
      try { resumir(); } catch (e) { anotar('resumo.falha', descreverErro(e)); }
      protetorDeTela(true);
      terminar();
      raiz.classList.remove('modo-player', 'sem-plano');
    };
  }, []);

  useEffect(() => {
    if (!canalVivo) return;
    const t = setInterval(() => setAgoraVivo(Date.now()), 30000);
    return () => clearInterval(t);
  }, [canalVivo?.Id]);
  useEffect(() => {
    if (!canalVivo) return;
    let vivo = true;
    programas(sessao, [canalVivo.Id], meiaHora(agoraVivo)).then(m => { if (vivo) setProgramacaoViva(m[canalVivo.Id] || []); }, () => {});
    return () => { vivo = false; };
  }, [canalVivo?.Id, meiaHora(agoraVivo)]);

  const rotEstado = v.religando && v.estado === 'carregando' ? 'Reconectando…' : ROTULO_ESTADO[v.estado];
  const [audiosVis, a0] = janela(v.audios, v.foco.linha[0]);
  const [legsVis, l0] = janela(v.legendas, v.foco.linha[1]);
  const osdFixo = v.visivel || v.painel || v.info || v.estado === 'erro';
  return (
    <div class={'player' + (v.estado === 'carregando' ? ' esperando' : '') + (v.estado === 'pausado' ? ' pausado' : '') + (v.info ? ' painel-info' : '') + (v.painel || v.info ? ' painel-aberto' : '') + (aoVivo ? ' ao-vivo' : '') + (v.estado === 'erro' ? ' com-erro' : '')}>
      {real.current && !LG && <object id="avplayer" type="application/avplayer" class="player-video" />}
      {!real.current && <div class="player-falso" />}
      <div ref={casaLegenda} class="player-legenda-casa" />
      {!!v.fala && <div class={osdFixo ? 'player-fala acima' : 'player-fala'}>{v.fala.split('\n').map((l, i) => <div key={i}>{l}</div>)}</div>}

      <div class={osdFixo ? 'osd' : 'osd recolhido'}>
        <header class="cinema-player-cabecalho"><div ref={horaDom} />{aoVivo ? <span class="cinema-player-fim">{terminaPrograma(atualVivo)}</span> : <span class="cinema-player-fim" ref={fimDom} />}</header>
        <div class="osd-base">
        <div key="topo" class="osd-topo">
          {v.logo ? <div class="osd-logo-caixa"><img class="osd-logo" crossOrigin="anonymous" onLoad={e => { medirLogo(e.currentTarget); alinharLogo(e.currentTarget, 360, 110); }} src={v.logo} alt={v.titulo} onError={e => {
            // Sem CORS não dá para medir a tinta, mas a imagem ainda aparece (mesma reserva da MarcaObra).
            const img = e.currentTarget;
            if (img.hasAttribute('crossorigin')) { img.removeAttribute('crossorigin'); img.src = v.logo; } else { img.style.display = 'none'; mudar({ logo: '' }); }
          }} /></div> : <div class="osd-titulo">{v.titulo}</div>}
          {aoVivo ? <div class="osd-sub">{atualVivo?.Name || 'Ao vivo'} · {terminaPrograma(atualVivo)}</div> : v.episodio && v.sub ? <div class="osd-sub">{v.sub}</div> : null}
        </div>
          {/* Ternário com null (não `''` && …): rótulo vazio virava nó de texto e o Preact casava as divs irmãs fora de
              ordem — o relógio passou a escrever dentro das dicas (0.7.1, HUD ao vivo). As keys seguram o resto. */}
          {rotEstado ? <div key="estado" class={v.estado === 'carregando' || v.estado === 'buscando' ? 'osd-estado' : 'osd-estado somente-leitura'}>{(v.estado === 'carregando' || v.estado === 'buscando') && <Icone nome="carregando" />}{rotEstado}</div> : null}
          <div key="barra" class="osd-barra"><div ref={barraDom} class="osd-barra-feita" /><div ref={cursorDom} class="osd-cursor">{v.alvo >= 0 && <span class="osd-alvo">{hms(v.alvo)}</span>}</div></div>
          <div key="linha" class="osd-linha">
            {/* Sem filhos: tempo, total e fim são escritos por textContent (filho do Preact aqui desalinha o diff). */}
            <span ref={tempoDom} />
            <span ref={totalDom} />
          </div>

          {v.estado === 'fim' && <div key="dica" class="osd-dica">{v.prox ? 'OK: próximo episódio' : 'OK: ver de novo'}</div>}
          {v.aviso ? <div key="aviso" class="osd-aviso">{v.aviso}</div> : null}
        </div>
      </div>

      {v.pulo && !v.painel && !v.info && !v.pausaInfo && v.estado !== 'erro' && (
        <div class="player-pulo" data-tipo={v.pulo.tipo} data-ate={v.pulo.ate}><span class="player-pulo-ok">OK</span>{textoDoPulo(v.pulo.tipo)}</div>
      )}

      {v.estado === 'fim' && !!v.prox && (
        <div class="player-proximo">
          <div class="player-proximo-rotulo">Próximo episódio</div>
          <div class="player-proximo-nome">{v.prox}</div>
          {v.conta >= 0 ? (
            <div class="player-proximo-acoes">
              <span class="player-proximo-assistir">OK Assistir · começa em {v.conta} s</span>
              <span class="player-proximo-dica">Voltar cancela</span>
            </div>
          ) : (
            <div class="player-proximo-acoes"><span class="player-proximo-dica">OK assiste · Voltar sai</span></div>
          )}
        </div>
      )}

      {v.estado === 'erro' && (
        <div class="player-erro">
          <h2>Não foi possível reproduzir</h2>
          <div class="player-erro-obra">{[v.titulo, v.sub].filter(Boolean).join(' · ')}</div>
          <p class="player-erro-texto">{v.erro}</p>
          <div class="player-erro-acoes">
            {(proximaVersao(v.versoes) ? [['tentar', 'Tentar de novo'], ['versao', 'Outra versão'], ['voltar', 'Voltar']]
              : [['tentar', 'Tentar de novo'], ['voltar', 'Voltar']]).map(([acao, texto], i) =>
              <button type="button" class={v.erroFoco === i ? 'osd-botao focado' : 'osd-botao'} onClick={() => acoes.current(acao)}>
              {acao === 'recuar' && <Icone nome="voltar10" />}
              {acao === 'play' && <Icone nome={v.estado === 'pausado' ? 'tocar' : 'pausar'} />}
              {texto}
              {acao === 'avancar' && <Icone nome="avancar10" />}
            </button>)}
          </div>


        </div>
      )}

      {v.info && aoVivo && <div class="player-info" data-rolavel="true" role="dialog" aria-label="Programação ao vivo"><h1>{canalVivo?.Name}</h1>{[[atualVivo, 'Ao vivo'], [proximoVivo, 'A seguir']].map(([pr, rotulo]) => { const pg = pr as Programa | undefined; return <section key={String(rotulo)}><h2>{String(rotulo)} · {pg?.Name || 'Programação indisponível'}</h2>{pg && <><p>{hora(inicioPrograma(pg))} – {hora(fimPrograma(pg))} · {terminaPrograma(pg)}</p><p>{pg.Overview || 'Sinopse indisponível.'}</p></>}</section>; })}</div>}
      {v.info && v.ficha && !aoVivo && (
        <div class="player-info" role="dialog" aria-label="Informações">
          <header class="info-cabecalho"><div class="cinema-eyebrow">{v.titulo} · {v.sub}</div><h1>Informações</h1></header>
          <div class="cinema-info-grid" data-rolavel="true">
          <div class="info-dados">
            {linhasInformacoes(v.ficha).map(([rotulo, valor]) => <div class="info-linha" key={rotulo}><span>{rotulo}</span><strong>{valor}</strong></div>)}
          </div>
          <section class="cinema-versoes">{v.ficha.versoes.length > 1 && <h2>Versões</h2>}
          <div class="info-acoes">
            {versoesInformacoes(v.ficha).map((f,i) => <button key={f.id} type="button" class={'osd-botao' + (v.infoFoco === i ? ' focado' : '')}
              onClick={() => acoes.current('fonte:' + f.id)}>{f.rotulo}{f.atual ? ' · Atual' : ''}</button>)}
            {v.prox && <div class="cinema-proximo"><small>Próximo episódio</small><h3>{v.prox}</h3><button type="button" class={'osd-botao' + (v.infoFoco === versoesInformacoes(v.ficha).length ? ' focado' : '')}
              onClick={() => acoes.current('proximo')}>Assistir próximo</button></div>}
          </div></section></div>
        </div>
      )}

      {v.painel && (
        <div class="painel-faixas" role="dialog" aria-label="Áudio e legendas">
          <h2 class="cinema-painel-titulo">Áudio e legendas</h2>
          <div class={v.foco.coluna === 0 ? 'painel-coluna col-audio ativa' : 'painel-coluna col-audio'}>
            <div class="painel-titulo">Áudio</div>
            {!v.audios.length && <div class="painel-vazio">Só a faixa do vídeo</div>}
            {audiosVis.map((o, i) => (
              <div key={o.chave} data-faixa={o.jf} class={'painel-op' + (v.foco.coluna === 0 && v.foco.linha[0] === a0 + i ? ' focado' : '') + (o.jf === v.audioSel ? ' escolhido' : '')}>
                <span class="painel-marca">{o.jf === v.audioSel ? <Icone nome="ok" /> : null}</span>
                <span class="painel-textos"><span class="painel-nome">{o.nome}</span>{o.detalhe && <span class="painel-detalhe">{o.detalhe}</span>}</span>
              </div>
            ))}
          </div>
          <div class={v.foco.coluna === 1 ? 'painel-coluna col-legenda ativa' : 'painel-coluna col-legenda'}>
            <div class="painel-titulo">Legendas</div>
            {legsVis.map((o, i) => (
              <div key={o.chave} data-faixa={o.jf} class={'painel-op' + (v.foco.coluna === 1 && v.foco.linha[1] === l0 + i ? ' focado' : '') + (o.jf === v.legendaSel ? ' escolhido' : '')}>
                <span class="painel-marca">{o.jf === v.legendaSel ? <Icone nome="ok" /> : null}</span>
                <span class="painel-textos"><span class="painel-nome">{o.nome}</span>{o.detalhe && <span class="painel-detalhe">{o.detalhe}</span>}</span>
              </div>
            ))}
          </div>
          {v.atraso !== 0 && <div class="painel-atraso">Atraso da legenda: {v.atraso} ms</div>}
        </div>
      )}
    </div>
  );
}
