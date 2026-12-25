export type Prova = 'autoteste' | 'roteiro' | 'player';
export function abrirProva(prova: Prova) { window.dispatchEvent(new CustomEvent('heisuca-diagnostico', { detail: prova })); }
