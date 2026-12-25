/* Resumo rápido de bytes para reconhecer a mesma fonte entre legendas (não é segurança: só identidade de conteúdo).
   Dois hashes de 32 bits (FNV-1a e djb2) mais o tamanho: colisão acidental fica improvável o bastante para fontes. */
export function resumoBytes(b: Uint8Array): string {
  let f = 0x811c9dc5, d = 5381;
  for (let i = 0; i < b.length; i++) {
    const x = b[i];
    f = Math.imul(f ^ x, 0x01000193);
    d = (Math.imul(d, 33) + x) | 0;
  }
  return `${b.length}-${(f >>> 0).toString(16)}-${(d >>> 0).toString(16)}`;
}
