/* Lógica pura da abertura (testes/abertura.test.ts): o que a sonda do servidor quer dizer e quando tentar de novo. */

export type EstadoServidor = 'ok' | 'offline' | 'erro' | 'recusado';

/** Resposta da sonda (status HTTP, ou 'rede' quando o pedido nem voltou) → estado da abertura.
    Sem rede no aparelho, qualquer falha é "sem conexão"; 401/403 = o token morreu (volta para a Entrada). */
export function estadoDaSonda(resposta: number | 'rede', online: boolean): EstadoServidor {
  if (resposta === 'rede') return 'offline';
  if (resposta === 401 || resposta === 403) return 'recusado';
  if (resposta >= 200 && resposta < 300) return 'ok';
  return online ? 'erro' : 'offline';
}

/** Espera antes da tentativa número `n` (1 = a 1ª nova tentativa): 5 s, 10 s e depois 30 s para sempre. */
export function esperaNovaTentativa(n: number): number {
  return n <= 1 ? 5000 : n === 2 ? 10000 : 30000;
}
