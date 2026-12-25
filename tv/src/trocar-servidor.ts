/* Coordena a troca sem encerrar nenhuma sessão. Dependências explícitas permitem testar respostas tardias. */
import type { Sessao } from '../comum/api/tipos.ts';
import type { ServidorTv } from './nucleo/servidores.ts';

export interface AcessoServidores {
  perfilVale(s: Sessao): Promise<boolean>;
  esquecerPerfil(s: Sessao): void;
  conectar(alvo: ServidorTv, sinal: AbortSignal): Promise<Sessao | null>;
  restaurar(s: Sessao): void;
}
export async function prepararTroca(alvo: ServidorTv, sinal: AbortSignal, acesso: AcessoServidores): Promise<{
  sessao: Sessao; origem: 'perfil' | 'conta';
} | null> {
  if (sinal.aborted) return null;
  if (alvo.perfil) {
    const vale = await acesso.perfilVale(alvo.perfil);
    if (sinal.aborted) return null;
    if (vale) return { sessao: alvo.perfil, origem: 'perfil' };
    acesso.esquecerPerfil(alvo.perfil);
  }
  const s = await acesso.conectar(alvo, sinal);
  if (!s) return null;
  if (sinal.aborted) { acesso.restaurar(s); return null; }
  return { sessao: s, origem: 'conta' };
}
