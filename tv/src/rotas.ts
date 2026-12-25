/* As rotas do app da TV. A pilha em si (regras de abrir, voltar e teto) é nucleo/rotas.ts, testada em node --test. */
import type { Canal } from './nucleo/canais.ts';
import { PilhaTelas } from './nucleo/rotas.ts';

export type Rota =
  | { tela: 'biblioteca'; chave: string }
  | { tela: 'titulo'; chave: string; nome: string; tipo: string }
  | { tela: 'player'; chave?: string; inicio?: number; aoVivo?: { canal: Canal; lista: Canal[] } } // inicio em ticks (Continuar)
  | { tela: 'canais' | 'busca' | 'perfis' | 'servidores' | 'ajustes' | 'medidas'; chave?: undefined };

/** Rota aberta + número único: a chave do Preact não muda quando a pilha corta por baixo, então a tela não remonta. */
export type Aberta = Rota & { n: number };

export function criarRotas() { return new PilhaTelas<Aberta>(['titulo'], 6); }
