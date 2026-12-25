/* Liga e desliga as ferramentas de teste nesta TV (regra em nucleo/ferramentas.ts). No canal teste estão sempre
   ligadas; no Estável começam desligadas e só a sequência secreta do Sobre liga. */
import { enviar, permitirEnvio } from './medidas.ts';

import { CHAVE_FERRAMENTAS as CHAVE } from './nucleo/diagnostico.ts';

function lerGuardado(): boolean { try { return localStorage.getItem(CHAVE) === '1'; } catch { return false; } }

/** Fora do canal teste (Estável, e o Beta se um dia voltar) as ferramentas ficam escondidas até a sequência. */
export const FERRAMENTAS_ESCONDIDAS = __HS_TV_CANAL__ !== 'teste';

export const ferramentas = { ligadas: !FERRAMENTAS_ESCONDIDAS || lerGuardado() };

export function alternarFerramentas(): boolean {
  ferramentas.ligadas = !ferramentas.ligadas;
  try {
    if (ferramentas.ligadas) localStorage.setItem(CHAVE, '1');
    else localStorage.removeItem(CHAVE);
  } catch { /* sem storage: vale só nesta abertura */ }
  if (ferramentas.ligadas) permitirEnvio('ferramentas', true);
  enviar('ferramentas', { ligadas: ferramentas.ligadas });
  if (!ferramentas.ligadas) permitirEnvio('ferramentas', false);
  return ferramentas.ligadas;
}
