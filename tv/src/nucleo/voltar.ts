/* Pilha única do Voltar (SINTESE 3.2): quem abre algo (painel, OSD, popup, tela) empilha como fechar; a tecla Voltar
   sempre desempilha o de cima. Pilha vazia = Início, e aí quem decide é o app (popup de saída). */

export class PilhaVoltar {
  private itens: Array<() => void> = [];

  /** Empilha e devolve a função que tira da pilha (para quando a coisa fecha por outro caminho). */
  empilhar(fechar: () => void): () => void {
    this.itens.push(fechar);
    return () => { const i = this.itens.lastIndexOf(fechar); if (i >= 0) this.itens.splice(i, 1); };
  }

  /** Fecha o de cima. Devolve false com a pilha vazia. */
  voltar(): boolean {
    const f = this.itens.pop();
    if (!f) return false;
    f();
    return true;
  }

  get tamanho(): number { return this.itens.length; }
}
