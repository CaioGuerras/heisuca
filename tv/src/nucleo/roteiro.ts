/* Teste completo (roteiro.ts), parte sem DOM: resultado dos passos, resumo e o que vai na telemetria.
   A telemetria leva só nome do passo, ok e detalhes curtos (contagens e sim/não), nunca título do que se assiste. */

export interface ResultadoPasso { nome: string; ok: boolean; falhas: string[]; notas: string[]; ms: number; pulado?: string }

/** Junta as checagens de um passo: cada `confere` falso vira uma falha com o rótulo. */
export class Checagem {
  falhas: string[] = [];
  notas: string[] = [];
  pulado = '';
  confere(cond: unknown, rotulo: string): boolean { if (!cond) this.falhas.push(rotulo); return !!cond; }
  nota(t: string) { this.notas.push(t); }
  /** O passo não se aplica aqui: não é OK nem falha, e aparece assim no resultado. */
  pular(motivo: string) { this.pulado = motivo; }
}

export function fecharPasso(nome: string, c: Checagem, ms: number, erro?: string): ResultadoPasso {
  const falhas = erro ? [...c.falhas, 'erro: ' + erro] : c.falhas.slice();
  return { nome, ok: falhas.length === 0, falhas, notas: c.notas.slice(), ms: Math.round(ms), ...(c.pulado && !falhas.length ? { pulado: c.pulado } : {}) };
}

export const estadoDoPasso = (r: ResultadoPasso) => r.pulado ? 'pulado' : r.ok ? 'bom' : 'ruim';

/** Uma linha por passo, para a tela final e para Medidas. */
export function linhaDoPasso(r: ResultadoPasso): string {
  if (r.pulado) return `– ${r.nome} — pulado: ${r.pulado}`;
  const det = r.ok ? r.notas.join(' · ') : r.falhas.join(' · ');
  return `${r.ok ? '✔' : '✘'} ${r.nome}${det ? ' — ' + det : ''}`;
}

export function resumoRoteiro(passos: readonly ResultadoPasso[], total: number, parado: boolean) {
  const ok = passos.filter(p => p.ok && !p.pulado).length;
  const pulados = passos.filter(p => p.pulado).length;
  return {
    ok, feitos: passos.length, total, parado,
    falharam: passos.filter(p => !p.ok).map(p => p.nome),
    segundos: Math.round(passos.reduce((s, p) => s + p.ms, 0) / 1000),
    ...(pulados ? { pulados } : {}),
  };
}

export const tituloDoResumo = (r: ReturnType<typeof resumoRoteiro>) =>
  `${r.ok} de ${r.total} OK${r.pulados ? `, ${r.pulados} pulado${r.pulados > 1 ? 's' : ''}` : ''}${r.parado ? ' (parado pelo controle)' : ''}`;

/** Dado de telemetria de um passo, curto (a URL de telemetria corta em 1500). */
export const telemetriaDoPasso = (i: number, r: ResultadoPasso) =>
  ({ p: i + 1, n: r.nome, ok: r.ok, f: r.falhas.slice(0, 6), d: r.notas.slice(0, 6), ms: r.ms, ...(r.pulado ? { pulado: r.pulado } : {}) });

/** "2-5" → [2, 5]; sem cartão focado, null. */
export function posCartao(k: string | null): [number, number] | null {
  if (!k) return null;
  const m = /^(\d+)-(\d+)$/.exec(k);
  return m ? [Number(m[1]), Number(m[2])] : null;
}

/** "1:02:03" ou "12:34" → segundos (relógio do OSD). */
export function segundosDe(hms: string): number {
  const t = hms.trim();
  if (!/^\d+(:\d{1,2}){0,2}$/.test(t)) return -1;
  const p = t.split(':').map(Number);
  return p.reduce((s, n) => s * 60 + n, 0);
}

export const MAO = [
  'Segurar uma seta na grade: anda com freio e para quando solta',
  'Segurar Voltar numa tela: fecha só uma',
  'Entrada com Plex pelo celular (sair da conta antes)',
];
