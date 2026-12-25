/* Pilha de telas da TV (etapa 1). O Início é a base e não entra na pilha: pilha vazia = Início. Telas abertas ficam
   montadas por baixo (ocultas) para o foco de cada uma sobreviver à volta. Regras:
   - tela "única" (Busca, Perfis, Ajustes, Medidas, Player) que já está na pilha não duplica: a pilha volta até ela;
   - Título pode empilhar (título → semelhante → título), mas a pilha tem teto; passou dele, sai a mais funda.
   Sem DOM e sem Preact: roda em node --test. */

export interface RotaBase { tela: string; chave?: string }

export class PilhaTelas<R extends RotaBase> {
  private itens: R[] = [];
  private readonly empilhaveis: readonly string[];
  private readonly teto: number;

  constructor(empilhaveis: readonly string[] = ['titulo'], teto = 6) {
    this.empilhaveis = empilhaveis;
    this.teto = teto;
  }

  get lista(): readonly R[] { return this.itens; }
  get topo(): R | undefined { return this.itens[this.itens.length - 1]; }
  get tamanho(): number { return this.itens.length; }

  /** Abre a rota. Devolve true quando a pilha mudou. */
  abrir(r: R): boolean {
    const t = this.topo;
    if (t && t.tela === r.tela && t.chave === r.chave) return false;
    if (this.empilhaveis.indexOf(r.tela) < 0) {
      const i = this.itens.findIndex(x => x.tela === r.tela);
      if (i >= 0) { this.itens = this.itens.slice(0, i).concat(r); return true; }
    }
    const nova = this.itens.concat(r);
    if (nova.length > this.teto) {
      // a mais funda que pode sair, nunca a que acabou de abrir
      const i = nova.findIndex((x, j) => j < nova.length - 1 && this.empilhaveis.includes(x.tela));
      nova.splice(i < 0 ? 0 : i, 1);
    }
    this.itens = nova;
    return true;
  }

  /** Fecha a de cima. Devolve false com a pilha vazia (já está no Início). */
  fechar(): boolean {
    if (!this.itens.length) return false;
    this.itens = this.itens.slice(0, -1);
    return true;
  }

  /** Volta ao Início (sair da conta, sessão expirada). */
  limpar(): void { this.itens = []; }
}
