/* Modo teste: ligado só enquanto o "Teste completo" (roteiro.ts) roda. Com ele ligado o player não avisa o servidor
   (Jellyfin ou Plex) do progresso nem do fim, e a reprodução não entra nas "Últimas reproduções": o roteiro toca
   vídeos de verdade na TV do Caio sem mexer no "Continuar assistindo" nem no visto dele. */
export const modoTeste = { ativo: false };
