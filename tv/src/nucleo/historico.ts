/* Histórico de reprodução (etapa 4, diagnóstico): um resumo por vídeo aberto, guardado na TV (as 10 últimas) e enviado
   à telemetria sem o título (o nome do que se assiste não sai da TV). Sem DOM. */

export interface Reproducao {
  quando: number;        // Date.now() ao fechar
  titulo: string;        // só local
  tipo: string;          // Episode, Movie…
  como: string;          // direto ou HLS e o motivo
  video: string;         // codec · resolução · faixa dinâmica
  audio: string;         // codec · canais · língua
  legenda: string;       // ASS, texto, gravada ou nenhuma
  abriuMs: number;       // do pedido até o vídeo tocar (1ª abertura; -1 = não abriu)
  assistiuS: number;     // segundos de vídeo tocados (aproximado)
  saltos: number;
  trocasAudio: number;
  reaberturas: number;
  quadros: number;       // JASSUB
  pulados: number;
  erro: string;          // último erro ('' = nenhum)
}

export const MAX_HISTORICO = 10;

/** Novo primeiro, no máximo `max`. Lista guardada estragada vira vazia. */
export function incluirNoHistorico(lista: unknown, r: Reproducao, max = MAX_HISTORICO): Reproducao[] {
  return [r, ...validarHistorico(lista)].slice(0, max);
}

/** Só os itens com cara de Reproducao (o guardado pode vir de outra versão ou estragado). */
export function validarHistorico(lista: unknown): Reproducao[] {
  if (!Array.isArray(lista)) return [];
  const out: Reproducao[] = [];
  for (const x of lista) {
    const r = normalizar(x);
    if (r) out.push(r);
    if (out.length >= MAX_HISTORICO) break;
  }
  return out;
}

const TEXTOS = ['titulo', 'tipo', 'como', 'video', 'audio', 'legenda', 'erro'] as const;
const NUMEROS = ['abriuMs', 'assistiuS', 'saltos', 'trocasAudio', 'reaberturas', 'quadros', 'pulados'] as const;

/** Campo de tipo errado vira o vazio do tipo; sem `quando` numérico o item sai. */
function normalizar(x: unknown): Reproducao | null {
  if (!x || typeof x !== 'object') return null;
  const o = x as Record<string, unknown>;
  if (typeof o.quando !== 'number' || !isFinite(o.quando)) return null;
  const r = { quando: o.quando } as Reproducao;
  for (const k of TEXTOS) r[k] = typeof o[k] === 'string' ? (o[k] as string) : '';
  for (const k of NUMEROS) { const v = o[k]; r[k] = typeof v === 'number' && isFinite(v) ? v : k === 'abriuMs' ? -1 : 0; }
  return r;
}

/** O que vai para a telemetria: tudo menos o título. */
export function paraTelemetria(r: Reproducao): Omit<Reproducao, 'titulo'> {
  const { titulo: _t, ...resto } = r;
  return resto;
}

const seg = (ms: number) => (ms < 0 ? '—' : (ms / 1000).toFixed(1).replace('.', ',') + ' s');
const dur = (s: number) => (s >= 60 ? Math.round(s / 60) + ' min' : Math.round(s) + ' s');

/** Duas linhas para a tela de Ajustes: o que foi e como foi. */
export function linhasDoHistorico(r: Reproducao, agora = Date.now()): [string, string] {
  const min = Math.max(0, Math.round((agora - r.quando) / 60000));
  const quando = min < 1 ? 'agora' : min < 60 ? `há ${min} min` : min < 1440 ? `há ${Math.round(min / 60)} h` : `há ${Math.round(min / 1440)} d`;
  const partes = [`abriu em ${seg(r.abriuMs)}`, `viu ${dur(r.assistiuS)}`];
  if (r.saltos) partes.push(`${r.saltos} salto${r.saltos > 1 ? 's' : ''}`);
  if (r.trocasAudio) partes.push(`${r.trocasAudio} troca${r.trocasAudio > 1 ? 's' : ''} de áudio`);
  if (r.reaberturas) partes.push(`reabriu ${r.reaberturas}×`);
  if (r.quadros) partes.push(`JASSUB ${r.pulados}/${r.quadros} pulados`);
  if (r.erro) partes.push('erro: ' + r.erro.slice(0, 60));
  return [`${r.titulo || '?'} · ${quando}`, `${r.como} · ${r.video} · ${partes.join(' · ')}`];
}
