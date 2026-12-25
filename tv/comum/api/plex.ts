// Adaptador PMS. Referência medida: services/plex_client.dart e plex_mappers.dart (master).
import { ordemValida, type OrdemBiblioteca } from '../dados/ordem-biblioteca.ts';
import type { ApiServidor, PaginaBusca } from './servidor.ts';
import type { Sessao, Item, Pessoa, Fluxo, OpcoesReproducao, Plano, FluxoPlano, PosicaoRelato } from './tipos.ts';
import { urlPlex, respostaPlex, ErroPlex, type QueryPlex } from './plex-tv.ts';
import { notificarExpiracao } from './expiracao.ts';
import { codecNormal, type Versao } from './versoes.ts';

type Stream = { id: number; streamType: number; codec?: string; languageCode?: string; languageTag?: string;
  displayTitle?: string; title?: string; default?: boolean; selected?: boolean; forced?: boolean; key?: string;
  channels?: number; width?: number; height?: number; bitDepth?: number; frameRate?: number; bitrate?: number;
  colorTrc?: string; DOVIPresent?: boolean; DOVIBLCompatID?: number };
type Part = { id: number | string; key?: string; container?: string; duration?: number; size?: number; Stream?: Stream[] };
type Media = { id?: number | string; container?: string; duration?: number; videoCodec?: string; audioCodec?: string; bitrate?: number;
  width?: number; height?: number; Part?: Part[] };
type Metadado = { ratingKey?: string | number; key?: string; type?: string; title?: string;
  grandparentTitle?: string; parentTitle?: string; grandparentRatingKey?: string; parentRatingKey?: string;
  index?: number; parentIndex?: number; year?: number; originallyAvailableAt?: string; contentRating?: string;
  audienceRating?: number; rating?: number; summary?: string; tagline?: string; studio?: string; childCount?: number;
  Genre?: { tag: string }[]; Role?: { id: number; tag: string; role?: string; thumb?: string }[];
  Chapter?: { tag?: string; title?: string; startTimeOffset: number }[]; Media?: Media[]; duration?: number; viewOffset?: number;
  viewCount?: number; leafCount?: number; viewedLeafCount?: number; thumb?: string; art?: string; grandparentArt?: string;
  grandparentThumb?: string; Image?: { type: string; url: string }[]; addedAt?: number };
type Container = { Metadata?: Metadado[]; Directory?: Metadado[]; Hub?: Container[]; totalSize?: number; size?: number;
  hubIdentifier?: string; context?: string };
const ticks = (ms?: number) => ms === undefined ? undefined : ms * 10_000;
const id = (v: string | number | undefined) => v === undefined ? undefined : String(v);
const cod = encodeURIComponent;
const adicionado = new WeakMap<Item, number>();
// Cada Media é uma versão do título (arquivo diferente); n = mediaIndex do PMS.
const streams = (m: Metadado, n = 0) => m.Media?.[n]?.Part?.[0]?.Stream || [];
// Versão pedida (Media.id) → índice; sem ela ou se sumiu, a primeira (padrão do PMS).
const indiceMedia = (m: Metadado, fonteId?: string) => Math.max(0, fonteId ? (m.Media || []).findIndex(x => String(x.id) === fonteId) : 0);
// Faixa de cor no vocabulário do Jellyfin (VideoRangeType), para selos e escolha da versão.
function faixaPlex(f: Stream): string {
  const pq = f.colorTrc === 'smpte2084', hlg = f.colorTrc === 'arib-std-b67';
  if (f.DOVIPresent) return f.DOVIBLCompatID === 1 || pq ? 'DOVIWithHDR10' : f.DOVIBLCompatID === 4 || hlg ? 'DOVIWithHLG'
    : f.DOVIBLCompatID === 2 ? 'DOVIWithSDR' : 'DOVI';
  return pq ? 'HDR10' : hlg ? 'HLG' : 'SDR';
}
const tipo: Record<string, string> = { movie: 'Movie', show: 'Series', season: 'Season', episode: 'Episode', collection: 'BoxSet' };
function fluxo(f: Stream): Fluxo {
  return { Index: f.id, Type: ({ 1: 'Video', 2: 'Audio', 3: 'Subtitle' } as Record<number, string>)[f.streamType] || '',
    Codec: f.codec?.toLowerCase(), Language: f.languageTag?.toLowerCase() === 'pt-br' ? 'pt-br' : f.languageCode,
    DisplayTitle: f.displayTitle, Title: f.title, IsDefault: f.default, IsForced: f.forced, IsExternal: !!f.key,
    Channels: f.channels, Width: f.width, Height: f.height, BitDepth: f.bitDepth, AverageFrameRate: f.frameRate,
    BitRate: f.bitrate === undefined ? undefined : f.bitrate * 1000,
    ...(f.streamType === 1 && faixaPlex(f) !== 'SDR' ? { VideoRangeType: faixaPlex(f) } : {}) };
}
// O HLS do Plex só copia H.264 (PERFIL_HLS); fora do MKV, o arquivo pode ir direto.
function versoesPlex(m: Metadado): Versao[] | undefined {
  if (!m.Media?.length || m.Media.every(x => x.id === undefined)) return undefined;
  return m.Media.map((x, n) => {
    const part = x.Part?.[0], fluxos = streams(m, n).map(fluxo), v = streams(m, n).find(f => f.streamType === 1);
    const codec = codecNormal(v?.codec || x.videoCodec), container = (part?.container || x.container || '').toLowerCase();
    return { id: String(x.id ?? n), largura: v?.width || x.width || 0, altura: v?.height || x.height || 0, codec,
      faixa: v ? faixaPlex(v) : 'SDR', tamanho: part?.size, bitrate: x.bitrate === undefined ? undefined : x.bitrate * 1000,
      container, copiavel: codec === 'h264' || (!!part?.key && !['mkv', 'matroska'].includes(container)), fluxos };
  });
}
function mapear(m: Metadado): Item {
  const temporada = m.type === 'season';
  const i: Item = { Id: id(m.ratingKey ?? m.key) || '', Type: tipo[m.type || ''] || '', Name: m.title || '',
    SeriesName: temporada ? m.parentTitle : m.grandparentTitle, SeasonName: m.parentTitle,
    SeriesId: id(temporada ? m.parentRatingKey : m.grandparentRatingKey), SeasonId: id(m.parentRatingKey),
    ParentId: id(m.parentRatingKey), IndexNumber: m.index, ParentIndexNumber: m.parentIndex, ProductionYear: m.year,
    PremiereDate: m.originallyAvailableAt, OfficialRating: m.contentRating, CommunityRating: m.audienceRating ?? m.rating,
    Overview: m.summary, Taglines: m.tagline ? [m.tagline] : undefined, Genres: m.Genre?.map(g => g.tag),
    Studios: m.studio ? [{ Name: m.studio }] : undefined, ChildCount: m.childCount,
    People: m.Role?.map(p => ({ Id: String(p.id), Name: p.tag, Role: p.role, PrimaryImageTag: p.thumb })),
    Chapters: m.Chapter?.map(c => ({ Name: c.tag ?? c.title, StartPositionTicks: ticks(c.startTimeOffset)! })),
    MediaStreams: streams(m).map(fluxo), ...((m.Media?.length || 0) > 1 ? { Versoes: versoesPlex(m) } : {}), RunTimeTicks: ticks(m.duration),
    ImageTags: { ...(m.thumb ? { Primary: m.thumb } : {}),
      ...(m.Image?.find(i => i.type === 'clearLogo')?.url ? { Logo: m.Image.find(i => i.type === 'clearLogo')!.url } : {}) },
    BackdropImageTags: m.art ? [m.art] : undefined, SeriesPrimaryImageTag: m.grandparentThumb,
    ParentBackdropItemId: m.grandparentRatingKey, ParentBackdropImageTags: m.grandparentArt ? [m.grandparentArt] : undefined,
    UserData: { Played: (m.viewCount || 0) > 0, PlaybackPositionTicks: ticks(m.viewOffset),
      PlayedPercentage: m.duration ? (m.viewOffset || 0) / m.duration * 100 : undefined,
      UnplayedItemCount: m.leafCount === undefined ? undefined : Math.max(0, m.leafCount - (m.viewedLeafCount || 0)), IsFavorite: false } };
  adicionado.set(i, m.addedAt || 0);
  return i;
}
async function pedir(s: Sessao, caminho: string, query?: QueryPlex, metodo?: string, keepalive = false) {
  try { return await respostaPlex(urlPlex(s.servidor, caminho, s.token, query), metodo, undefined, keepalive); }
  catch (e) { if (e instanceof ErroPlex && e.status === 401) notificarExpiracao(s); throw e; }
}
async function ler(s: Sessao, caminho: string, query?: QueryPlex): Promise<Container> {
  const d = await (await pedir(s, caminho, query)).json() as { MediaContainer?: Container };
  return d.MediaContainer || {};
}
const metadata = (d: Container) => d.Metadata || [];
const itens = (d: Container) => metadata(d).map(mapear);
// Hubs podem combinar Metadata e Directory (plex_mappers.dart:241-256).
const itensHub = (d: Container) => [...metadata(d), ...(d.Directory || []).map(m => ({ ...m,
  type: m.type || (m.leafCount !== undefined || m.childCount !== undefined ? 'show' : '') }))].map(mapear);
async function todos(s: Sessao, caminho: string): Promise<Item[]> {
  const saida: Item[] = [], paginas = new Set<string>(); let inicio = 0;
  while (true) {
    const d = await ler(s, caminho, { 'X-Plex-Container-Start': inicio, 'X-Plex-Container-Size': 100 });
    const lista = itens(d), assinatura = JSON.stringify(lista.map(i => i.Id));
    if (!lista.length || paginas.has(assinatura)) break;
    paginas.add(assinatura); saida.push(...lista); inicio += lista.length;
    if (d.totalSize !== undefined && inicio >= d.totalSize) break;
  }
  return saida;
}
async function bibliotecas(s: Sessao): Promise<Item[]> {
  const d = await ler(s, '/library/sections');
  // Capa da biblioteca = mosaico de capas do PMS (o thumb da seção é o ícone genérico /:/resources/…).
  return (d.Directory || []).map(b => ({ ...mapear(b), Id: b.key || '',
    ImageTags: (b.key ? { Primary: `/library/sections/${cod(b.key)}/composite/${(b as { updatedAt?: number }).updatedAt || 0}` } : {}) as Record<string, string>,
    CollectionType: ({ movie: 'movies', show: 'tvshows' } as Record<string, string>)[b.type || ''] || b.type }));
}
const bibliotecasDeVideo = (s: Sessao) => bibliotecas(s).then(l => l.filter(b => ['movies', 'tvshows'].includes(b.CollectionType || '')));
async function fileira(s: Sessao, retomar: boolean): Promise<Item[]> {
  const d = await ler(s, '/hubs', { identifier: 'home.continue,home.ondeck' });
  // Decide enquanto a identidade do hub ainda existe. Posição sozinha não identifica a origem.
  // PMS 1.43.4 real: hubIdentifier home.continue/home.ondeck, context hub.home.continue/hub.home.ondeck (J13_hubs_real.json).
  const lista = (d.Hub || []).flatMap(h => {
    const continuar = h.hubIdentifier === 'home.continue' || h.context === 'hub.home.continue';
    const proximo = !continuar && (h.hubIdentifier === 'home.ondeck' || h.context === 'hub.home.ondeck');
    return itensHub(h).filter(i => retomar ? continuar || (proximo && !!i.UserData?.PlaybackPositionTicks)
      : proximo && i.Type === 'Episode' && !i.UserData?.PlaybackPositionTicks);
  });
  const saida: Item[] = [];
  for (const i of lista) {
    const n = saida.findIndex(x => x.Id === i.Id || (i.Type === 'Episode' && i.SeriesId && x.SeriesId === i.SeriesId));
    if (n < 0) saida.push(i);
    else if (!saida[n].UserData?.PlaybackPositionTicks && i.UserData?.PlaybackPositionTicks) saida[n] = i;
  }
  return saida;
}
async function porIds(s: Sessao, ids: string[]): Promise<Item[]> {
  return ids.length ? itens(await ler(s, '/library/metadata/' + ids.map(cod).join(','))) : [];
}
async function item(s: Sessao, chave: string): Promise<Item> {
  const i = itens(await ler(s, `/library/metadata/${cod(chave)}`, { includeChapters: 1 }))[0];
  if (!i) throw new Error('Item Plex não encontrado.');
  return i;
}
async function novidades(s: Sessao, biblioteca: string, limite = 20): Promise<Item[]> {
  const recentes = itens(await ler(s, `/library/sections/${cod(biblioteca)}/recentlyAdded`, { 'X-Plex-Container-Size': limite }));
  const ids = [...new Set(recentes.filter(i => i.Type === 'Season' || i.Type === 'Episode')
    .map(i => i.Type === 'Episode' ? i.SeriesId : i.ParentId).filter((id): id is string => !!id))];
  const series = await porIds(s, ids), mapa = new Map(series.map(i => [i.Id, i]));
  const unicos = new Map<string, Item>();
  for (const i of recentes) {
    const serie = i.Type === 'Episode' ? i.SeriesId : i.Type === 'Season' ? i.ParentId : undefined;
    const obra = serie ? mapa.get(serie) : i;
    if (obra && !unicos.has(obra.Id)) { adicionado.set(obra, adicionado.get(i) || 0); unicos.set(obra.Id, obra); }
  }
  return [...unicos.values()].slice(0, limite);
}
async function destaque(s: Sessao, limite = 9): Promise<Item[]> {
  const libs = await bibliotecasDeVideo(s);
  const todas = (await Promise.all(libs.map(b => novidades(s, b.Id, limite)))).flat();
  return todas.sort((a, b) => (adicionado.get(b) || 0) - (adicionado.get(a) || 0))
    .filter((i, n, l) => l.findIndex(x => x.Id === i.Id) === n).slice(0, limite);
}
async function daBiblioteca(s: Sessao, biblioteca: string, inicio = 0, limite = 60, escolha?: OrdemBiblioteca) {
  const d = await ler(s, `/library/sections/${cod(biblioteca)}/all`, { sort: ordemValida(escolha?.ordem).plex, unwatched: escolha?.naoVistos ? 1 : undefined, 'X-Plex-Container-Start': inicio, 'X-Plex-Container-Size': limite });
  return { Items: itens(d), TotalRecordCount: d.totalSize ?? d.size ?? 0 };
}
const folhas = (s: Sessao, serie: string) => ler(s, `/library/metadata/${cod(serie)}/allLeaves`).then(itens);
function buscar(s: Sessao, termo: string, biblioteca: string): Promise<Item[]>;
function buscar(s: Sessao, termo: string, biblioteca: string, inicio: number, limite?: number, sinal?: AbortSignal): Promise<PaginaBusca>;
async function buscar(s: Sessao, termo: string, biblioteca: string, inicio?: number, limite = 30, sinal?: AbortSignal) {
  // Os hubs medidos não oferecem um cursor global confiável: total = recebidos, sem próxima página.
  if (inicio !== undefined && inicio > 0) return { Items: [], TotalRecordCount: 0 };
  let d: Container;
  try {
    const r = await respostaPlex(urlPlex(s.servidor, '/hubs/search', s.token, { query: termo, sectionId: biblioteca, limit: limite }), 'GET', sinal);
    d = (await r.json()).MediaContainer || {};
  } catch (e) { if (e instanceof ErroPlex && e.status === 401) notificarExpiracao(s); throw e; }
  const lista = (d.Hub || []).flatMap(itensHub).filter(i => i.Type === 'Movie' || i.Type === 'Series')
    .filter((i, n, l) => l.findIndex(x => x.Id === i.Id) === n);
  return inicio === undefined ? lista : { Items: lista, TotalRecordCount: lista.length };
}
// Vários PMS (Tucho, Guedes, Gabi, Locadora+: medido em 08/11) respondem 400 ao transcode com só uma dimensão:
// sempre mandar as duas. Capa 2:3 e fundo 16:9 cobrem a caixa (minSize 1); logo cabe dentro dela (sem minSize).
function imagem(s: Sessao, caminho: string | undefined, largura: number, altura: number, cobrir = true): string {
  return caminho ? urlPlex(s.servidor, '/photo/:/transcode', s.token, { width: Math.round(largura), height: Math.round(altura),
    ...(cobrir ? { minSize: 1 } : {}),
    // master plex_client.dart:4620-4627: evita reconversão repetida no PMS.
    upscale: 0, url: caminho }) : '';
}
const capa = (s: Sessao, i: Item, altura = 360) => imagem(s, i.Type === 'Episode' ? i.SeriesPrimaryImageTag || i.ImageTags?.Primary : i.ImageTags?.Primary, altura * 2 / 3, altura);
const fundo = (s: Sessao, i: Item, largura = 1920) => imagem(s, i.BackdropImageTags?.[0] || i.ParentBackdropImageTags?.[0], largura, largura * 9 / 16);
const logo = (s: Sessao, i: Item, largura = 600) => imagem(s, i.ImageTags?.Logo || i.ParentLogoImageTag, largura, largura / 2, false);
const naoSuportado = async (): Promise<never> => { throw new Error('naoSuportado'); };
const capacidades = Object.freeze({ favoritos: false, trocarSenha: false, foto: false, legendasRemotas: false,
  capitulos: true, emAlta: false, emBreve: false, similares: true, trailersLocais: false, previas: false });

// SRT externo é convertido aqui; o Player continua recebendo apenas URLs prontas.
function srtParaVtt(texto: string): string {
  const s = texto.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n').trim();
  if (s.startsWith('WEBVTT')) return s + '\n';
  let tempos = 0;
  const convertido = s.split('\n').map(linha => {
    if (!/^\s*\d{1,2}:\d{2}:\d{2}[,.]\d{3}\s+-->/.test(linha)) return linha;
    tempos++;
    return linha.replace(/(\d{1,2}:\d{2}:\d{2}),(\d{3})/g, '$1.$2');
  }).join('\n');
  if (!tempos) throw new Error('Legenda SRT inválida.');
  return 'WEBVTT\n\n' + convertido + '\n';
}
const blobs = new Map<string, string[]>();
// A extração de legenda tem sua própria sessão: encerrá-la nunca interrompe o vídeo.
const extracoes = new Map<string, string>();
async function encerrarExtracao(s: Sessao, sessao: string) {
  const propria = extracoes.get(sessao);
  extracoes.delete(sessao);
  if (propria) await pedir(s, '/video/:/transcode/universal/stop', { session: propria }, 'GET', true).catch(() => undefined);
}
async function legendaEmbutida(s: Sessao, m: Metadado, f: Stream, sessao: string, n = 0): Promise<FluxoPlano> {
  const part = m.Media![n].Part![0];
  const propria = sessao + '-legenda';
  const perfil = 'add-transcode-target(type=videoProfile&context=streaming&protocol=http&container=mkv'
    + '&videoCodec=h264,hevc,vp9,av1&audioCodec=aac,ac3,eac3,dca,truehd,opus,mp3,flac)'
    + '+add-transcode-target(type=subtitleProfile&context=streaming&protocol=http&container=webvtt&subtitleCodec=webvtt)';
  const q: QueryPlex = { path: '/library/metadata/' + m.ratingKey, mediaIndex: n, partIndex: 0, offset: 0,
    protocol: 'http', subtitles: 'sidecar', advancedSubtitles: 'text', directPlay: 1, directStream: 1,
    directStreamAudio: 1, session: propria, 'X-Plex-Session-Identifier': propria,
    'X-Plex-Client-Profile-Name': 'Generic', 'X-Plex-Client-Profile-Extra': perfil };
  try {
    // subtitleStreamID na URL de transcode é ignorado pelo PMS: a seleção pertence à parte/conta.
    // Como no áudio, a conta lembra a escolha; restaurar ao sair sobrescreveria escolhas de outra sessão.
    await pedir(s, `/library/parts/${cod(String(part.id))}`, { subtitleStreamID: f.id, allParts: 0 }, 'PUT');
    extracoes.set(sessao, propria);
    const d = await (await pedir(s, '/video/:/transcode/universal/decision', q)).json() as Decisao;
    if ((d.MediaContainer?.generalDecisionCode ?? 0) >= 2000) throw new Error('semLegenda');
    // O endpoint só extrai legenda; não inicia conversão de vídeo. O <track> carrega o VTT em fluxo.
    return { ...fluxo(f), Codec: 'webvtt', entrega: 'externa', url: urlPlex(s.servidor, '/video/:/transcode/universal/subtitles', s.token, q) };
  } catch {
    await encerrarExtracao(s, sessao);
    throw new Error('Não foi possível carregar a legenda embutida do Plex. Tente outra faixa ou desligue a legenda.');
  }
}
function liberar(p: Pick<Plano, 'sessaoReproducao'>) {
  for (const url of blobs.get(p.sessaoReproducao) || []) URL.revokeObjectURL(url);
  blobs.delete(p.sessaoReproducao);
}
async function lerFluxos(s: Sessao, m: Metadado, sessao: string, legenda?: number, n = 0): Promise<FluxoPlano[]> {
  const criadas: string[] = [];
  try {
    const lista: FluxoPlano[] = [];
    for (const f of streams(m, n)) {
      const base: FluxoPlano = fluxo(f);
      if (f.streamType !== 3) { lista.push(base); continue; }
      const codec = f.codec?.toLowerCase();
      if (!f.key && f.id === legenda && ['srt', 'vtt', 'webvtt'].includes(codec || '')) {
        try { lista.push(await legendaEmbutida(s, m, f, sessao, n)); }
        catch { lista.push({ ...base, entrega: 'embutida', erro: 'Não foi possível carregar a legenda do Plex. Tente outra faixa no menu Áudio e legendas.' }); }
        continue;
      }
      if (!f.key || !['srt', 'vtt', 'webvtt', 'ass', 'ssa'].includes(codec || '')) {
        lista.push({ ...base, entrega: 'embutida' }); continue;
      }
      let url = urlPlex(s.servidor, f.key, s.token);
      if (codec === 'srt') {
        try {
          const texto = await (await pedir(s, f.key)).text();
          url = URL.createObjectURL(new Blob([srtParaVtt(texto)], { type: 'text/vtt' }));
          criadas.push(url);
        } catch { continue; } // Uma legenda indisponível não impede tocar o vídeo.
      }
      lista.push({ ...base, entrega: 'externa', url });
    }
    if (criadas.length) blobs.set(sessao, [...(blobs.get(sessao) || []), ...criadas]);
    return lista;
  } catch (e) { for (const url of criadas) URL.revokeObjectURL(url); throw e; }
}
async function detalhe(s: Sessao, chave: string): Promise<Metadado> {
  const m = metadata(await ler(s, `/library/metadata/${cod(chave)}`))[0];
  if (!m) throw new Error('Item Plex não encontrado.');
  return m;
}
type PerfilDireto = { Type?: string; Container?: string; VideoCodec?: string; AudioCodec?: string };
const contem = (lista: string | undefined, valor: string) => (lista || '').toLowerCase().split(',').map(x => x.trim()).includes(valor.toLowerCase());
function aceita(m: Metadado, o: OpcoesReproducao, n = 0): boolean {
  const media = m.Media?.[n], part = media?.Part?.[0], faixas = streams(m, n);
  const container = part?.container || media?.container || '';
  if (o.semDireto || !part?.key || ['mkv', 'matroska'].includes(container.toLowerCase())) return false;
  const video = faixas.find(f => f.streamType === 1)?.codec || media?.videoCodec || '';
  const audio = faixas.find(f => f.streamType === 2 && f.default) || faixas.find(f => f.streamType === 2);
  const codecAudio = audio?.codec || media?.audioCodec;
  const perfis = o.perfil.DirectPlayProfiles as PerfilDireto[] | undefined;
  return !!video && !!perfis?.some(p => p.Type === 'Video' && contem(p.Container, container) && contem(p.VideoCodec, video)
    && (!codecAudio || contem(p.AudioCodec, codecAudio)));
}
const padrao = (faixas: Stream[], tipo: number) => faixas.find(f => f.streamType === tipo && f.selected)?.id
  ?? faixas.find(f => f.streamType === tipo && f.selected === undefined && f.default)?.id;
// O navegador não abre MKV nem AC-3: o Plex remonta em HLS (mpegts). Vídeo H.264 sai copiado; áudio vira AAC.
// Sem teto de bitrate: com teto, o servidor converte o vídeo inteiro (medido em 16/11 no PMS local).
const PERFIL_HLS = 'add-transcode-target(type=videoProfile&context=streaming&protocol=hls&container=mpegts'
  + '&videoCodec=h264&audioCodec=aac,mp3)';
const HLS = '/video/:/transcode/universal/';
function parametrosHls(id: string, sessao: string, n = 0): QueryPlex {
  return { path: '/library/metadata/' + id, mediaIndex: n, partIndex: 0, protocol: 'hls', fastSeek: 1,
    directPlay: 0, directStream: 1, directStreamAudio: 1, subtitles: 'none', session: sessao,
    'X-Plex-Session-Identifier': sessao, 'X-Plex-Client-Profile-Extra': PERFIL_HLS };
}
type Decisao = { MediaContainer?: { generalDecisionCode?: number; Metadata?: { Media?: { Part?: { Stream?: { streamType?: number; decision?: string }[] }[] }[] }[] } };
async function decidirHls(s: Sessao, id: string, sessao: string, n = 0): Promise<'remux' | 'conversao'> {
  let d: Decisao;
  try { d = await (await pedir(s, HLS + 'decision', parametrosHls(id, sessao, n))).json() as Decisao; }
  catch { throw new Error(TEXTO_SEM_PLAY); }
  const c = d.MediaContainer, codigo = c?.generalDecisionCode ?? 0;
  if (codigo >= 2000) throw new Error(TEXTO_SEM_PLAY);
  const video = c?.Metadata?.[0]?.Media?.[0]?.Part?.[0]?.Stream?.find(f => f.streamType === 1);
  return video?.decision === 'copy' ? 'remux' : 'conversao';
}
const TEXTO_SEM_PLAY = 'Este servidor Plex não liberou a reprodução deste vídeo no navegador.';
async function preparar(s: Sessao, i: Pick<Item, 'Id'>, o: OpcoesReproducao): Promise<Plano> {
  const m = await detalhe(s, i.Id), n = indiceMedia(m, o.fonteId);
  const media = m.Media?.[n], part = media?.Part?.[0];
  if (!media || !part) throw new Error('Este título não tem arquivo de vídeo no servidor.');
  const sessao = typeof globalThis.crypto?.randomUUID === 'function' ? globalThis.crypto.randomUUID()
    : 'plex-' + Date.now().toString(36) + Math.random().toString(36).slice(2);
  const direto = aceita(m, o, n);
  let metodo: Plano['metodo'] = 'direto';
  if (!direto) {
    // Faixa de áudio escolhida: o Plex lê a seleção da parte antes de montar o HLS.
    if (o.audio !== undefined && part.id !== undefined)
      await pedir(s, `/library/parts/${cod(String(part.id))}`, { audioStreamID: o.audio, allParts: 1 }, 'PUT').catch(() => undefined);
    metodo = await decidirHls(s, i.Id, sessao, n);
  }
  const legenda = o.legenda ?? padrao(streams(m, n), 3);
  let fluxos: FluxoPlano[];
  try { fluxos = await lerFluxos(s, m, sessao, legenda, n); }
  catch (e) { await encerrarExtracao(s, sessao); liberar({ sessaoReproducao: sessao }); throw e; }
  return { itemId: i.Id, fonteId: String(part.id), container: part.container || media.container,
    duracaoTicks: ticks(part.duration ?? media.duration ?? m.duration),
    url: direto ? urlPlex(s.servidor, part.key!, s.token) : urlPlex(s.servidor, HLS + 'start.m3u8', s.token, parametrosHls(i.Id, sessao, n)),
    tipo: direto ? 'direto' : 'hls', metodo, inicioAplicado: 0, sessaoReproducao: sessao,
    fluxos, fontesAss: [], audioPadrao: o.audio ?? padrao(streams(m, n), 2),
    legendaPadrao: fluxos.some(f => f.Type === 'Subtitle' && f.Index === legenda && !f.erro) ? legenda : -1 };
}
async function relatar(s: Sessao, p: Plano, fase: 'inicio' | 'progresso' | 'fim', r: PosicaoRelato) {
  if (fase === 'fim') { liberar(p); await encerrarExtracao(s, p.sessaoReproducao); }
  // Fato medido (plex_client.dart:2164-2179): POST sem corpo, não GET.
  const chamadas = [pedir(s, '/:/timeline', { ratingKey: p.itemId, key: '/library/metadata/' + p.itemId,
    state: fase === 'fim' ? 'stopped' : r.pausado ? 'paused' : 'playing',
    time: Math.round(r.posicaoTicks / 10_000), duration: p.duracaoTicks === undefined ? undefined : Math.round(p.duracaoTicks / 10_000),
    'X-Plex-Session-Identifier': p.sessaoReproducao }, 'POST', true).catch(() => undefined)];
  if (fase === 'fim' && r.motivo === 'concluido') chamadas.push(pedir(s, '/:/scrobble',
    { key: p.itemId, identifier: 'com.plexapp.plugins.library' }, 'GET', true).catch(() => undefined));
  return Promise.all(chamadas);
}
const semSimilares = new WeakSet<Sessao>();
async function similares(s: Sessao, chave: string): Promise<Item[]> {
  if (semSimilares.has(s)) return [];
  try { return itens(await ler(s, `/library/metadata/${cod(chave)}/similar`)).slice(0, 12); }
  catch { semSimilares.add(s); return []; }
}
export const plex: ApiServidor = {
  similares, trailers: async () => [], previaImagem: () => null,
  bibliotecas, bibliotecasDeVideo, continuar: s => fileira(s, true), proximos: s => fileira(s, false),
  novidades, destaque, daBiblioteca, daColecao: (s, id) => todos(s, `/library/collections/${cod(id)}/children`),
  favoritos: async () => ({ Items: [], TotalRecordCount: 0 }), porIds, item,
  temporadas: (s, id) => todos(s, `/library/metadata/${cod(id)}/children`),
  episodios: (s, _serie, temporada) => todos(s, `/library/metadata/${cod(temporada)}/children`),
  proximoDaSerie: (s, id) => folhas(s, id).then(l => l.find(i => !i.UserData?.Played) || null),
  seguinte: (s, ep) => folhas(s, ep.SeriesId || '').then(l => { const n = l.findIndex(i => i.Id === ep.Id); return n < 0 ? null : l[n + 1] || null; }),
  anterior: (s, ep) => folhas(s, ep.SeriesId || '').then(l => { const n = l.findIndex(i => i.Id === ep.Id); return n > 0 ? l[n - 1] : null; }),
  emAlta: async () => ({ titulo: '', itens: [] }), emBreve: async () => [], buscar,
  capaBiblioteca: (s, i) => imagem(s, i.ImageTags?.Primary, 480, 270), capa, fundo, logo,
  paisagem: (s, i, largura = 480) => imagem(s, i.ImageTags?.Primary || i.BackdropImageTags?.[0] || i.ParentBackdropImageTags?.[0], largura, largura * 9 / 16),
  fotoPessoa: (s: Sessao, p: Pessoa, largura = 160) => imagem(s, p.PrimaryImageTag, largura, largura), fotoUsuario: s => s.fotoTag || '',
  hashDe: () => undefined, temArte: (_s, i) => !!((i.BackdropImageTags?.length || i.ParentBackdropImageTags?.length) && (i.ImageTags?.Logo || i.ParentLogoImageTag)),
  marcarAssistido: async (s, chave, sim) => {
    await pedir(s, sim ? '/:/scrobble' : '/:/unscrobble', { key: chave, identifier: 'com.plexapp.plugins.library' });
    return (await item(s, chave)).UserData;
  },
  euMesmo: async s => ({ Id: s.usuarioId, Name: s.nome, PrimaryImageTag: s.fotoTag, Policy: { EnableSubtitleManagement: false } }),
  favoritar: naoSuportado, trocarSenha: naoSuportado, trocarFoto: naoSuportado, removerFoto: naoSuportado,
  buscarLegendas: naoSuportado, baixarLegenda: naoSuportado, capacidades: s => s && semSimilares.has(s) ? { ...capacidades, similares: false } : capacidades,
  preparar, faixas: async (s, p) => {
    const m = await detalhe(s, p.itemId);
    // A versão em reprodução é a Media cuja parte é a do plano (fonteId do Plex = id da parte).
    const n = Math.max(0, (m.Media || []).findIndex(x => String(x.Part?.[0]?.id) === p.fonteId));
    const lista = await lerFluxos(s, m, p.sessaoReproducao, undefined, n);
    return lista.map(f => p.fluxos.find(anterior => anterior.Index === f.Index && !anterior.IsExternal && anterior.url) ?? f);
  }, relatar,
  pararLegenda: (s, p) => encerrarExtracao(s, p.sessaoReproducao),
  // Libera blobs locais; no HLS também encerra a remontagem no servidor. Nenhuma timeline stopped duplicada.
  parar: async (s, p) => {
    liberar(p);
    await encerrarExtracao(s, p.sessaoReproducao);
    if (p.tipo === 'hls') await pedir(s, HLS + 'stop', { session: p.sessaoReproducao }, 'GET', true).catch(() => undefined);
  },
};
