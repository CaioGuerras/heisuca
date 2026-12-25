/* Perfis guardados na TV: as sessões que já entraram neste aparelho (uma por usuário de cada servidor). A tela de
   Perfis mostra só as do servidor em uso, a atual primeiro. Lógica pura: quem lê e grava o localStorage é o jf.ts. */

export interface PerfilBase { servidor: string; servidorId?: string; usuarioId: string; token: string; nome: string }

export const MAX_PERFIS = 24;
export const MAX_PERFIS_SERVIDOR = 8;
/** Colunas da grade da tela de Perfis (o cartão "Outro perfil" entra no fim). */
export const COLS_PERFIS = 5;

export const mesmoServidor = (a: PerfilBase, b: PerfilBase): boolean =>
  a.servidorId && b.servidorId ? a.servidorId === b.servidorId : a.servidor === b.servidor;

export const mesmoPerfil = (a: PerfilBase, b: PerfilBase): boolean => mesmoServidor(a, b) && a.usuarioId === b.usuarioId;

/** Entrou (ou trocou): o perfil vai para o começo, sem repetir o mesmo usuário do mesmo servidor. */
export function incluirPerfil<T extends PerfilBase>(lista: readonly T[], s: T): T[] {
  return [s, ...lista.filter(x => !mesmoPerfil(x, s))].slice(0, MAX_PERFIS);
}

/** Saiu da conta ou o token morreu (401): o perfil sai da lista. */
export function tirarPerfil<T extends PerfilBase>(lista: readonly T[], s: PerfilBase): T[] {
  return lista.filter(x => !mesmoPerfil(x, s));
}

/** Os perfis do servidor em uso, com o atual primeiro (mesmo que a lista ainda não o tenha). */
export function perfisDoServidor<T extends PerfilBase>(lista: readonly T[], atual: T): T[] {
  return [atual, ...lista.filter(x => mesmoServidor(x, atual) && !mesmoPerfil(x, atual))].slice(0, MAX_PERFIS_SERVIDOR);
}

/** Foco na grade de `total` cartões com COLS_PERFIS colunas; devolve o índice novo (o mesmo quando não anda). */
export function moverPerfil(i: number, t: string, total: number): number {
  const c = i % COLS_PERFIS;
  if (t === 'esquerda') return c > 0 ? i - 1 : i;
  if (t === 'direita') return c < COLS_PERFIS - 1 && i + 1 < total ? i + 1 : i;
  if (t === 'cima') return i - COLS_PERFIS >= 0 ? i - COLS_PERFIS : i;
  if (t === 'baixo') {
    if (i + COLS_PERFIS < total) return i + COLS_PERFIS;
    // linha de baixo mais curta: vai ao último dela, se existir uma linha abaixo
    const ultimaLinha = Math.floor((total - 1) / COLS_PERFIS);
    return Math.floor(i / COLS_PERFIS) < ultimaLinha ? total - 1 : i;
  }
  return i;
}

/** Inicial do nome para o avatar sem foto. */
export const inicial = (nome: string): string => (nome.trim()[0] || '?').toUpperCase();
