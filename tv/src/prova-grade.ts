/* Prova da grade no QN85 (pacote scripts/pacote-tv-prova-grade, HS_PROVA_GRADE=1). No Início, o app roda sozinho o
   autoteste da grade uma vez por caso, cada caso desligando uma parte da Base v2, e manda o resumo de cada um para a
   telemetria com m=grade.<caso>. No pacote normal __HS_PROVA_GRADE__ é false e o minificador tira tudo isto.
   A bancada sem GPU dá o fps ao contrário nas camadas: só a TV decide (memória bancada-sem-gpu-engana-fps-tv). */

export const PROVA_GRADE: boolean = __HS_PROVA_GRADE__;

export interface Caso { id: string; css: string; descricao: string }

const SEM_FUNDO = '.inicio .heroi{background:none}.inicio .fundo-comum > img{display:none}';
const SEM_VEU_DESTAQUE = '.inicio .fundo-comum > div{display:none}';
const SEM_VEU_MENU = '.inicio::after{display:none}.inicio .menu{will-change:auto}';
const SEM_SOMBRA = '.inicio .som{display:none}';
const SEM_VEU_CARTAO = '.inicio .img::after{display:none}';
const SEM_LOGO_CARTAO = '.inicio .cartao img.lg{display:none}';
const SEM_INFO = '.inicio .info{display:none}';

/** Ordem fixa. O aquecimento enche o cache de imagens; a base roda no começo e no fim para ver a deriva. */
export const CASOS: Caso[] = [
  { id: 'aquecimento', css: '', descricao: 'igual à base, só para encher o cache (não conta)' },
  { id: 'base', css: '', descricao: 'como na 0.10.0' },
  { id: 'sem-fundo', css: SEM_FUNDO, descricao: 'sem a imagem de fundo do destaque (nem o brilho)' },
  { id: 'sem-veu-destaque', css: SEM_VEU_DESTAQUE, descricao: 'sem o véu em degradê do destaque' },
  { id: 'sem-veu-menu', css: SEM_VEU_MENU, descricao: 'sem o véu do menu e sem o menu em camada' },
  { id: 'sem-sombra', css: SEM_SOMBRA, descricao: 'sem a sombra PNG do cartão em foco' },
  { id: 'sem-veu-cartao', css: SEM_VEU_CARTAO, descricao: 'sem o degradê por cima de cada cartão' },
  { id: 'sem-logo-cartao', css: SEM_LOGO_CARTAO, descricao: 'sem o logo por cima do cartão' },
  { id: 'cartoes-camada', css: '.inicio .cartao{will-change:transform}', descricao: 'cada cartão em camada própria' },
  { id: 'cartoes-sem-animacao', css: '.inicio .cartao{transition:none}', descricao: 'escala do foco sem animação (sem camada)' },
  { id: 'filas-2d', css: '', descricao: 'filas posicionadas por top, sem translate3d (sem camada por fila)' },
  { id: 'minimo', css: SEM_FUNDO + SEM_VEU_DESTAQUE + SEM_VEU_MENU + SEM_SOMBRA + SEM_VEU_CARTAO + SEM_LOGO_CARTAO + SEM_INFO,
    descricao: 'só as filas de cartões (o mais perto da 0.5.1 nesta grade)' },
  { id: 'base-fim', css: '', descricao: 'a base de novo, no fim' },
];

/** Caso em curso (o Início lê para as filas sem translate3d). */
export const provaAtual = { caso: '' };

let estilo: HTMLStyleElement | null = null;
/** Liga o CSS do caso (um <style> só, trocado a cada caso). */
export function aplicarCaso(c: Caso | null) {
  provaAtual.caso = c ? c.id : '';
  if (!estilo) { estilo = document.createElement('style'); document.head.appendChild(estilo); }
  estilo.textContent = c ? c.css : '';
}
