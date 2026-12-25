/* Pacote da LG (webOS) ou da Samsung: decidido na compilação (HS_TV_ALVO=webos no vite.config). */
declare const __HS_WEBOS__: boolean | undefined;
export const LG = typeof __HS_WEBOS__ !== 'undefined' && __HS_WEBOS__ === true;
