/* Entrada com Plex na TV (0.4.2). O site pede um PIN forte e abre app.plex.tv no mesmo navegador; na TV não há como
   abrir esse link, então o PIN é o fraco (4 letras) e a pessoa digita em plex.tv/link no celular ou no computador.
   O resto (esperar a autorização, conta, servidores, escolher a conexão HTTPS e gravar a sessão) é o fluxo do site. */
import type { Sessao } from '@site/api/tipos.ts';
import { ErroPlex, PinVencido, conta, esperarPin, respostaPlex, servidores, urlPlex, type PinPlex } from '@site/api/plex-tv.ts';
import { cancelada, conectarPlex, ErroEntradaPlex, passoSeguinte, type Autorizacao, type RecursoPlex } from '@site/api/servidor.ts';

export { cancelada, ErroEntradaPlex, type RecursoPlex };
export const LINK_PLEX = 'plex.tv/link';
/** O token da conta fica só em memória até a entrada terminar: quem grava é a tela, ao entrar de fato. */
export type AutorizacaoTv = Autorizacao & { tokenConta: string };

function abortou(sinal: AbortSignal) { if (sinal.aborted) throw new DOMException('Entrada cancelada.', 'AbortError'); }

function traduzir(e: unknown): unknown {
  if (cancelada(e) || e instanceof ErroEntradaPlex) return e;
  if (e instanceof PinVencido) return new ErroEntradaPlex('vencido', 'O código venceu antes da autorização. Escolha Entrar com Plex de novo.');
  if (e instanceof ErroPlex) return new ErroEntradaPlex('recusou', `O Plex recusou o pedido (${e.status}). Tente de novo daqui a pouco.`);
  return new ErroEntradaPlex('rede', 'Sem resposta do Plex. Confira a internet da TV e tente de novo.');
}

/** PIN fraco → mostra o código → espera a autorização → conta e servidores. */
export async function autorizarPlexTv(sinal: AbortSignal, aoPin: (codigo: string) => void): Promise<AutorizacaoTv> {
  try {
    abortou(sinal);
    const pin = await (await respostaPlex(urlPlex('https://plex.tv', '/api/v2/pins', undefined, { strong: false }), 'POST', sinal)).json() as PinPlex;
    abortou(sinal);
    aoPin(pin.code);
    const token = await esperarPin(pin, sinal);
    abortou(sinal);
    const [c, l] = await Promise.all([conta(token), servidores(token)]);
    abortou(sinal);
    return { conta: c, servidores: l, tokenConta: token };
  } catch (e) { throw traduzir(e); }
}

/** Um servidor: conecta direto; vários: devolve a lista para a tela escolher. */
export const proximoPassoPlex = passoSeguinte;

/** Conecta e grava a sessão. A mensagem de "sem HTTPS" do site fala do navegador; na TV é o acesso remoto do Plex. */
export async function conectarPlexTv(r: RecursoPlex, a: Autorizacao & { tokenConta?: string }, sinal: AbortSignal): Promise<Sessao> {
  try { return await conectarPlex(r, a.conta, sinal); }
  catch (e) {
    if (e instanceof ErroEntradaPlex && e.motivo === 'sem-https')
      throw new ErroEntradaPlex('sem-https', `Não deu para alcançar “${r.name}” por HTTPS. Confira se o servidor está ligado e com o acesso remoto ativo no Plex.`);
    throw traduzir(e);
  }
}
