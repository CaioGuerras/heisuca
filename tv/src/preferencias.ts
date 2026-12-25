/* Lado DOM dos Ajustes: lê e grava no localStorage, aplica o tema no <html> e guarda o histórico de reprodução. */
import { CHAVES, lerPreferencias, type Preferencias, type TemaTv } from './nucleo/ajustes.ts';
import { modoTeste } from './modo-teste.ts';
import { incluirNoHistorico, validarHistorico, type Reproducao } from './nucleo/historico.ts';

import { enviar, permitirEnvio } from './medidas.ts';

const CHAVE_HISTORICO = 'heisuca.tv.historico';

function ler(k: string): string | null { try { return localStorage.getItem(k); } catch { return null; } }
function gravar(k: string, v: string) { try { localStorage.setItem(k, v); } catch { /* storage cheio: segue só nesta abertura */ } }

let atuais: Preferencias = lerPreferencias(ler);
const ouvintes = new Set<() => void>();
export function ouvirPreferencias(fn: () => void) { ouvintes.add(fn); return () => { ouvintes.delete(fn); }; }
export const preferencias = (): Preferencias => atuais;

export function aplicarTema(t: TemaTv) {
  document.documentElement.setAttribute('data-tema', t);
}

export function mudarPreferencia<K extends keyof Preferencias>(k: K, v: Preferencias[K]) {
  atuais = { ...atuais, [k]: v };
  gravar(CHAVES[k], String(v));
  if (k === 'envio') {
    if (v === 'sim') permitirEnvio('ajuste', true);
    enviar('diagnostico', { ligado: v === 'sim' });
    if (v !== 'sim') permitirEnvio('ajuste', false);
  }
  if (k === 'tema') aplicarTema(v as TemaTv);
  ouvintes.forEach(fn => fn());
}

export function historico(): Reproducao[] {
  try { return validarHistorico(JSON.parse(ler(CHAVE_HISTORICO) || '[]')); } catch { return []; }
}
export function guardarReproducao(r: Reproducao) {
  if (modoTeste.ativo) return; // o Teste completo não entra nas Últimas reproduções
  gravar(CHAVE_HISTORICO, JSON.stringify(incluirNoHistorico(historico(), r)));
}
