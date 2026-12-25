/* Aviso de versão nova (canal Beta e Estável da TV): o app lê o latest.json do canal na VPS e compara com a própria
   versão. Sem atualizador automático (como o app de computador): só avisa e diz como instalar por cima. */

export type Canal = 'teste' | 'beta' | 'estavel';

/** arquivo fica em pacotes/tv/<pasta do canal>/<arquivo> na VPS (pastaDoCanal). */
export interface Novidade { versao: string; notas: string; arquivo: string; canal: Canal }

/** "0.4.10" > "0.4.9"; sufixo depois de "-" é ignorado. Partes que não são número valem 0. */
export function compararVersao(a: string, b: string): number {
  const pa = String(a).split('-')[0].split('.');
  const pb = String(b).split('-')[0].split('.');
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const x = parseInt(pa[i] || '0', 10) || 0;
    const y = parseInt(pb[i] || '0', 10) || 0;
    if (x !== y) return x > y ? 1 : -1;
  }
  return 0;
}

const VERSAO_OK = /^\d+(\.\d+){1,3}$/;
const ARQUIVO_OK = /^[A-Za-z0-9._-]+\.wgt$/;
const ARQUIVO_LG_OK = /^[A-Za-z0-9._-]+\.ipk$/;

/** Pasta do canal na VPS. A LG tem as próprias (lg-beta): nunca lê nem mostra pacote da Samsung. */
export const pastaDoCanal = (canal: Canal, lg = false): string => lg ? `lg-${canal}` : canal;

/** Valida o JSON do feed. Lixo, versão estranha ou arquivo fora do padrão = null (o app não avisa nada). */
export function lerFeed(dado: unknown, canal: Canal, lg = false): Novidade | null {
  if (!dado || typeof dado !== 'object') return null;
  const o = dado as Record<string, unknown>;
  const versao = typeof o.versao === 'string' ? o.versao.trim() : '';
  const arquivo = typeof o.arquivo === 'string' ? o.arquivo.trim() : '';
  if (!VERSAO_OK.test(versao) || !(lg ? ARQUIVO_LG_OK : ARQUIVO_OK).test(arquivo)) return null;
  const notas = typeof o.notas === 'string' ? o.notas.slice(0, 600) : '';
  return { versao, notas, arquivo, canal };
}

/** Feeds que cada canal lê: o Beta também enxerga o Estável (quem está no Beta nunca fica para trás). */
export function feedsDoCanal(canal: Canal): Canal[] {
  if (canal === 'beta') return ['beta', 'estavel'];
  if (canal === 'estavel') return ['estavel'];
  return [];
}

/** A mais nova entre as lidas, só se for maior que a instalada. */
export function escolherNovidade(atual: string, lidas: (Novidade | null)[]): Novidade | null {
  let melhor: Novidade | null = null;
  for (const n of lidas) if (n && (!melhor || compararVersao(n.versao, melhor.versao) > 0)) melhor = n;
  return melhor && compararVersao(melhor.versao, atual) > 0 ? melhor : null;
}
