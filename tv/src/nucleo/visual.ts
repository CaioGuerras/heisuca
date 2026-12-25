/** Zonas imóveis; só o conteúdo da janela muda. */
export const GEOMETRIA = { inicioAlto: 56, inicioAcoes: 490, inicioFilas: 626, episodioY: 676, episodioPasso: 400, plano2Filme: 912, plano2Serie: 938 } as const;
export const planoTitulo = (zona: string): 1 | 2 => zona === 'elenco' || zona === 'similares' ? 2 : 1;
export function previaTitulo<T>(zona: string, alvo: T | null, episodios: T[], indice: number): T | null {
  return zona === 'episodios' ? episodios[indice] || alvo : alvo;
}
/** Transparência não conta como preto. Falha de canvas conserva a logo. */
export function logoLegivel(pixels: ArrayLike<number>): boolean {
  const linear = (n: number) => { const s = n / 255; return s <= .04045 ? s / 12.92 : ((s + .055) / 1.055) ** 2.4; };
  let luz = 0, peso = 0;
  for (let i = 0; i < pixels.length; i += 4) {
    const alfa = pixels[i + 3] / 255;
    luz += (linear(pixels[i]) * .2126 + linear(pixels[i + 1]) * .7152 + linear(pixels[i + 2]) * .0722) * alfa;
    peso += alfa;
  }
  return !peso || (luz / peso + .05) / (.0045 + .05) >= 4.5;
}

/** Caixa da tinta; pixels quase transparentes não deslocam a marca. */
export function caixaOpaca(p: ArrayLike<number>, largura: number, altura: number) {
  let x0 = largura, y0 = altura, x1 = -1, y1 = -1;
  for (let y = 0; y < altura; y++) for (let x = 0; x < largura; x++) {
    if (p[(y * largura + x) * 4 + 3] < 16) continue;
    x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y);
  }
  return x1 < 0 ? null : { x: x0, y: y0, largura: x1 - x0 + 1, altura: y1 - y0 + 1 };
}
