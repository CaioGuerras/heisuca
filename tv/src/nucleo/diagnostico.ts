/* Permissão do diagnóstico, sem DOM: cada origem é independente e falhas de leitura ficam desligadas. */
export const CHAVE_ENVIO = 'heisuca.tv.diagnostico';
export const CHAVE_FERRAMENTAS = 'heisuca.tv.ferramentas';

export function envioInicial(ler: (k: string) => string | null, canal: string): { ajuste: boolean; ferramentas: boolean } {
  const pega = (k: string) => { try { return ler(k); } catch { return null; } };
  return { ajuste: pega(CHAVE_ENVIO) === 'sim', ferramentas: canal === 'teste' || pega(CHAVE_FERRAMENTAS) === '1' };
}
