import type { Canal } from './nucleo/canais.ts';
import { planejarAoVivo, fecharStream } from './reproducao-ao-vivo.ts';
import { juntarFontes, type FonteInfo } from './nucleo/informacoes.ts';
/* Reprodução no Jellyfin para o AVPlay (etapa 3): PlaybackInfo com o perfil da TV, endereço direto ou HLS, legendas
   e fontes, relato de progresso (Continuar assistindo) e fim da conversão. Usa só as funções soltas da camada do
   site (`@site`), não o adaptador inteiro: o pacote da TV não leva o player do navegador.
   O token entra no endereço (api_key) porque o AVPlay não manda cabeçalho; ele nunca vai para log (medidas mascara). */
import type { Fluxo, Item, Sessao } from '@site/api/tipos.ts';
import { resumoBytes } from './nucleo/resumo.ts';
import { cabecalho, infoReproducao, item, pararConversao, pedir, urlServidor } from '@site/api/jellyfin.ts';
import { idAparelho } from '@site/api/contas.ts';
import { extensao, motivoConversao, perfilTv, ticks } from './nucleo/player.ts';
import { modoTeste } from './modo-teste.ts';
import { encerrarPlex, legendaAssPlex, legendaVttPlex, planejarPlex, relatarPlex, type ExtraPlex } from './reproducao-plex.ts';

export interface Anexo { Index?: number; FileName?: string; MimeType?: string; Codec?: string; DeliveryUrl?: string }

export interface Plano {
  aoVivo?: { canal: Canal; liveStreamId?: string };
  fontesMidia?: FonteInfo[];
  item: Item;
  fonteId: string;
  sessaoReproducao: string;
  url: string;
  tipo: 'direto' | 'hls';
  metodo: 'DirectPlay' | 'DirectStream' | 'Transcode';
  /** Em palavras, para a informação técnica (amarela). */
  como: string;
  fluxos: Fluxo[];
  anexos: Anexo[];
  duracao: number;        // s (0 = desconhecida)
  audioPadrao?: number;
  legendaPadrao?: number;
  /** Legenda em imagem gravada no vídeo pelo servidor (-1 = nenhuma). */
  gravada: number;
  /** Áudio pedido ao servidor (no HLS ele já vem escolhido). */
  audio?: number;
  /** Só no Plex: a parte e as faixas cruas (legenda externa pela key). */
  plex?: ExtraPlex;
}

export class LimiteTelas extends Error { constructor() { super('limite de telas'); } }

export interface Pedido { aoVivo?: Canal; audio?: number; gravar?: number; semDireto?: boolean; fonteId?: string }

/** Pergunta ao servidor como tocar. Sem `gravar`, nenhuma legenda entra no pedido: uma legenda padrão em imagem (PGS)
 *  não obriga conversão; o texto e o ASS são nossos. Com `gravar`, o servidor grava aquela legenda no vídeo (HLS). */
export async function planejar(s: Sessao, id: string, p: Pedido = {}): Promise<Plano> {
  if (p.aoVivo) return planejarAoVivo(s, p.aoVivo, p);
  if (s.tipo === 'plex') return planejarPlex(s, id, p);
  const grava = p.gravar !== undefined && p.gravar >= 0;
  const semDireto = !!p.semDireto || grava;
  const [it, info] = await Promise.all([
    item(s, id),
    infoReproducao(s, id, {
      DeviceProfile: perfilTv(), MaxStreamingBitrate: 140_000_000, AutoOpenLiveStream: true,
      MediaSourceId: p.fonteId, AudioStreamIndex: p.audio, SubtitleStreamIndex: grava ? p.gravar : -1,
      EnableDirectPlay: !semDireto, EnableDirectStream: !semDireto, EnableTranscoding: true,
    }),
  ]);
  if (info.ErrorCode === 'NotAllowed') throw new LimiteTelas();
  if (info.ErrorCode) throw new Error('PlaybackInfo: ' + info.ErrorCode);
  const f = p.fonteId ? info.MediaSources?.find(f => f.Id === p.fonteId) : info.MediaSources?.[0];
  if (!f) throw new Error('sem mídia para tocar');
  const ps = info.PlaySessionId;
  let url: string, tipo: Plano['tipo'], metodo: Plano['metodo'], como: string;
  if (f.SupportsDirectPlay && !semDireto) {
    // a extensão diz ao AVPlay o recipiente (a 0.0.3 abriu stream.mkv)
    url = `${s.servidor}/Videos/${id}/stream.${extensao(f.Container)}?static=true&mediaSourceId=${f.Id}` +
      `&playSessionId=${ps}&deviceId=${idAparelho()}&api_key=${s.token}`;
    tipo = 'direto'; metodo = 'DirectPlay'; como = 'direto, sem conversão';
  } else if (f.TranscodingUrl) {
    url = urlServidor(s, f.TranscodingUrl);
    tipo = 'hls';
    metodo = f.SupportsDirectStream && !grava ? 'DirectStream' : 'Transcode';
    como = 'HLS · ' + motivoConversao(f.TranscodingUrl);
  } else throw new Error('o servidor não ofereceu um jeito de tocar');
  return {
    item: it, fontesMidia: juntarFontes(it.Versoes || [], info.MediaSources), fonteId: f.Id, sessaoReproducao: ps, url, tipo, metodo, como,
    fluxos: f.MediaStreams || [], anexos: f.MediaAttachments || [],
    duracao: (f.RunTimeTicks || it.RunTimeTicks || 0) / 1e7,
    audioPadrao: f.DefaultAudioStreamIndex, legendaPadrao: f.DefaultSubtitleStreamIndex,
    gravada: grava ? p.gravar! : -1, audio: p.audio,
  };
}

/** Legenda em texto como WebVTT (o servidor extrai do arquivo e converte SRT). */
export const legendaVtt = (s: Sessao, p: Plano, indice: number): Promise<string> => s.tipo === 'plex' ? legendaVttPlex(s, p, indice) :
  pedir(s, 'GET', `/Videos/${p.item.Id}/${p.fonteId}/Subtitles/${indice}/0/Stream.vtt`).then(r => r.text());

/** Legenda ASS/SSA como está no arquivo (o JASSUB desenha). */
export const legendaAss = (s: Sessao, p: Plano, indice: number): Promise<string> => s.tipo === 'plex' ? legendaAssPlex(s, p, indice) :
  pedir(s, 'GET', `/Videos/${p.item.Id}/${p.fonteId}/Subtitles/${indice}/0/Stream.ass`).then(r => r.text());

/** Fonte anexada ao arquivo: `nome` vem do conteúdo (resumo dos bytes), não do nome do arquivo: duas legendas podem
 *  trazer fontes diferentes com o mesmo nome (fonte cortada só com as letras do episódio). */
export interface Fonte { nome: string; bytes: Uint8Array }

// Fontes baixadas durante o uso do app, por anexo (servidor, item, versão, índice): reabrir o mesmo episódio não baixa
// de novo. Teto para não segurar memória à toa; passou dele, recomeça.
const guardadas = new Map<string, Fonte>();
let bytesGuardados = 0;
const TETO_FONTES = 48 * 1024 * 1024;

// downloads em andamento: trocar de legenda enquanto a fonte pesada ainda vem não baixa a mesma fonte duas vezes
const emVoo = new Map<string, Promise<Fonte | null>>();

/** Fontes anexadas ao arquivo (ttf/otf), com o token no cabeçalho, como bytes para o JASSUB: um pedido por fonte, para
 *  a legenda não esperar a mais pesada. Fonte que falha vira null. */
export function fontes(s: Sessao, p: Plano): Promise<Fonte | null>[] {
  if (s.tipo === 'plex') return [];   // o PMS não serve os anexos do MKV: o JASSUB usa a fonte padrão
  const fs = p.anexos.filter(a => a.Index !== undefined && /font|ttf|otf/i.test((a.MimeType || '') + (a.FileName || '') + (a.Codec || '')));
  return fs.map(a => {
    const chave = `${s.servidor}|${p.item.Id}/${p.fonteId}/${a.Index}`;
    const ja = guardadas.get(chave);
    if (ja) return Promise.resolve(ja);
    let voo = emVoo.get(chave);
    if (!voo) {
      voo = baixarFonte(s, p, a.Index as number, chave).then(f => { emVoo.delete(chave); return f; }, () => { emVoo.delete(chave); return null; });
      emVoo.set(chave, voo);
    }
    return voo;
  });
}

async function baixarFonte(s: Sessao, p: Plano, indice: number, chave: string): Promise<Fonte | null> {
  const x = await fetch(`${s.servidor}/Videos/${p.item.Id}/${p.fonteId}/Attachments/${indice}`, { headers: { Authorization: cabecalho(s.token) } })
    .then(y => (y.ok ? y.arrayBuffer() : null), () => null);
  if (!x) return null;
  const bytes = new Uint8Array(x);
  const f: Fonte = { nome: resumoBytes(bytes), bytes };
  if (bytesGuardados + bytes.length > TETO_FONTES) { guardadas.clear(); bytesGuardados = 0; }
  guardadas.set(chave, f);
  bytesGuardados += bytes.length;
  return f;
}

export interface Posicao { segundos: number; pausado: boolean; audio?: number; legenda?: number }

/** Relato ao Jellyfin: é ele que mantém o Continuar assistindo e marca como visto (a partir de 90 %). Falha de rede
 *  não interrompe o vídeo. O fim vai com keepalive (a página pode estar fechando). */
export function relatar(s: Sessao, p: Plano, fase: 'inicio' | 'progresso' | 'fim', e: Posicao): Promise<unknown> {
  if (modoTeste.ativo || p.aoVivo) return Promise.resolve(); // Teste completo: nada de progresso nem visto no servidor
  if (s.tipo === 'plex') return relatarPlex(s, p, fase, e);
  const caminho = fase === 'inicio' ? '/Sessions/Playing' : fase === 'progresso' ? '/Sessions/Playing/Progress' : '/Sessions/Playing/Stopped';
  return pedir(s, 'POST', caminho, {
    ItemId: p.item.Id, MediaSourceId: p.fonteId, PlaySessionId: p.sessaoReproducao,
    PositionTicks: ticks(e.segundos), IsPaused: e.pausado, PlayMethod: p.metodo, CanSeek: true,
    AudioStreamIndex: e.audio, SubtitleStreamIndex: p.gravada >= 0 ? p.gravada : e.legenda,
  }, fase === 'fim').catch(() => undefined);
}

/** Sessão encerrada: relata o fim e, se era HLS, manda o servidor parar a conversão (senão ela segue até o fim).
 *  Devolve se o servidor recebeu tudo; nunca rejeita. */
export function encerrar(s: Sessao, p: Plano, e: Posicao): Promise<boolean> {
  if (s.tipo === 'plex') return encerrarPlex(s, p, e);
  const pedidos: Promise<unknown>[] = [];
  if (p.aoVivo?.liveStreamId) pedidos.push(fecharStream(s, p.aoVivo.liveStreamId));
  const relato = relatar(s, p, 'fim', e);
  if (!modoTeste.ativo && !p.aoVivo) pedidos.push(relato);   // nesses casos não há relato a entregar
  if (p.tipo === 'hls') pedidos.push(pararConversao(s, p.sessaoReproducao));
  return Promise.all(pedidos).then(r => r.every(x => x !== undefined));   // pedido que falhou vira undefined
}
