// Explorar unificado (Lume, 09/11): lógica pura da Biblioteca, igual para Jellyfin e Plex.
//  "Tudo" junta as bibliotecas de vídeo numa grade só; o gênero filtra o que já chegou (os dois servidores mandam Genres).
import type { Item } from '../api/tipos.ts';

export const TUDO = 'tudo';
export type Pagina = { Items: Item[]; TotalRecordCount: number };
export type Fonte = (inicio: number, limite: number) => Promise<Pagina>;

const data = (i: Item) => i.PremiereDate || (i.ProductionYear ? String(i.ProductionYear) : '');
// mesma ordem que o servidor usa em cada biblioteca; "adicionados" não vem no item → as bibliotecas se alternam
export function comparador(ordem: string): ((a: Item, b: Item) => number) | null {
  if (ordem === 'nome') return (a, b) => (a.Name || '').localeCompare(b.Name || '', 'pt-BR', { sensitivity: 'base' });
  if (ordem === 'lancamento') return (a, b) => data(b).localeCompare(data(a));
  if (ordem === 'nota') return (a, b) => (b.CommunityRating ?? -1) - (a.CommunityRating ?? -1);
  return null;
}

// Junta várias bibliotecas paginadas numa só, mantendo a ordem: cada página pede o que falta a cada uma e intercala.
// O `inicio` de quem chama é ignorado (a junção guarda a posição de cada biblioteca).
export function juntarBibliotecas(fontes: Fonte[], ordem: string): Fonte {
  const est = fontes.map(f => ({ f, buf: [] as Item[], pos: 0, total: 0, fim: false }));
  const cmp = comparador(ordem);
  let vez = 0;
  return async (_inicio, n) => {
    await Promise.all(est.map(async e => {
      if (e.fim || e.buf.length >= n) return;
      const d = await e.f(e.pos, n);
      e.pos += d.Items.length; e.buf.push(...d.Items); e.total = d.TotalRecordCount;
      if (d.Items.length < n || e.pos >= e.total) e.fim = true;
    }));
    const out: Item[] = [];
    while (out.length < n) {
      if (est.some(e => !e.fim && !e.buf.length)) break; // falta buscar: fica para a próxima página
      const vivos = est.filter(e => e.buf.length);
      if (!vivos.length) break;
      const e = cmp ? vivos.reduce((m, x) => cmp(x.buf[0], m.buf[0]) < 0 ? x : m) : vivos[vez++ % vivos.length];
      out.push(e.buf.shift()!);
    }
    return { Items: out, TotalRecordCount: est.reduce((s, e) => s + e.total, 0) };
  };
}

// gêneros dos títulos que já chegaram, dos mais comuns para os menos (empate: A–Z); o escolhido nunca some da lista
export function generosDe(itens: Item[], max = 16, escolhido = ''): string[] {
  const n = new Map<string, number>();
  for (const i of itens) for (const g of i.Genres || []) if (g) n.set(g, (n.get(g) || 0) + 1);
  const l = [...n.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0], 'pt-BR')).slice(0, max).map(e => e[0]);
  if (escolhido && !l.includes(escolhido)) l.push(escolhido);
  return l.sort((a, b) => a.localeCompare(b, 'pt-BR'));
}
export const filtrarGenero = (itens: Item[], genero: string) => genero ? itens.filter(i => i.Genres?.includes(genero)) : itens;
