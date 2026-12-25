import type { Tecla } from './teclas.ts';
import type { Item } from '@site/api/tipos.ts';
import type { Fonte, Pagina } from '@site/telas/explorar.ts';

export const PRAZO_PAGINA = 20000;
export function comPrazo<T>(p: Promise<T>, ms: number): Promise<T> {
  return new Promise((resolver, rejeitar) => {
    const prazo = setTimeout(() => rejeitar(Error('prazo')), ms);
    p.then(d => { clearTimeout(prazo); resolver(d); }, e => { clearTimeout(prazo); rejeitar(e); });
  });
}

/**
 * Junta as bibliotecas no "Tudo". Espera todas as fontes antes de rejeitar, para a tentativa seguinte não repetir
 * pedidos pendentes. `cmp` é o `comparador(ordem)` do site, recebido de fora para o núcleo não depender do site.
 */
export function juntarFontes(fontes: Fonte[], ordem: string, cmp: ((a: Item, b: Item) => number) | null): Fonte {
  const est = fontes.map(f => ({ f, buf: [] as Item[], pos: 0, total: 0, fim: false }));
  const data = (i: Item) => (i as Item & { DateCreated?: string }).DateCreated;
  let vez = 0;
  return async (_inicio, n): Promise<Pagina> => {
    let falhou = false, erro: unknown;
    await Promise.all(est.map(async e => {
      if (e.fim || e.buf.length >= n) return;
      try {
        const d = await e.f(e.pos, n);
        e.pos += d.Items.length; e.buf.push(...d.Items); e.total = d.TotalRecordCount;
        if (d.Items.length < n || e.pos >= e.total) e.fim = true;
      } catch (e) { if (!falhou) { falhou = true; erro = e; } }
    }));
    if (falhou) throw erro;
    const out: Item[] = [];
    while (out.length < n) {
      if (est.some(e => !e.fim && !e.buf.length)) break;
      const vivos = est.filter(e => e.buf.length);
      if (!vivos.length) break;
      const porData = ordem === 'adicionados' && vivos.every(e => typeof data(e.buf[0]) === 'string');
      const e = porData ? vivos.reduce((m, x) => data(x.buf[0])! > data(m.buf[0])! ? x : m)
        : cmp ? vivos.reduce((m, x) => cmp(x.buf[0], m.buf[0]) < 0 ? x : m) : vivos[vez++ % vivos.length];
      out.push(e.buf.shift()!);
    }
    return { Items: out, TotalRecordCount: est.reduce((s, e) => s + e.total, 0) };
  };
}

export const COLUNAS = 7, PW = 200, PH = 300, X0 = 96, Y0 = 320;
export const GX = (1728 - COLUNAS * PW) / (COLUNAS - 1), PASSO_Y = PH + 32, PAGINA = 60;
export interface FocoBiblioteca { zona: 'pilulas' | 'grade'; pilula: number; indice: number }
export const criarFocoBiblioteca = (pilula = 0): FocoBiblioteca => ({ zona: 'pilulas', pilula, indice: 0 });
export const esquerdaPoster = (coluna: number) => Math.round(X0 + coluna * (PW + GX));
export const deslocamento = (indice: number) => Math.max(0, Math.floor(indice / COLUNAS) - 1) * PASSO_Y;

export function rolagemPilulas(atual: number, esquerda: number, largura: number, visivel: number, folga = 8): number {
  return Math.max(0, Math.min(esquerda - folga, Math.max(atual, esquerda + largura + folga - visivel)));
}

export function moverBiblioteca(f: FocoBiblioteca, t: Tecla, carregados: number, pilulas: number, escolhida: number): boolean {
  if (f.zona === 'pilulas') {
    if (t === 'esquerda' && f.pilula > 0) { f.pilula--; return true; }
    if (t === 'direita' && f.pilula < pilulas - 1) { f.pilula++; return true; }
    if (t === 'baixo' && carregados) { f.zona = 'grade'; f.indice = Math.min(f.indice, carregados - 1); return true; }
    return false;
  }
  if (carregados === 0) {
    if (t === 'cima') { f.zona = 'pilulas'; f.pilula = escolhida; return true; }
    return false;
  }
  const i = f.indice, coluna = i % COLUNAS, linha = Math.floor(i / COLUNAS);
  if (t === 'cima' && !linha) { f.zona = 'pilulas'; f.pilula = escolhida; return true; }
  if (t === 'esquerda' && coluna) f.indice--;
  if (t === 'direita' && coluna < COLUNAS - 1 && i + 1 < carregados) f.indice++;
  if (t === 'cima' && linha) f.indice -= COLUNAS;
  if (t === 'baixo' && (linha + 1) * COLUNAS < carregados) f.indice = Math.min(i + COLUNAS, carregados - 1);
  if (t === 'canalMais') f.indice = Math.min(i + 3 * COLUNAS, carregados - 1);
  if (t === 'canalMenos') f.indice = Math.max(0, i - 3 * COLUNAS);
  return f.indice !== i;
}

/** true pede para fechar; longe do topo, o primeiro Voltar só sobe. */
export function voltarBiblioteca(f: FocoBiblioteca): boolean {
  if (f.zona === 'grade' && f.indice >= COLUNAS) { f.indice = 0; return false; }
  return true;
}

/** Cinco linhas de cartões; quatro de imagens, incluindo a folga inferior. */
export function janelaBiblioteca(indice: number, total: number) {
  const topo = Math.max(0, Math.floor(indice / COLUNAS) - 1);
  const faixa = (de: number, ate: number): [number, number] => [Math.min(total, de * COLUNAS), Math.min(total, (ate + 1) * COLUNAS)];
  return { cartoes: faixa(Math.max(0, topo - 1), topo + 3), imagens: faixa(topo, topo + 3) };
}
export const milhar = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, '.');
export function metaBiblioteca(i: { ProductionYear?: number; Genres?: string[] }): string {
  return [i.ProductionYear, i.Genres?.slice(0, 3).join(', ')].filter(Boolean).join(' · ');
}
export const titulos = (n: number) => n === 1 ? '1 título' : `${milhar(n)} títulos`;
/** "títulos" serve a qualquer biblioteca (Séries, Novelas...) sem errar o gênero da palavra. */
export function legendaBiblioteca(f: { total?: number }) {
  if (f.total === undefined) return 'Todos os títulos';
  return f.total > 1 ? `Todos os ${milhar(f.total)} títulos` : titulos(f.total);
}
/** Pede a página seguinte a 4 linhas do fim: mais que um pulo do CH+ (3 linhas), para o foco não esbarrar no fim. */
export const precisaPagina = (indice: number, carregados: number, total: number) => carregados < total && indice >= carregados - 4 * COLUNAS;

type PaginaItens<T> = { Items: T[]; TotalRecordCount: number };
/** Um pedido por vez, posição bruta do servidor e geração para descartar respostas antigas. */
export class PaginacaoBiblioteca<T extends { Id: string }> {
  itens: T[] = [];
  total = 0;
  inicio = 0;
  paginas = 0;
  ocupado = false;
  erro = false;
  private geracao = 0;
  private novamente = 0;
  private fim = false;
  private ids = new Set<string>();

  invalidar() { this.geracao++; this.ocupado = false; }
  podePedir(indice: number, agora = Date.now()): boolean {
    return !this.ocupado && !this.fim && agora >= this.novamente
      && (!this.paginas || precisaPagina(indice, this.itens.length, this.total));
  }
  async carregar(fonte: (i: number, l: number) => Promise<PaginaItens<T>>, agora = Date.now()): Promise<boolean> {
    if (this.ocupado || this.fim || agora < this.novamente) return false;
    const n = ++this.geracao;
    this.ocupado = true;
    try {
      const d = await fonte(this.inicio, PAGINA);
      if (n !== this.geracao) return false;
      this.inicio += d.Items.length;
      for (const it of d.Items) if (!this.ids.has(it.Id)) { this.ids.add(it.Id); this.itens.push(it); }
      this.total = d.TotalRecordCount;
      this.paginas++;
      this.fim = !d.Items.length || this.inicio >= this.total;
      this.erro = false;
      return true;
    } catch {
      if (n === this.geracao) { this.erro = true; this.novamente = Math.max(agora, Date.now()) + 2000; }
      return false;
    } finally { if (n === this.geracao) this.ocupado = false; }
  }
}
