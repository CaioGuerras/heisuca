/* Teclas do controle Samsung e do teclado da bancada, num só nome. Voltar é sempre 10009 na TV (Esc/Backspace na
   bancada). As de mídia e as coloridas só chegam ao app depois de registerKey (registrarTeclas). */

export type Tecla = 'cima' | 'baixo' | 'esquerda' | 'direita' | 'ok' | 'voltar'
  | 'canalMais' | 'canalMenos' | 'tocar' | 'pausar' | 'tocarPausar' | 'parar' | 'avancar' | 'recuar'
  | 'vermelha' | 'verde' | 'amarela' | 'azul' | 'imeFeito' | 'imeCancelar';

const CODIGOS: Record<number, Tecla> = {
  37: 'esquerda', 38: 'cima', 39: 'direita', 40: 'baixo', 13: 'ok',
  10009: 'voltar', 461: 'voltar', 27: 'voltar', 8: 'voltar',
  427: 'canalMais', 428: 'canalMenos', 33: 'canalMais', 34: 'canalMenos', // 461, 33 e 34: controle da LG
  415: 'tocar', 19: 'pausar', 10252: 'tocarPausar', 413: 'parar', 417: 'avancar', 412: 'recuar',
  403: 'vermelha', 404: 'verde', 405: 'amarela', 406: 'azul',
  65376: 'imeFeito', 65385: 'imeCancelar',
};
// bancada: teclado do PC imita as coloridas (F1–F4) e Espaço = tocar/pausar
const NOMES: Record<string, Tecla> = { F1: 'vermelha', F2: 'verde', F3: 'amarela', F4: 'azul', ' ': 'tocarPausar',
  ChannelUp: 'canalMais', ChannelDown: 'canalMenos', MediaPlay: 'tocar', MediaPlayPause: 'tocarPausar' };

export function teclaDe(e: { keyCode?: number; key?: string }): Tecla | null {
  return CODIGOS[e.keyCode ?? -1] || (e.key ? NOMES[e.key] : undefined) || null;
}

// nomes do tizen.tvinputdevice para as teclas acima que não vêm sem registro
export const REGISTRAR = ['MediaPlay', 'MediaPause', 'MediaPlayPause', 'MediaStop', 'MediaFastForward', 'MediaRewind',
  'ChannelUp', 'ChannelDown', 'ColorF0Red', 'ColorF1Green', 'ColorF2Yellow', 'ColorF3Blue'];

type Tizen = { tvinputdevice?: { registerKey(n: string): void } };
export function registrarTeclas(): number {
  const t = (window as unknown as { tizen?: Tizen }).tizen;
  if (!t || !t.tvinputdevice) return 0;
  let n = 0;
  for (const nome of REGISTRAR) { try { t.tvinputdevice.registerKey(nome); n++; } catch { /* tecla que o modelo não tem */ } }
  return n;
}
