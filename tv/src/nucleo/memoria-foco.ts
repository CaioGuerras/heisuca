/* Memória do foco por tela. Tela aberta fica montada com o próprio foco (app.tsx); esta memória cobre a tela que foi
   desmontada (pilha cortada, teto de 6, troca de sessão) e volta a abrir: ela retoma onde estava. Guarda as últimas
   `teto` telas; a mais antiga sai primeiro. `limpar` (troca de perfil) abre uma geração nova: a tela montada antes
   dele que desmontar depois não grava o foco da sessão anterior por cima da memória zerada. */

export class MemoriaFoco<T> {
  private mapa = new Map<string, T>();
  private teto: number;
  /** Sobe a cada `limpar`; quem guarda informa a geração em que montou. */
  geracao = 0;

  constructor(teto = 16) {
    this.teto = teto;
  }

  get tamanho() { return this.mapa.size; }

  guardar(chave: string, valor: T, geracao = this.geracao) {
    if (geracao !== this.geracao) return;
    this.mapa.delete(chave);
    this.mapa.set(chave, valor);
    if (this.mapa.size > this.teto) this.mapa.delete(this.mapa.keys().next().value as string);
  }

  ler(chave: string): T | undefined {
    return this.mapa.get(chave);
  }

  limpar() { this.mapa.clear(); this.geracao++; }
}
