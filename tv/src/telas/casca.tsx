/* Ganchos comuns das telas da pilha e a casca das que ainda não existem (Ajustes). Cada tela aberta empilha o próprio fechar na
   pilha do Voltar ao montar; oculta (outra tela por cima), ela não ouve teclas, mas continua montada com o foco. */
import { useEffect, useRef } from 'preact/hooks';
import type { Tecla } from '../nucleo/teclas.ts';
import { ouvir, pilhaVoltar } from '../teclado.ts';
import { MemoriaFoco } from '../nucleo/memoria-foco.ts';

export interface PropsTela { oculto: boolean; aoFechar(): void }

/** Foco das telas desmontadas, por chave (tela ou tela:id). Sair da conta limpa. */
export const memoriaFoco = new MemoriaFoco<unknown>();

/** Estado de foco da tela: retoma o guardado (se `valido` aceitar) e guarda ao desmontar. */
export function useFocoLembrado<T>(chave: string, criar: () => T, valido: (v: T) => boolean = () => true) {
  const ref = useRef<T | null>(null);
  const geracao = useRef(memoriaFoco.geracao);
  if (ref.current === null) {
    const v = memoriaFoco.ler(chave) as T | undefined;
    ref.current = v !== undefined && valido(v) ? v : criar();
  }
  useEffect(() => () => memoriaFoco.guardar(chave, ref.current, geracao.current), [chave]);
  return ref as { current: T };
}

/** Liga a tela ao Voltar (uma vez) e às teclas (só enquanto está por cima). */
export function useTela({ oculto, aoFechar }: PropsTela, aoTecla: (t: Tecla) => void) {
  const fechar = useRef(aoFechar);
  fechar.current = aoFechar;
  const tecla = useRef(aoTecla);
  tecla.current = aoTecla;
  useEffect(() => pilhaVoltar.empilhar(() => fechar.current()), []);
  useEffect(() => (oculto ? undefined : ouvir(t => tecla.current(t))), [oculto]);
}
