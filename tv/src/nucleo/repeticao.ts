/* Tecla segurada com repetição controlada. O controle repete a tecla a cada ~50 ms; sem freio, a grade corre mais
   rápido do que desenha e continua andando depois que o dedo sai (eventos velhos na fila). Regras:
   - só as setas repetem, no máximo uma a cada `passo` ms;
   - OK, Voltar, mídia e coloridas seguradas valem uma vez (Voltar segurado não esvazia a pilha de telas);
   - repetição que esperou mais que `atrasoMax` na fila é descartada.
   "Segurando" = o evento diz repeat, ou o mesmo código veio de novo sem keyup há menos de `janelaPresa` ms (há
   modelos que não marcam repeat). Sem alocação por tecla. */
import type { Tecla } from './teclas.ts';

export const PASSO_REPETICAO_MS = 110;
export const ATRASO_MAX_MS = 250;
export const JANELA_PRESA_MS = 250;

const repete = (t: Tecla) => t === 'cima' || t === 'baixo' || t === 'esquerda' || t === 'direita';

export class Repetidor {
  private passo: number;
  private atrasoMax: number;
  private janelaPresa: number;
  private presa = -1; // código abaixado sem keyup
  private horaPresa = -Infinity;
  private ultimaAceita = -Infinity;

  constructor(passo = PASSO_REPETICAO_MS, atrasoMax = ATRASO_MAX_MS, janelaPresa = JANELA_PRESA_MS) {
    this.passo = passo;
    this.atrasoMax = atrasoMax;
    this.janelaPresa = janelaPresa;
  }

  /** keydown: devolve true quando a tecla deve chegar ao app. `hora` é a do evento; `agora`, a do relógio. */
  baixar(codigo: number, t: Tecla, hora: number, agora: number, repeat = false): boolean {
    const segurando = repeat || (codigo === this.presa && hora - this.horaPresa < this.janelaPresa);
    this.presa = codigo;
    this.horaPresa = hora;
    if (!segurando) { this.ultimaAceita = hora; return true; }
    if (!repete(t)) return false;
    if (agora - hora > this.atrasoMax) return false;
    if (hora - this.ultimaAceita < this.passo) return false;
    this.ultimaAceita = hora;
    return true;
  }

  /** keyup (ou a janela perdeu o foco): a próxima vez dessa tecla é um toque novo. */
  soltar(codigo?: number) {
    if (codigo === undefined || codigo === this.presa) { this.presa = -1; this.horaPresa = -Infinity; }
  }
}
