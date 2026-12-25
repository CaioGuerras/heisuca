/* Token da conta Plex (plex.tv) por conta, só no localStorage do app (0.4.8). A sessão guarda o token do servidor
   (accessToken do /resources); em servidor compartilhado ele não vale no catálogo do Plex, que recusa pedido de app
   sem token (401 quando há Origin, conferido 13/12). O token da conta vai só ao plex.tv, num cabeçalho: nunca no
   endereço da imagem do Smart Hub, nunca para log nem telemetria. Sair da conta esquece. */
const CHAVE = 'heisuca.tv.plexconta';

function ler(): Record<string, string> {
  try { const d = JSON.parse(localStorage.getItem(CHAVE) || '{}'); return d && typeof d === 'object' && !Array.isArray(d) ? d : {}; }
  catch { return {}; }
}
function gravar(d: Record<string, string>) {
  try { if (Object.keys(d).length) localStorage.setItem(CHAVE, JSON.stringify(d)); else localStorage.removeItem(CHAVE); }
  catch { /* sem espaço: o catálogo usa o token do servidor */ }
}

export function guardarContaPlex(conta: string, token: string) {
  if (!conta || !token) return;
  const d = ler(); d[conta] = token; gravar(d);
}
export const tokenContaPlex = (conta: string): string => ler()[conta] || '';
export function esquecerContaPlex(conta: string) {
  const d = ler();
  if (conta in d) { delete d[conta]; gravar(d); }
}

/** IDs das contas guardadas, inclusive quando seus perfis já saíram do limite da TV. */
export function contasPlexGuardadas(): string[] {
  const d = ler();
  return Object.keys(d).filter(id => typeof d[id] === 'string' && !!d[id]);
}
