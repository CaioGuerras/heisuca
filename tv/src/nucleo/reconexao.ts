/* Queda da conexão no meio do vídeo: o app volta sozinho, no mesmo ponto, antes de mostrar a tela de erro (26/12, TV do
   dono: 38 s sem internet já davam "Não foi possível reproduzir"). O servidor aceita um número limitado de conexões de
   vídeo por endereço e responde 429 acima disso, por isso a espera cresce em vez de insistir. */

/** Segundos de espera antes de cada tentativa. */
export const ESPERAS: readonly number[] = [2, 5, 10, 20, 30];
/** Espera mínima quando o servidor pede calma (429). */
export const ESPERA_429 = 30;
/** Tocando este tempo sem cair, a próxima queda recomeça a contagem. */
export const ESTAVEL_S = 30;
/** Sem rede, um pedido pode ficar pendurado para sempre: numa tentativa ele tem prazo. */
export const PRAZO_PEDIDO_MS = 12_000;
export const PRAZO_ABRIR_MS = 30_000;
/** Vídeo parado este tempo sem aviso nenhum vale como queda. Maior que o prazo de abrir: um não atropela o outro. */
export const TRAVADO_S = 45;

export class PrazoEstourado extends Error { constructor() { super('prazo da reconexão'); } }

/** Código HTTP do erro: na propriedade `status` ou no fim da mensagem ("/Items/1: 503"). 0 = não há. */
export function codigoHttp(e: unknown): number {
  const s = e && typeof e === 'object' ? (e as { status?: unknown }).status : undefined;
  if (typeof s === 'number') return s;
  const m = /: (\d{3})$/.exec(e instanceof Error ? e.message : String(e));
  return m ? Number(m[1]) : 0;
}

/** O aparelho disse que o arquivo não serve: insistir não muda nada. O SRC_NOT_SUPPORTED da LG fica de fora de propósito:
 *  o navegador usa o mesmo código quando o servidor não responde. */
const ARQUIVO_RUIM = /PLAYER_ERROR_(NOT_SUPPORTED|NO_SUCH_FILE|INVALID_URI)|^DECODE\b/;
export const erroDoArquivo = (e: unknown) => ARQUIVO_RUIM.test(e instanceof Error ? e.message.replace(/^prepareAsync: /, '') : String(e));

/** O pedido ao servidor falhou por causa da rede (ou de um servidor ocupado), e vale tentar de novo? */
export function pedidoPassageiro(e: unknown): boolean {
  const http = codigoHttp(e);
  if (http) return http === 408 || http === 429 || http >= 500;
  const nome = e && typeof e === 'object' ? (e as { name?: string }).name : '';
  return e instanceof PrazoEstourado || nome === 'TypeError' || nome === 'AbortError' || nome === 'TimeoutError';
}

/** Último ponto visto na tela (s), para onde a reconexão volta. Ao abrir no meio do vídeo o relógio passa pelo zero antes
 *  de chegar ao ponto pedido, e depois da queda o player pode responder 0: nenhum dos dois vale como ponto de volta. */
export class Ponto {
  private s = 0;
  private chegou = false;
  private lido = -1;
  private firme = 0;
  get segundos() { return this.s; }
  abriu(desde: number) { this.ir(desde, desde <= 1); }
  /** Salto confirmado pelo player: vale o destino, mesmo que o relógio ainda mostre o ponto antigo. */
  saltou(destino: number) { this.ir(destino, false); }
  private ir(s: number, chegou: boolean) { this.s = s; this.chegou = chegou; this.lido = -1; this.firme = 0; }
  viu(tempo: number) {
    if (tempo <= 0) return;
    if (this.chegou ? tempo < this.s - 5 : Math.abs(tempo - this.s) > 15) {
      // longe do esperado: só vale se o vídeo andar de verdade por ali (a TV não obedeceu ao ponto pedido)
      const d = tempo - this.lido;
      this.firme = this.lido >= 0 && d >= 0 && d <= 2 ? this.firme + d : 0;
      this.lido = tempo;
      if (this.firme < 10) return;
    }
    this.ir(tempo, true);
  }
}

/** Conta as tentativas de uma queda. */
export class Reconexao {
  private feitas = 0;
  private bom = 0;
  /** O vídeo já andou desde a última abertura pedida pela pessoa: sem isso, o erro é de abertura e não de queda. */
  private andou = false;
  get tentativa() { return this.feitas; }
  get cabe() { return this.andou || this.feitas > 0; }
  /** Espera (s) da próxima tentativa; -1 quando acabaram. */
  proxima(e?: unknown): number {
    this.bom = 0;
    if (this.feitas >= ESPERAS.length) return -1;
    const s = ESPERAS[this.feitas++];
    return codigoHttp(e) === 429 ? Math.max(s, ESPERA_429) : s;
  }
  /** Mais `s` segundos de vídeo andando. */
  tocou(s: number) {
    this.andou = true;
    if (!this.feitas) return;
    this.bom += s;
    if (this.bom >= ESTAVEL_S) { this.feitas = 0; this.bom = 0; }
  }
  /** Abertura nova pedida pela pessoa (tentar de novo, outra versão, outro canal). */
  zerar() { this.feitas = 0; this.bom = 0; this.andou = false; }
}

/** `pedido` com prazo. O que chegar depois vai para `atrasado` (ex.: encerrar a sessão que o servidor abriu). */
export function comPrazo<T>(pedido: Promise<T>, ms: number, atrasado?: (v: T) => void): Promise<T> {
  return new Promise((ok, erro) => {
    let passou = false;
    const relogio = setTimeout(() => { passou = true; erro(new PrazoEstourado()); }, ms);
    pedido.then(v => {
      clearTimeout(relogio);
      if (!passou) ok(v); else if (atrasado) atrasado(v);
    }, e => { clearTimeout(relogio); if (!passou) erro(e); });
  });
}

/** Espera o pedido só enquanto ele interessa: um download morto na queda não pode segurar a fila do próximo. */
export function enquantoValer<T>(pedido: Promise<T>, vale: () => boolean, ms = 250): Promise<T> {
  return new Promise((ok, falhou) => {
    const relogio = setInterval(() => { if (!vale()) { clearInterval(relogio); falhou(new PrazoEstourado()); } }, ms);
    pedido.then(v => { clearInterval(relogio); ok(v); }, e => { clearInterval(relogio); falhou(e); });
  });
}
