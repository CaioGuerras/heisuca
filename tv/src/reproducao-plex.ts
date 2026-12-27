/* Reprodução no Plex para o AVPlay (0.4.2). Mesmo contrato do reproducao.ts (Plano, legendas, relato), outro servidor:
   - direto: o arquivo da parte (/library/parts/…), quando recipiente, vídeo e áudio cabem no perfil da TV. O MKV vai
     direto (o AVPlay abre MKV; o site recusa porque o <video> do navegador não abre);
   - HLS: /video/:/transcode/universal/start.m3u8 com o perfil da TV (H.264/HEVC copiados; AC-3 e E-AC-3 também);
   - legenda em texto: a externa pela key da faixa; a embutida o servidor extrai em WebVTT numa sessão própria
     (encerrá-la não para o vídeo); legenda em imagem o servidor grava no vídeo (subtitles=burn).
   O PMS não exporta os auxiliares do site (src/api/plex.ts guarda pedir, padrao, legendaEmbutida para si): o que a TV
   precisa está repetido aqui, com o perfil da TV no lugar do perfil do navegador. O token vai na URL (urlPlex). */
import type { Sessao } from '@site/api/tipos.ts';
import { urlPlex, respostaPlex, ErroPlex, type QueryPlex } from '@site/api/plex-tv.ts';
import { notificarExpiracao } from '@site/api/expiracao.ts';
import { item } from '@site/api/servidor.ts';
import { modoTeste } from './modo-teste.ts';
import { cabeDireto, dvSemCompat, GuardaLegendas, lerDecisao, padraoPlex, parametrosHls, SEM_PLAY, type Decisao, type MetadadoPlex, type StreamPlex } from './nucleo/plex.ts';
import { pedidoPassageiro } from './nucleo/reconexao.ts';
import type { Pedido, Plano, Posicao } from './reproducao.ts';

export type { ExtraPlex } from './nucleo/plex.ts';

const HLS = '/video/:/transcode/universal/';
const cod = encodeURIComponent;

async function pedir(s: Sessao, caminho: string, query?: QueryPlex, metodo?: string, keepalive = false): Promise<Response> {
  try { return await respostaPlex(urlPlex(s.servidor, caminho, s.token, query), metodo, undefined, keepalive); }
  catch (e) { if (e instanceof ErroPlex && e.status === 401) notificarExpiracao(s); throw e; }
}

function novaSessao(): string {
  const c = (globalThis as { crypto?: { randomUUID?: () => string } }).crypto;
  return typeof c?.randomUUID === 'function' ? c.randomUUID()   // Chromium 85 não tem: cai na reserva
    : 'hstv-' + Date.now().toString(36) + Math.random().toString(36).slice(2);
}

export async function planejarPlex(s: Sessao, id: string, p: Pedido = {}): Promise<Plano> {
  const grava = p.gravar !== undefined && p.gravar >= 0;
  const [it, cru] = await Promise.all([
    item(s, id),
    pedir(s, `/library/metadata/${cod(id)}`).then(r => r.json() as Promise<{ MediaContainer?: { Metadata?: MetadadoPlex[] } }>),
  ]);
  const m = cru.MediaContainer?.Metadata?.[0];
  const media = m?.Media?.[0], part = media?.Part?.[0];
  if (!m || !media || !part) throw new Error('Este título não tem arquivo de vídeo no servidor.');
  const faixas = part.Stream || [];
  const ratingKey = String(m.ratingKey ?? id), parte = String(part.id);
  const sessao = novaSessao();
  const audioPadrao = padraoPlex(faixas, 2);
  const direto = !p.semDireto && !grava && cabeDireto(m, p.audio);
  let url: string, metodo: Plano['metodo'], como: string;
  if (direto) {
    url = urlPlex(s.servidor, part.key!, s.token);
    metodo = 'DirectPlay'; como = 'direto, sem conversão';
  } else {
    // o PMS monta o HLS com as faixas marcadas na parte: o áudio escolhido e, para gravar, a legenda
    if (p.audio !== undefined && p.audio !== audioPadrao)
      await pedir(s, `/library/parts/${cod(parte)}`, { audioStreamID: p.audio, allParts: 1 }, 'PUT').catch(() => undefined);
    if (grava) await pedir(s, `/library/parts/${cod(parte)}`, { subtitleStreamID: p.gravar, allParts: 0 }, 'PUT');
    const q = parametrosHls(ratingKey, sessao, grava ? p.gravar : undefined, dvSemCompat(faixas));
    let d: Decisao;
    try { d = await (await pedir(s, HLS + 'decision', q)).json() as Decisao; }
    catch (e) { throw pedidoPassageiro(e) ? e : new Error(SEM_PLAY); }   // rede caída não é recusa do servidor
    metodo = lerDecisao(d, grava);
    url = urlPlex(s.servidor, HLS + 'start.m3u8', s.token, q);
    como = 'HLS · ' + (grava ? 'legenda gravada no vídeo' : metodo === 'DirectStream' ? 'vídeo copiado (só remonta)' : 'vídeo convertido pelo Plex');
  }
  const fluxos = it.MediaStreams || [];
  return {
    item: it, fonteId: parte, sessaoReproducao: sessao, url, tipo: direto ? 'direto' : 'hls', metodo, como,
    fluxos, anexos: [], duracao: (part.duration ?? media.duration ?? m.duration ?? 0) / 1000,
    audioPadrao, legendaPadrao: padraoPlex(faixas, 3),
    gravada: grava ? p.gravar! : -1, audio: p.audio,
    plex: { parte, ratingKey, faixas },
  };
}

/* ---------- legendas ---------- */

// Extração de legenda embutida: uma por sessão de vídeo, com id próprio. Trocar de legenda encerra a anterior.
// O valor é um objeto por tentativa: duas tentativas da mesma faixa não se confundem.
const extracoes = new Map<string, { id: string }>();
let tentativas = 0;
const pararNoPms = (s: Sessao, id: string) => pedir(s, HLS + 'stop', { session: id }, 'GET', true).catch(() => undefined);
async function pararExtracao(s: Sessao, sessao: string) {
  const propria = extracoes.get(sessao);
  extracoes.delete(sessao);
  if (propria) await pararNoPms(s, propria.id);
}

function faixa(p: Plano, indice: number): StreamPlex {
  const f = p.plex?.faixas.find(x => x.id === indice && x.streamType === 3);
  if (!f || !p.plex) throw new Error('legenda não encontrada');
  return f;
}

/** Legenda embutida extraída pelo PMS (sidecar). `formato` webvtt é o caminho do site (conferido no PMS real);
 *  ass é a mesma rota com outro alvo e só a TV real com um servidor de verdade confirma. */
async function extrair(s: Sessao, p: Plano, f: StreamPlex, formato: 'webvtt' | 'ass'): Promise<string> {
  await pararExtracao(s, p.sessaoReproducao);
  const propria = p.sessaoReproducao + '-legenda-' + f.id + '-' + (++tentativas);   // id único: o stop de uma não para a outra
  const perfil = 'add-transcode-target(type=videoProfile&context=streaming&protocol=http&container=mkv'
    + '&videoCodec=h264,hevc,vp9,av1&audioCodec=aac,ac3,eac3,dca,truehd,opus,mp3,flac)'
    + `+add-transcode-target(type=subtitleProfile&context=streaming&protocol=http&container=${formato}&subtitleCodec=${formato})`;
  const q: QueryPlex = { path: '/library/metadata/' + p.plex!.ratingKey, mediaIndex: 0, partIndex: 0, offset: 0,
    protocol: 'http', subtitles: 'sidecar', ...(formato === 'webvtt' ? { advancedSubtitles: 'text' } : {}), directPlay: 1, directStream: 1,
    directStreamAudio: 1, session: propria, 'X-Plex-Session-Identifier': propria,
    'X-Plex-Client-Profile-Name': 'Generic', 'X-Plex-Client-Profile-Extra': perfil };
  // Registra antes do primeiro pedido: se o player fechar no meio, o encerrarPlex já acha esta extração e a para,
  // e cada passo seguinte confere se ela ainda é a vigente (fechada ou trocada: não chama mais o PMS).
  const minha = { id: propria };
  extracoes.set(p.sessaoReproducao, minha);
  const viva = () => { if (extracoes.get(p.sessaoReproducao) !== minha) throw new Error('extração encerrada'); };
  try {
    // a seleção da legenda pertence à parte (o PMS ignora subtitleStreamID na URL de transcode)
    await pedir(s, `/library/parts/${cod(p.plex!.parte)}`, { subtitleStreamID: f.id, allParts: 0 }, 'PUT');
    viva();
    const d = await (await pedir(s, HLS + 'decision', q)).json() as Decisao;
    viva();
    if ((d.MediaContainer?.generalDecisionCode ?? 0) >= 2000) throw new Error('sem legenda');
    const texto = await (await pedir(s, HLS + 'subtitles', q)).text();
    viva();
    return texto;
  } catch (e) {
    if (extracoes.get(p.sessaoReproducao) === minha) extracoes.delete(p.sessaoReproducao);
    await pararNoPms(s, propria);
    throw e;
  }
}

/** Legenda em texto (o lerVtt entende WebVTT e SRT). Externa: o arquivo como está; embutida: extraída em WebVTT. */
export async function legendaVttPlex(s: Sessao, p: Plano, indice: number): Promise<string> {
  return guardada(s, p, faixa(p, indice), 'webvtt');
}

/** Legenda ASS/SSA para o JASSUB. Externa pela key; embutida pela extração em ASS (não conferida sem PMS real). */
export async function legendaAssPlex(s: Sessao, p: Plano, indice: number): Promise<string> {
  return guardada(s, p, faixa(p, indice), 'ass');
}

const guarda = new GuardaLegendas();
/** A legenda pela key (externa) ou pela extração (embutida), guardada em memória: voltar a ela é na hora. Servidor que
 *  já devolveu ASS vazio (13/12: 3 vezes seguidas, ~15 s cada) recebe '' na hora, e o player vai direto ao texto. */
async function guardada(s: Sessao, p: Plano, f: StreamPlex, formato: 'webvtt' | 'ass'): Promise<string> {
  const k = guarda.chave(s.servidor, p.plex!.ratingKey, f.id, formato);
  const ja = guarda.pegar(k);
  if (ja !== undefined) return ja;
  const extraida = !f.key;
  if (formato === 'ass' && extraida && guarda.assVazio(s.servidor)) return '';
  const t = extraida ? await extrair(s, p, f, formato) : await (await pedir(s, f.key!)).text();
  if (formato === 'ass' && extraida && !t.trim()) guarda.marcarAssVazio(s.servidor);
  guarda.guardar(k, t);
  return t;
}

/* ---------- relato e fim ---------- */

/** Timeline do PMS (POST sem corpo; é ela que mantém o Continuar assistindo). No fim, acima de 90 %, marca como visto
 *  (scrobble), como o Jellyfin faz sozinho. Falha de rede não interrompe o vídeo. */
export function relatarPlex(s: Sessao, p: Plano, fase: 'inicio' | 'progresso' | 'fim', e: Posicao): Promise<unknown> {
  if (modoTeste.ativo) return Promise.resolve(); // Teste completo: nem timeline nem scrobble
  const id = p.plex?.ratingKey || p.item.Id;
  const fim = fase === 'fim';
  const chamadas: Promise<unknown>[] = [pedir(s, '/:/timeline', { ratingKey: id, key: '/library/metadata/' + id,
    state: fim ? 'stopped' : e.pausado ? 'paused' : 'playing', time: Math.round(e.segundos * 1000),
    duration: p.duracao > 0 ? Math.round(p.duracao * 1000) : undefined,
    'X-Plex-Session-Identifier': p.sessaoReproducao }, 'POST', fim).catch(() => undefined)];
  if (fim && p.duracao > 0 && e.segundos >= p.duracao * 0.9) {
    chamadas.push(pedir(s, '/:/scrobble', { key: id, identifier: 'com.plexapp.plugins.library' }, 'GET', true).catch(() => undefined));
  }
  return Promise.all(chamadas);
}

/** Sessão encerrada: relata o fim, encerra a extração de legenda e, se era HLS, a remontagem no servidor. */
export function encerrarPlex(s: Sessao, p: Plano, e: Posicao): Promise<boolean> {
  const relato = relatarPlex(s, p, 'fim', e);
  void pararExtracao(s, p.sessaoReproducao);
  const parada = p.tipo === 'hls' ? pararNoPms(s, p.sessaoReproducao) : true;
  return Promise.all([relato, parada]).then(([r, x]) => x !== undefined && (!Array.isArray(r) || r.every(y => y !== undefined)));
}
