import { useState } from 'preact/hooks';
import { caixaOpaca, logoLegivel } from '../nucleo/visual.ts';

const medidas = new Map<string, boolean>();
const caixas = new Map<string, { x: number; y: number; largura: number; altura: number }>();
export function medirLogo(img: HTMLImageElement): boolean {
  const url = img.src;
  const guardada = medidas.get(url);
  if (guardada !== undefined) return guardada;
  if (medidas.size >= 64) { medidas.clear(); caixas.clear(); }
  let legivel = true;
  try {
    const canvas = document.createElement('canvas'); canvas.width = 32; canvas.height = 16;
    const ctx = canvas.getContext('2d')!;
    ctx.drawImage(img, 0, 0, 32, 16);
    legivel = logoLegivel(ctx.getImageData(0, 0, 32, 16).data);
    canvas.width = Math.min(1024, img.naturalWidth); canvas.height = Math.max(1, Math.round(canvas.width * img.naturalHeight / img.naturalWidth));
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
    const caixa = caixaOpaca(ctx.getImageData(0, 0, canvas.width, canvas.height).data, canvas.width, canvas.height);
    if (caixa) caixas.set(url, { x: caixa.x / canvas.width, y: caixa.y / canvas.height, largura: caixa.largura / canvas.width, altura: caixa.altura / canvas.height });
  } catch { /* sem medida: conserva */ }
  medidas.set(url, legivel);
  return legivel;
}
/** Compensa as margens transparentes; os limites são da tinta, não do arquivo. */
export function alinharLogo(img: HTMLImageElement, largura: number, altura: number, base = 0) {
  const c = caixas.get(img.src);
  img.style.maxWidth = 'none'; img.style.maxHeight = 'none';
  const escala = c ? Math.min(largura / (img.naturalWidth * c.largura), altura / (img.naturalHeight * c.altura))
    : Math.min(largura / img.naturalWidth, altura / img.naturalHeight);
  img.style.width = `${img.naturalWidth * escala}px`; img.style.height = `${img.naturalHeight * escala}px`;
  img.style.left = `${c ? -c.x * img.naturalWidth * escala : 0}px`;
  img.style.bottom = `${base - (c ? (1 - c.y - c.altura) * img.naturalHeight * escala : 0)}px`;
}
export function MarcaObra({ url, nome, suspenso = false }: { url: string; nome: string; suspenso?: boolean }) {
  const [pronta, setPronta] = useState('');
  const [semCors, setSemCors] = useState('');
  const [recusada, setRecusada] = useState('');
  function medir(img: HTMLImageElement) {
    if (medirLogo(img)) {
      const serie = !!img.closest('.com-episodios');
      alinharLogo(img, serie ? 460 : 500, serie ? 140 : 160); setPronta(url);
    } else setRecusada(url);
  }
  const mostrar = !!url && pronta === url && recusada !== url && !suspenso;
  return <div class="marca-obra">
    {url && !suspenso && recusada !== url && <img key={url + (semCors === url ? ':local' : ':cors')} src={url} alt="" crossOrigin={semCors === url ? undefined : 'anonymous'} style={{ opacity: mostrar ? 1 : 0 }} onLoad={e => medir(e.currentTarget)} onError={() => { if (semCors !== url) setSemCors(url); else setRecusada(url); }} />}
    <h1 class={nome.length > 26 ? 'nome-longo' : ''} style={{ visibility: mostrar ? 'hidden' : 'visible' }}>{nome}</h1>
  </div>;
}
