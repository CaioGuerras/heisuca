import { relogio } from './titulo.ts';

/** Hora local do aparelho; a duração restante nunca pode ser negativa. */
export function terminaAs(total: number, tempo: number, agora = new Date()): string {
  if (!Number.isFinite(total) || total <= 0 || !Number.isFinite(tempo)) return '';
  const fim = new Date(agora.getTime() + Math.max(0, total - Math.max(0, tempo)) * 1000);
  return `termina às ${String(fim.getHours()).padStart(2, '0')}:${String(fim.getMinutes()).padStart(2, '0')}`;
}

/** IDs distintos, na ordem do servidor; a última versão volta à primeira. */
export function proximaVersao(ids: readonly string[], atual?: string): string | undefined {
  const unicos = ids.filter((id, i) => !!id && ids.indexOf(id) === i);
  if (unicos.length < 2) return undefined;
  const n = atual ? unicos.indexOf(atual) : 0;
  return unicos[(Math.max(0, n) + 1) % unicos.length];
}

export function mostrarPausa(estado: string, painel: boolean, info: boolean, inativoMs: number): boolean {
  return estado === 'pausado' && !painel && !info && inativoMs >= 5000;
}

/** Toques consecutivos na mesma direção, separados por menos de 450 ms. */
export function passoSalto(conta: number): number {
  return conta >= 16 ? 60000 : conta >= 6 ? 30000 : 10000;
}

/** A sequência independe do seekTo: a TV pode ainda estar concluindo o salto anterior. */
export function sequenciaSalto(conta: number, direcaoAnterior: number, ultimoMs: number, direcao: number, agoraMs: number): number {
  return direcao === direcaoAnterior && agoraMs - ultimoMs < 450 ? conta + 1 : 1;
}

/** Tempo restante independente da posição otimista de seek e sem duração negativa. */
export function tempoRestante(total: number, tempo: number): string {
  return Number.isFinite(total) && total > 0 && Number.isFinite(tempo)
    ? `−${relogio(Math.max(0, total - Math.max(0, tempo)) * 10_000_000)}` : '';
}
/** Prévia pura em milissegundos. Nunca toca no AVPlay. O relógio do chamador confirma uma única vez. */
export class Arraste {
  alvo = -1;
  private conta = 0;
  private direcao = 0;
  private ultimo = -Infinity;
  private prazo = Infinity;
  mover(direcao: number, agora: number, tempo: number, total: number): number {
    this.conta = sequenciaSalto(this.conta, this.direcao, this.ultimo, direcao, agora);
    this.direcao = direcao;
    this.ultimo = agora;
    const base = this.alvo >= 0 ? this.alvo : tempo;
    this.alvo = Math.max(0, Math.min(total > 0 ? Math.max(0, total - 1000) : Infinity, base + direcao * passoSalto(this.conta)));
    this.prazo = agora + 1200;
    return this.alvo;
  }
  soltar(direcao: number, agora: number): boolean {
    if (this.alvo < 0 || direcao !== this.direcao) return false;
    this.prazo = Math.min(this.prazo, agora + 500);
    return true;
  }
  espera(agora: number): number { return Math.max(0, this.prazo - agora); }
  confirmar(agora: number): number | null {
    if (this.alvo < 0 || agora < this.prazo) return null;
    const alvo = this.alvo;
    this.cancelar();
    return alvo;
  }
  cancelar() {
    this.alvo = -1; this.conta = 0; this.direcao = 0; this.ultimo = -Infinity; this.prazo = Infinity;
  }
}
