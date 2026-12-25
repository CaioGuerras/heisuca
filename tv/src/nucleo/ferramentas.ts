/* Ferramentas de teste (Teste completo, Autoteste da grade, Player de prova, Contador de fps). No Estável ficam
   escondidas: quem testa liga e desliga nesta TV apertando → 7 vezes seguidas com o Sobre aberto (Ajustes › Sobre).
   Fica gravado no aparelho, não na conta (o Caio testa com contas de outras pessoas). Puro: os testes rodam no node. */
export const TOQUES = 7;
export const INTERVALO_MS = 1500;   // pausa maior que isso entre dois toques recomeça a contagem

/** solto: a tecla subiu desde o último toque. Segurar → repete a seta (nucleo/repeticao.ts) e não pode contar. */
export interface Sequencia { n: number; ultimo: number; solto: boolean }

export const novaSequencia = (): Sequencia => ({ n: 0, ultimo: -Infinity, solto: true });

/** keyup de qualquer tecla: o próximo → é um toque novo. */
export function soltar(s: Sequencia) { s.solto = true; }

/** Conta um toque de →. Devolve true no 7º seguido e zera a contagem; repetição de tecla segurada não conta. */
export function contarToque(s: Sequencia, agora: number): boolean {
  if (!s.solto) return false;
  s.solto = false;
  s.n = agora - s.ultimo <= INTERVALO_MS ? s.n + 1 : 1;
  s.ultimo = agora;
  if (s.n < TOQUES) return false;
  s.n = 0;
  return true;
}

/** Linhas do Diagnóstico: o histórico e as Medidas sempre; as ferramentas só quando ligadas. */
export const BASICAS = ['historico', 'medidas'] as const;
export const EXTRAS = ['roteiro', 'autoteste', 'player', 'fps'] as const;
