import type { Sessao } from './jf.ts';
import { cabecalho } from '@site/api/jellyfin.ts';
import { MEIA_HORA, DUAS_HORAS, meiaHora, podeTv, proximosIds, type Canal, type Programa } from './nucleo/canais.ts';

// Transporte isolado: 401/403 da capacidade não aciona a expiração global nem libera menu infantil.
async function json<T>(s: Sessao, caminho: string): Promise<T> {
  const ctl = new AbortController(), prazo = setTimeout(() => ctl.abort(), 12000);
  try {
    const r = await fetch(s.servidor + caminho, { headers: { Authorization: cabecalho(s.token) }, signal: ctl.signal });
    if (!r.ok) throw Object.assign(new Error(`TV ao vivo: HTTP ${r.status}`), { status: r.status });
    return await r.json() as T;
  } finally { clearTimeout(prazo); }
}
// sessaoGuardada() desserializa outro objeto no roteiro: identidade é servidor/usuário/token, nunca o objeto.
// Esta chave permanece só em memória, sem logs, URLs nem localStorage adicional.
const chaveSessao = (s: Sessao) => JSON.stringify([s.tipo, s.servidor, s.usuarioId, s.token]);
const capacidades = new Map<string, boolean>();
const sondas = new Map<string, Promise<boolean>>();
export const temTv = (s: Sessao) => capacidades.get(chaveSessao(s)) === true && s.tipo === 'jellyfin';
export function conferirTv(s: Sessao): Promise<boolean> {
  if (s.tipo !== 'jellyfin') return Promise.resolve(false);
  let p = sondas.get(chaveSessao(s));
  if (!p) {
    if (sondas.size >= 16) { sondas.clear(); capacidades.clear(); }
    const chave = chaveSessao(s);
    p = json<{ Policy?: { EnableLiveTvAccess?: boolean } }>(s, '/Users/Me').then(u => podeTv(s, u.Policy), (e: { status?: number }) => {
      // 4xx é resposta do servidor e vale até fechar; rede, prazo e 5xx passam: a próxima pergunta vai de novo
      if (!(e.status && e.status < 500)) sondas.delete(chave);
      return false;
    }).then(ok => { capacidades.set(chave, ok); return ok; });
    sondas.set(chave, p);
  }
  return p;
}
type Pagina<T> = { Items: T[]; TotalRecordCount?: number };
async function paginas<T>(s: Sessao, caminho: string): Promise<T[]> {
  const todos: T[] = [];
  for (let start = 0; ; start += 100) {
    const p = await json<Pagina<T>>(s, `${caminho}&StartIndex=${start}&Limit=100`);
    todos.push(...(p.Items || []));
    if (!p.Items?.length || p.Items.length < 100 || todos.length >= (p.TotalRecordCount ?? Infinity)) return todos;
  }
}
const catalogos = new WeakMap<Sessao, { ate: number; pedido: Promise<Canal[]> }>();
export async function canais(s: Sessao): Promise<Canal[]> {
  if (!await conferirTv(s)) throw new Error('Sem acesso à TV ao vivo.');
  const ja = catalogos.get(s);
  if (ja && ja.ate > Date.now()) return ja.pedido;
  const pedido = paginas<Canal>(s, `/LiveTv/Channels?UserId=${encodeURIComponent(s.usuarioId)}&AddCurrentProgram=true&EnableImages=true&EnableImageTypes=Primary&Fields=Overview,Genres,Tags&EnableUserData=true&SortBy=SortName&SortOrder=Ascending`);
  catalogos.set(s, { ate: meiaHora(Date.now()) + MEIA_HORA, pedido });
  pedido.catch(() => catalogos.delete(s));
  return pedido;
}
const caches = new WeakMap<Sessao, Map<string, Promise<Programa[]>>>();
/** Cache por sessão/canal/meia hora da janela e geração do relógio. Pedidos simultâneos compartilham promises. */
export async function programas(s: Sessao, ids: string[], inicio: number): Promise<Record<string, Programa[]>> {
  if (!temTv(s) || !ids.length) return {};
  let cache = caches.get(s);
  if (!cache) { cache = new Map(); caches.set(s, cache); }
  const c = cache, base = meiaHora(inicio), geracao = meiaHora(Date.now());
  const chave = (id: string) => `${id}|${base}|${geracao}`;
  if (c.size + ids.length > 512) c.clear();
  const faltam = [...new Set(ids)].filter(id => !c.has(chave(id)));
  if (faltam.length) {
    // Interseção, inclusive programas que começaram antes da borda (MinStartDate os excluiria).
    const q = new URLSearchParams({ UserId: s.usuarioId, ChannelIds: faltam.join(','), MaxStartDate: new Date(base + DUAS_HORAS).toISOString(), MinEndDate: new Date(base).toISOString(), Fields: 'Overview', EnableImages: 'true', EnableTotalRecordCount: 'true', SortBy: 'StartDate', SortOrder: 'Ascending' });
    const pedido = paginas<Programa>(s, '/LiveTv/Programs?' + q);
    for (const id of faltam) {
      const p = pedido.then(lista => lista.filter(p => p.ChannelId === id).sort((a,b) => Date.parse(a.StartDate) - Date.parse(b.StartDate)));
      c.set(chave(id), p);
      p.catch(() => c.delete(chave(id)));
    }
  }
  const pares = await Promise.all(ids.map(async id => [id, await c.get(chave(id))!] as const));
  return Object.fromEntries(pares);
}
export const imagemCanal = (s: Sessao, c: Canal) => c.ImageTags?.Primary ? `${s.servidor}/Items/${encodeURIComponent(c.Id)}/Images/Primary?maxWidth=160&maxHeight=80&quality=85&tag=${encodeURIComponent(c.ImageTags.Primary)}` : '';
const chaveRecentes = (s: Sessao) => `heisuca.tv.canais.${s.servidor}.${s.usuarioId}`;
export function recentes(s: Sessao): string[] {
  try { const l: unknown = JSON.parse(localStorage.getItem(chaveRecentes(s)) || '[]'); return Array.isArray(l) ? l.filter((x): x is string => typeof x === 'string').slice(0,10) : []; } catch { return []; }
}
export function lembrarCanal(s: Sessao, id: string) {
  try { localStorage.setItem(chaveRecentes(s), JSON.stringify(proximosIds(recentes(s), id))); } catch { /* quota: reprodução continua */ }
}
