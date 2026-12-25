/* Rolagem da grade por transform, com o pivô do foco a 30 % (SINTESE 3.2 e handoff da etapa 0). Funções puras:
   recebem medidas em px da base 1920×1080 e devolvem o deslocamento (positivo = conteúdo vai para a esquerda/cima). */

export const PIVO = 0.3;

const limitar = (x: number, min: number, max: number) => (x < min ? min : x > max ? max : x);

/** Deslocamento da fileira para o cartão `coluna` ficar a `pivo` da largura visível, sem sobrar vão nas pontas. */
export function deslocX(coluna: number, passo: number, total: number, vao: number, visivel: number, pivo = PIVO): number {
  const largura = total * passo - vao;
  return limitar(coluna * passo - pivo * visivel, 0, Math.max(0, largura - visivel));
}

/** Deslocamento da coluna de fileiras para a fileira focada ficar a `pivo` da altura visível. */
export function deslocY(fileira: number, altura: number, total: number, visivel: number, pivo = PIVO): number {
  return limitar(fileira * altura - pivo * visivel, 0, Math.max(0, total * altura - visivel));
}

/** Fileiras que ficam no DOM: as visíveis com o deslocamento dado, mais `folga` de cada lado. */
export function janela(desloc: number, altura: number, total: number, visivel: number, folga = 1): [number, number] {
  const ini = Math.floor(desloc / altura) - folga;
  const fim = Math.ceil((desloc + visivel) / altura) - 1 + folga;
  return [Math.max(0, ini), Math.min(total - 1, fim)];
}

/** Colunas de uma fileira que têm <img>: as visíveis com o deslocamento dado, mais `folga`, arredondadas para blocos
    de `bloco` colunas (a janela muda a cada `bloco` cartões, não a cada tecla: menos redesenho e menos troca de img). */
export function janelaX(desloc: number, passo: number, total: number, visivel: number, folga = 2, bloco = 4): [number, number] {
  const ini = Math.floor(desloc / passo) - folga;
  const fim = Math.ceil((desloc + visivel) / passo) - 1 + folga;
  const a = Math.floor(ini / bloco) * bloco;
  const b = Math.ceil((fim + 1) / bloco) * bloco - 1;
  return [Math.max(0, a), Math.min(total - 1, b)];
}

/** Trilho da Início da Base v2 (base.js do protótipo): cabem `vis` cartões inteiros; o foco anda sozinho até a
    penúltima vaga e depois o trilho anda um cartão por tecla. No fim, para quando o último cartão encosta na direita. */
export function deslocTrilho(coluna: number, passo: number, total: number, visivel: number): number {
  const vis = Math.max(1, Math.floor(visivel / passo));
  const des = Math.max(0, Math.min(coluna - (vis - 2), total - vis));
  return des * passo;
}
