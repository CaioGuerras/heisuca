import { alvoParaAssistir } from './nucleo/assistir.ts';
/* Dados da TV em cima da camada do site (`@site` = ../src): sessão, entrada, cabeçalho, pedidos e imagens são os
   mesmos do heisuca-web (etapa 1). Aqui fica só o que é da TV: fileiras, perfis e Título (a reprodução mora em reproducao.ts).
   Com __HS_TIZEN__ = true o site já se identifica ao Jellyfin como "Tizen" com o nome da TV e a versão do pacote.
   O token fica só no localStorage do app; nunca vai para log nem para a telemetria (medidas.ts mascara). */
import { ordemValida, type OrdemBiblioteca } from '@site/dados/ordem-biblioteca.ts';
import type { Pagina } from '@site/telas/explorar.ts';
import type { Item, Sessao } from '@site/api/tipos.ts';
import * as jf from '@site/api/jellyfin.ts';
import { cabecalho, obter, pedir } from '@site/api/jellyfin.ts';
import { apiDe, bibliotecasDeVideo, pode as podeServidor } from '@site/api/servidor.ts';
import { respostaPlex, urlPlex } from '@site/api/plex-tv.ts';
import { esquecerSessao, guardarSessao, servidoresSalvos, sessaoAtual } from '@site/api/contas.ts';
import { incluirPerfil, perfisDoServidor, tirarPerfil } from './nucleo/perfis.ts';
import { escolherAlvo } from './nucleo/titulo.ts';
import { estadoDaSonda, type EstadoServidor } from './nucleo/abertura.ts';
import { comTotalOpcional, filtrarBibliotecas, juntarContinuar, montarFileiras } from './nucleo/fileiras.ts';
import { esquecerContaPlex, tokenContaPlex } from './plex-conta.ts';
import { CARTOES, idCatalogo, imagemCatalogo, type MetaCatalogo } from './nucleo/smarthub.ts';

export type { Fluxo, Item, Sessao } from '@site/api/tipos.ts';
export { quandoExpirar } from '@site/api/expiracao.ts';
import { temTv } from './canais-api.ts';
export const pode = (s: Sessao, c: Parameters<typeof podeServidor>[1] | 'tvaovivo'): boolean => c === 'tvaovivo' ? temTv(s) : podeServidor(s, c);

/* Plex (0.4.2): o que tem as duas versões passa pelo adaptador do site (apiDe); o Jellyfin segue nas funções soltas de
   sempre, sem mudar nada no caminho que já foi aprovado na TV. */
const plex = (s: Sessao) => s.tipo === 'plex';
const item = (s: Sessao, id: string) => plex(s) ? apiDe(s).item(s, id) : jf.item(s, id);
const temporadas = (s: Sessao, id: string) => plex(s) ? apiDe(s).temporadas(s, id) : jf.temporadas(s, id);
const episodios = (s: Sessao, serie: string, temporada: string) => plex(s) ? apiDe(s).episodios(s, serie, temporada) : jf.episodios(s, serie, temporada);
const proximoDaSerie = (s: Sessao, id: string) => plex(s) ? apiDe(s).proximoDaSerie(s, id) : jf.proximoDaSerie(s, id);
export const seguinte = (s: Sessao, ep: Item) => plex(s) ? apiDe(s).seguinte(s, ep) : jf.seguinte(s, ep);
export const favoritar = (s: Sessao, id: string, sim: boolean) => plex(s) ? apiDe(s).favoritar(s, id, sim) : jf.favoritar(s, id, sim);
export const fundo = (s: Sessao, i: Item, largura?: number) => plex(s) ? apiDe(s).fundo(s, i, largura) : jf.fundo(s, i, largura);
/** O logo é medido em canvas e precisa de CORS. O cache do servidor guarda a primeira resposta, e sem Origin ela vem
    sem o cabeçalho: `cors=1` dá à TV uma entrada só dela, sempre pedida com Origin. O Jellyfin ignora o parâmetro. */
export function logo(s: Sessao, i: Item, largura?: number) {
  if (plex(s)) return apiDe(s).logo(s, i, largura);
  const url = jf.logo(s, i, largura);
  return url && `${url}&cors=1`;
}
export const paisagem = (s: Sessao, i: Item, largura?: number) => plex(s) ? apiDe(s).paisagem(s, i, largura) : jf.paisagem(s, i, largura);
/** Busca no acervo inteiro. O Plex busca por biblioteca: pergunta às de vídeo juntas e junta sem repetir. */
export async function buscarAcervo(s: Sessao, termo: string): Promise<Item[]> {
  if (!plex(s)) return jf.buscarAcervo(s, termo);
  const libs = await bibliotecasDeVideo(s);
  const listas = await Promise.all(libs.map(b => apiDe(s).buscar(s, termo, b.Id).catch(() => [] as Item[])));
  return listas.flat().filter((i, n, l) => l.findIndex(x => x.Id === i.Id) === n).slice(0, 40);
}
export { descobrir, entrarComSenha, esperarQuickConnect, iniciarQuickConnect, ErroEntrada } from '@site/api/entrada-jellyfin.ts';

export interface Fileira { titulo: string; itens: Item[]; bibliotecaId?: string; total?: number }

export const sessaoGuardada = (): Sessao | null => sessaoAtual();
/** Último Jellyfin usado (o campo Servidor da entrada é do Jellyfin; o Plex vem pela conta). */
export const servidorLembrado = (): string => servidoresSalvos().find(s => s.tipo !== 'plex')?.url || '';

// ---- Perfis guardados na TV (heisuca.tv.perfis) ----
// Cada perfil é uma Sessao inteira, com token, como a sessão em uso do site (heisuca.sessao): só no localStorage do app.
const PERFIS = 'heisuca.tv.perfis';
export const lerPerfis = (): Sessao[] => { try { const l = JSON.parse(localStorage.getItem(PERFIS) || '[]'); return Array.isArray(l) ? l : []; } catch { return []; } };
const gravarPerfis = (l: Sessao[]) => { try { localStorage.setItem(PERFIS, JSON.stringify(l)); } catch { /* sem espaço: segue só com a atual */ } };

/** Sessão que entrou (Entrada, troca ou a guardada ao abrir o app) passa a ser um perfil desta TV. */
export const lembrarPerfil = (s: Sessao) => gravarPerfis(incluirPerfil(lerPerfis(), s));
/** Os perfis do servidor em uso, o atual primeiro. */
export const perfisDe = (atual: Sessao): Sessao[] => perfisDoServidor(lerPerfis(), atual);
/** Perfil que saiu ou cujo token morreu. */
export const esquecerPerfil = (s: Sessao) => gravarPerfis(tirarPerfil(lerPerfis(), s));

/** Confere no servidor se o token do perfil ainda vale (sem disparar o aviso de 401 da sessão em uso). */
export async function perfilVale(s: Sessao): Promise<boolean> {
  const ctl = new AbortController();
  const prazo = setTimeout(() => ctl.abort(), 8000);
  try {
    const r = plex(s)
      ? await fetch(urlPlex(s.servidor, '/', s.token), { headers: { Accept: 'application/json' }, signal: ctl.signal })
      : await fetch(`${s.servidor}/Users/Me`, { headers: { Authorization: cabecalho(s.token) }, signal: ctl.signal });
    return r.status !== 401 && r.status !== 403;   // outro erro (5xx): deixa trocar; o 401 de depois tira o perfil
  } catch { return true; }                          // rede ou prazo: idem
  finally { clearTimeout(prazo); }
}

/** Sonda da abertura (login salvo): o servidor responde e o token ainda vale? Prazo de 15 s; 401/403 = recusado. */
export async function sondarServidor(s: Sessao): Promise<EstadoServidor> {
  const online = navigator.onLine !== false;
  if (!online) return 'offline';
  const ctl = new AbortController();
  const prazo = setTimeout(() => ctl.abort(), 15000);
  try {
    const r = plex(s)
      ? await fetch(urlPlex(s.servidor, '/', s.token), { headers: { Accept: 'application/json' }, signal: ctl.signal })
      : await fetch(`${s.servidor}/Users/Me`, { headers: { Authorization: cabecalho(s.token) }, signal: ctl.signal });
    return estadoDaSonda(r.status, navigator.onLine !== false);
  } catch { return estadoDaSonda('rede', navigator.onLine !== false); }
  finally { clearTimeout(prazo); }
}

/** Troca para um perfil guardado: vira a sessão em uso (o anterior continua guardado e logado). */
export function usarPerfil(s: Sessao) { guardarSessao(s); lembrarPerfil(s); }
/** Põe de volta a sessão em uso de antes (entrada cancelada depois que o login já gravou a nova). */
export function restaurarSessao(antes: Sessao | null) { if (antes) guardarSessao(antes); else esquecerSessao(); }

/** Foto do usuário em `px`×`px`, ou vazio quando ele não tem foto. */
export const fotoPerfil = (s: Sessao, px: number): string =>
  plex(s) ? (/^https:\/\//.test(s.fotoTag || '') ? s.fotoTag! : '')   // Plex: a foto da conta no plex.tv
  : s.fotoTag ? `${s.servidor}/Users/${s.usuarioId}/Images/Primary?fillWidth=${px}&fillHeight=${px}&quality=90&format=Webp&tag=${s.fotoTag}` : '';

/** Esquece a sessão neste aparelho e avisa o servidor (o token morre lá); o endereço do servidor fica lembrado. */
export function sair(s: Sessao) {
  esquecerSessao(); esquecerPerfil(s);
  if (plex(s)) { if (!lerPerfis().some(p => plex(p) && p.usuarioId === s.usuarioId)) esquecerContaPlex(s.usuarioId); return; }   // Plex: o token é da conta no plex.tv; sair aqui só esquece neste aparelho
  pedir(s, 'POST', '/Sessions/Logout').catch(() => { /* sai mesmo assim */ });
}

/** Entrada cancelada que ainda assim voltou com sessão: o token morre no servidor, e a sessão guardada só é apagada se
    for essa (uma entrada nova, feita no meio, fica). */
export function descartar(s: Sessao) {
  if (sessaoAtual()?.token === s.token) esquecerSessao();
  if (plex(s)) return;
  pedir(s, 'POST', '/Sessions/Logout').catch(() => { /* morre sozinho quando vencer */ });
}

/** Token já recusado pelo servidor (401): só esquece aqui. Avisar o servidor de novo daria outro 401 e outro aviso. */
export function esquecer(s?: Sessao) {
  esquecerSessao();
  if (s) esquecerPerfil(s);
}

/** Cartão da grade em px reais da base 1920×1080. A capa vem do servidor exatamente nesse tamanho (fillWidth e
    fillHeight): a TV não decodifica pixel a mais. */
export const CAPA_L = 200;
export const CAPA_A = 300;
export type FormatoCapa = 'Webp' | 'Jpg';

/** Pôster 2:3 no tamanho do cartão; episódio usa o da série. WebP por padrão; Jpg só para a medida do autoteste.
    Vazio quando não há imagem. (O site força WebP e só aceita a altura; por isso a TV monta o endereço aqui.) */
export function capa(s: Sessao, i: Item, formato: FormatoCapa = 'Webp'): string {
  if (plex(s)) return apiDe(s).capa(s, i, CAPA_A);   // /photo/:/transcode do PMS, 200×300 (o PMS escolhe o formato)
  const [id, tag] = i.ImageTags?.Primary && i.Type !== 'Episode' ? [i.Id, i.ImageTags.Primary]
    : i.SeriesId && i.SeriesPrimaryImageTag ? [i.SeriesId, i.SeriesPrimaryImageTag]
    : i.ImageTags?.Primary ? [i.Id, i.ImageTags.Primary] : ['', ''];
  if (!id) return '';
  return `${s.servidor}/Items/${id}/Images/Primary?fillWidth=${CAPA_L}&fillHeight=${CAPA_A}&quality=90&format=${formato}&tag=${tag}`;
}

/** Cartão 16:9 da Início da Base v2 (384×216), no tamanho exato: miniatura do episódio, Thumb, Thumb da série ou o
    fundo. Vazio quando não há imagem (o cartão mostra o nome). */
export const QUADRO_L = 384;
export const QUADRO_A = 216;
export function quadro(s: Sessao, i: Item, formato: FormatoCapa = 'Webp'): string {
  if (plex(s)) return apiDe(s).paisagem(s, i, QUADRO_L);
  const [id, tipo, tag] = i.Type === 'Episode' && i.ImageTags?.Primary ? [i.Id, 'Primary', i.ImageTags.Primary]
    : i.ImageTags?.Thumb ? [i.Id, 'Thumb', i.ImageTags.Thumb]
    : i.ParentThumbItemId && i.ParentThumbImageTag ? [i.ParentThumbItemId, 'Thumb', i.ParentThumbImageTag]
    : i.BackdropImageTags?.length ? [i.Id, 'Backdrop/0', i.BackdropImageTags[0]]
    : i.ParentBackdropItemId && i.ParentBackdropImageTags?.length ? [i.ParentBackdropItemId, 'Backdrop/0', i.ParentBackdropImageTags[0]]
    : ['', '', ''];
  if (!id) return '';
  return `${s.servidor}/Items/${id}/Images/${tipo}?fillWidth=${QUADRO_L}&fillHeight=${QUADRO_A}&quality=85&format=${formato}&tag=${tag}`;
}

// Overview, Logo, Backdrop e Thumb para o destaque e os cartões 16:9; UserData para a barra de progresso e o Continuar
const CAMPOS = 'Fields=PrimaryImageAspectRatio,Overview&EnableImageTypes=Primary,Backdrop,Logo,Thumb&ImageTypeLimit=1&EnableUserData=true';
const itens = (s: Sessao, consulta: string): Promise<Item[]> =>
  obter<{ Items: Item[] }>(s, consulta).then(r => r.Items || [], () => []);

/** Só bibliotecas de vídeo, na ordem do servidor. */
export async function bibliotecasDaTv(s: Sessao): Promise<Item[]> {
  const lista = plex(s) ? await bibliotecasDeVideo(s)
    : (await obter<{ Items?: Item[] }>(s, `/Users/${s.usuarioId}/Views`)).Items || [];
  return filtrarBibliotecas(lista);
}

/** A grade da TV não mistura coleções com filmes e séries. */
export async function paginaBiblioteca(s: Sessao, bibliotecaId: string, inicio: number, limite: number, escolha: OrdemBiblioteca): Promise<Pagina> {
  const ordem = ordemValida(escolha.ordem);
  const d = plex(s) ? await apiDe(s).daBiblioteca(s, bibliotecaId, inicio, limite, escolha)
    : await obter<Pagina>(s, `/Users/${s.usuarioId}/Items?ParentId=${encodeURIComponent(bibliotecaId)}&Recursive=true&IncludeItemTypes=Movie,Series`
      + `&SortBy=${ordem.jellyfin}&SortOrder=${ordem.valor === 'nome' ? 'Ascending' : 'Descending'}`
      + (escolha.naoVistos ? '&Filters=IsUnplayed' : '')
      + `&StartIndex=${inicio}&Limit=${limite}&EnableTotalRecordCount=true`
      + '&Fields=ProductionYear,Genres,PrimaryImageAspectRatio,DateCreated&EnableImageTypes=Primary&ImageTypeLimit=1&EnableUserData=true');
  return { Items: d.Items || [], TotalRecordCount: d.TotalRecordCount || 0 };
}

async function fileiraBiblioteca(s: Sessao, b: Item, novidades: () => Promise<Item[]>): Promise<Fileira> {
  const dados = await comTotalOpcional(novidades(),
    paginaBiblioteca(s, b.Id, 0, 1, { ordem: 'nome', naoVistos: false }).then(d => d.TotalRecordCount));
  return { titulo: b.Name, bibliotecaId: b.Id, ...dados };
}

/** Mesma ordem do site, sem completar listas curtas com itens de outra origem. */
export async function fileiras(s: Sessao): Promise<Fileira[]> {
  if (plex(s)) return fileirasPlex(s);
  const u = s.usuarioId;
  const libs = await bibliotecasDaTv(s).catch(() => [] as Item[]);
  const [resume, next, alta, novas, breve] = await Promise.all([
    itens(s, `/Users/${u}/Items/Resume?MediaTypes=Video&Recursive=true&${CAMPOS}&Limit=20`),
    itens(s, `/Shows/NextUp?UserId=${u}&EnableResumable=false&EnableRewatching=false&${CAMPOS}&Limit=20`),
    jf.emAlta(s).catch(() => ({ titulo: '', itens: [] as Item[] })),
    Promise.all(libs.map(b => fileiraBiblioteca(s, b, () => jf.novidades(s, b.Id, 20)))),
    Promise.all([jf.emBreve(s, 'tv').catch(() => []), jf.emBreve(s, 'movie').catch(() => [])])
      .then(async listas => {
        const ids = [...new Set(listas.flat().map(i => i.jf).filter((id): id is string => !!id))];
        const lista = await jf.porIds(s, ids).catch(() => []);
        const mapa = new Map(lista.map(i => [i.Id, i]));
        return ids.flatMap(id => mapa.has(id) ? [mapa.get(id)!] : []);
      }),
  ]);
  return montarFileiras([
    { titulo: 'Continuar assistindo', itens: juntarContinuar(resume, next) }, alta, ...novas,
    { titulo: 'Em breve', itens: breve },
  ], (i: Item) => !!capa(s, i));
}

/** Plex: os mesmos hubs de Continuar e novidades de cada biblioteca. */
async function fileirasPlex(s: Sessao): Promise<Fileira[]> {
  const api = apiDe(s);
  const libs = await bibliotecasDaTv(s).catch(() => [] as Item[]);
  const [resume, next, novas] = await Promise.all([
    api.continuar(s).catch(() => []), api.proximos(s).catch(() => []),
    Promise.all(libs.map(b => fileiraBiblioteca(s, b, () => api.novidades(s, b.Id, 20)))),
  ]);
  return montarFileiras([{ titulo: 'Continuar assistindo', itens: juntarContinuar(resume, next) }, ...novas], (i: Item) => !!capa(s, i));
}

export const similares = (s: Sessao, id: string): Promise<Item[]> =>
  (plex(s) ? apiDe(s).similares(s, id) : jf.similares(s, id)).catch(() => []);

// Diários de uma Apotecária, T1E9 "Suicídio ou Assassinato?" (mkv h264 1080p, áudio por+jpn, ASS por [Full])
export const EPISODIO_PROVA = '117cace792b243c7a427f9a0e39f695c';

// ---- Título (etapa 2) ----
export const TOCAVEIS = ['Movie', 'Episode', 'Video', 'MusicVideo'];

/** O que a tela do Título mostra. Episódio aberto (Continuar assistindo, Próximos) vira a página da série com ele em
    foco; série traz o próximo episódio a assistir: o NextUp, ou o episódio pela metade quando ele vem igual ou depois
    (o NextUp de quem nunca terminou um episódio devolve o 1º, mesmo com o 4º pela metade). */
export interface DadosTitulo { titulo: Item; alvo: Item | null; temporadas: Item[] }

export async function dadosTitulo(s: Sessao, id: string): Promise<DadosTitulo> {
  const it = await item(s, id);
  if (it.Type === 'Episode' && it.SeriesId) {
    const [serie, temps] = await Promise.all([item(s, it.SeriesId), temporadas(s, it.SeriesId).catch(() => [])]);
    return { titulo: serie, alvo: it, temporadas: temps };
  }
  if (it.Type === 'Series' && plex(s)) {
    // o PMS não tem um Resume por série: o próximo não visto (allLeaves) já é o que está pela metade
    const [proximo, temps] = await Promise.all([proximoDaSerie(s, it.Id).catch(() => null), temporadas(s, it.Id).catch(() => [])]);
    return { titulo: it, alvo: proximo, temporadas: temps };
  }
  if (it.Type === 'Series') {
    const emCurso = obter<{ Items: Item[] }>(s, `/Users/${s.usuarioId}/Items/Resume?ParentId=${it.Id}&Recursive=true`
      + '&MediaTypes=Video&Limit=1&Fields=Overview,MediaStreams&EnableUserData=true').then(r => (r.Items || [])[0] || null, () => null);
    const [proximo, meio, temps] = await Promise.all([proximoDaSerie(s, it.Id).catch(() => null), emCurso,
      temporadas(s, it.Id).catch(() => [])]);
    return { titulo: it, alvo: escolherAlvo(proximo, meio), temporadas: temps };
  }
  return { titulo: it, alvo: null, temporadas: [] };
}

export const alvoAssistir = (s: Sessao, it: Item): Promise<Item | null> => alvoParaAssistir(it, {
  proximo: id => proximoDaSerie(s,id), temporadas: id => temporadas(s,id), episodios: (serie,temp) => episodios(s,serie,temp),
});

export const episodiosDa = (s: Sessao, serieId: string, temporadaId: string): Promise<Item[]> =>
  episodios(s, serieId, temporadaId).then(l => l || []);


// ---- Smart Hub (0.4.5) ----
/** Imagem 16:9 de 640×360 em JPEG para o cartão do Smart Hub (o sistema da TV baixa sozinho: sem token no endereço,
    o Jellyfin serve imagem sem login). Episódio: a miniatura dele; senão Thumb, senão fundo. Vazio sem imagem. */
function imagemHub(s: Sessao, i: Item): string {
  const q = 'fillWidth=640&fillHeight=360&quality=85&format=Jpg';
  if (i.Type === 'Episode' && i.ImageTags?.Primary) return `${s.servidor}/Items/${i.Id}/Images/Primary?${q}&tag=${i.ImageTags.Primary}`;
  if (i.ImageTags?.Thumb) return `${s.servidor}/Items/${i.Id}/Images/Thumb?${q}&tag=${i.ImageTags.Thumb}`;
  if (i.ParentThumbItemId && i.ParentThumbImageTag) return `${s.servidor}/Items/${i.ParentThumbItemId}/Images/Thumb?${q}&tag=${i.ParentThumbImageTag}`;
  if (i.BackdropImageTags?.[0]) return `${s.servidor}/Items/${i.Id}/Images/Backdrop?${q}&tag=${i.BackdropImageTags[0]}`;
  if (i.ParentBackdropItemId && i.ParentBackdropImageTags?.[0]) return `${s.servidor}/Items/${i.ParentBackdropItemId}/Images/Backdrop?${q}&tag=${i.ParentBackdropImageTags[0]}`;
  return '';
}

type BlocoSmartHub = { titulo: string; itens: (Item & { imagem: string })[] };
/** Contagem do último Smart Hub do Plex para a telemetria (só números e o tipo de token, nunca o token). */
export interface ContagemHubPlex {
  itens: number; comGuid: number; comImagem: number;
  token: 'conta' | 'servidor'; catalogo: { ok: number; recusou: number; outro: number; rede: number };
}
type Respostas = ContagemHubPlex['catalogo'];

// imagem pública por id do catálogo. Guarda a resposta (inclusive a vazia de quem não tem imagem): a grade volta várias
// vezes por sessão e o catálogo não muda; reabrir o app recomeça. Recusa (401) e rede não ficam guardadas.
const catalogo = new Map<string, Promise<string>>();
function imagemDoCatalogo(id: string, token: string, n: Respostas): Promise<string> {
  const ja = catalogo.get(id);
  if (ja) return ja;
  // O catálogo recusa pedido de app sem token (401 com Origin; o curl sem Origin passa). O token vai no cabeçalho, que
  // ele aceita no preflight (Access-Control-Allow-Headers: x-plex-token,accept): o endereço da imagem não leva token.
  const p = fetch(`https://metadata.provider.plex.tv/library/metadata/${id}`,
    { headers: { Accept: 'application/json', 'X-Plex-Token': token } })
    .then(async r => {
      if (r.ok) { n.ok++; const d = await r.json() as { MediaContainer?: { Metadata?: MetaCatalogo[] } }; return imagemCatalogo(d?.MediaContainer?.Metadata?.[0]); }
      if (r.status === 401 || r.status === 403) { n.recusou++; catalogo.delete(id); } else n.outro++;
      return '';
    })
    .catch(() => { n.rede++; catalogo.delete(id); return ''; });
  catalogo.set(id, p);
  return p;
}

type GuidPmS = { ratingKey?: string | number; guid?: string; grandparentGuid?: string };
/** guid de cada item no PMS, numa consulta só (/library/metadata/1,2,3). O Item do site não guarda o guid. */
async function guidsPlex(s: Sessao, ids: string[]): Promise<Map<string, GuidPmS>> {
  const mapa = new Map<string, GuidPmS>();
  const chaves = ids.filter(i => /^\d+$/.test(i));
  if (!chaves.length) return mapa;
  const r = await respostaPlex(urlPlex(s.servidor, `/library/metadata/${chaves.join(',')}`, s.token));
  const d = await r.json() as { MediaContainer?: { Metadata?: GuidPmS[] } };
  for (const m of d.MediaContainer?.Metadata || []) if (m.ratingKey !== undefined) mapa.set(String(m.ratingKey), m);
  return mapa;
}

/** Plex: Continuar e Próximos do PMS; a imagem vem do catálogo público do Plex (o endereço do cartão fica guardado no
    sistema da TV, e a imagem do PMS só sai com o token). Episódio sem cena no catálogo usa o fundo da série. */
export async function blocosSmartHubPlex(s: Sessao): Promise<{ blocos: BlocoSmartHub[]; contagem: ContagemHubPlex }> {
  const api = apiDe(s);
  const [cont, prox0] = await Promise.all([api.continuar(s).catch(() => [] as Item[]), api.proximos(s).catch(() => [] as Item[])]);
  const ja = new Set(cont.map(i => i.Id));
  const listas = [cont.slice(0, CARTOES), prox0.filter(i => !ja.has(i.Id)).slice(0, CARTOES)];
  const todos = listas.flat();
  const guids = await guidsPlex(s, todos.map(i => i.Id)).catch(() => new Map<string, GuidPmS>());
  const daConta = tokenContaPlex(s.usuarioId), token = daConta || s.token;
  const n: Respostas = { ok: 0, recusou: 0, outro: 0, rede: 0 };
  const imagem = async (i: Item): Promise<string> => {
    const g = guids.get(i.Id);
    const proprio = idCatalogo(g?.guid), serie = idCatalogo(g?.grandparentGuid);
    return (proprio ? await imagemDoCatalogo(proprio, token, n) : '') || (serie ? await imagemDoCatalogo(serie, token, n) : '');
  };
  const com = (l: Item[]) => Promise.all(l.map(async i => ({ ...i, imagem: await imagem(i) })));
  const [a, b] = await Promise.all(listas.map(com));
  const contagem = { itens: todos.length,
    comGuid: todos.filter(i => idCatalogo(guids.get(i.Id)?.guid) || idCatalogo(guids.get(i.Id)?.grandparentGuid)).length,
    comImagem: [...a, ...b].filter(i => i.imagem).length, token: daConta ? 'conta' as const : 'servidor' as const, catalogo: n };
  return { blocos: [{ titulo: 'Continuar assistindo', itens: a }, { titulo: 'Próximos episódios', itens: b }], contagem };
}

/** Continuar e Próximos de verdade (sem a reserva do sorteio que completa a grade). Plex: blocosSmartHubPlex. */
export async function blocosSmartHub(s: Sessao): Promise<BlocoSmartHub[]> {
  if (plex(s)) return (await blocosSmartHubPlex(s)).blocos;
  const u = s.usuarioId;
  const campos = 'Fields=ParentId&EnableImageTypes=Primary,Thumb,Backdrop&ImageTypeLimit=1&EnableUserData=false&Limit=12';
  const [cont, prox] = await Promise.all([
    itens(s, `/Users/${u}/Items/Resume?MediaTypes=Video&Recursive=true&${campos}`),
    itens(s, `/Shows/NextUp?UserId=${u}&${campos}`),
  ]);
  const ja = new Set(cont.map(i => i.Id));
  const com = (l: Item[]) => l.map(i => ({ ...i, imagem: imagemHub(s, i) }));
  return [
    { titulo: 'Continuar assistindo', itens: com(cont) },
    { titulo: 'Próximos episódios', itens: com(prox.filter(i => !ja.has(i.Id))) },
  ];
}
