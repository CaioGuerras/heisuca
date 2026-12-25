// Data da compilação (dd/mm/aaaa, horário de SP), injetada pelo define do vite.config.ts. Fora do Vite fica indefinida.
declare const __HS_COMPILACAO__: string | undefined;
// true só na build do pacote da TV Samsung (vite --mode tizen)
declare const __HS_TIZEN__: boolean | undefined;
// versão do pacote da TV ("0.4.7"), passada pelo scripts/pacote-tizen; vazia nas outras builds
declare const __HS_VERSAO_TV__: string | undefined;
// true só na build do pacote da TV LG (HS_TV_ALVO=webos)
declare const __HS_WEBOS__: boolean | undefined;
