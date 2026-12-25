/* QR local, byte mode, versão 5-L (37×37, um bloco RS: 108 dados + 26 correção).
   Só URLs públicas ASCII, até 106 bytes. Sem serviço remoto, segredo ou dependência no pacote. */
export function matrizQr(texto: string): boolean[][] | null {
  if (!texto || texto.length > 106 || /[^\x20-\x7e]/.test(texto)) return null;
  const bits: number[] = [];
  const escrever = (valor: number, n: number) => { for (let k = n - 1; k >= 0; k--) bits.push((valor >>> k) & 1); };
  escrever(4, 4); escrever(texto.length, 8);
  for (const c of texto) escrever(c.charCodeAt(0), 8);
  escrever(0, Math.min(4, 864 - bits.length));
  while (bits.length % 8) bits.push(0);
  const dados: number[] = [];
  for (let i = 0; i < bits.length; i += 8) dados.push(bits.slice(i, i + 8).reduce((a, b) => a * 2 + b, 0));
  for (let pad = 0; dados.length < 108; pad++) dados.push(pad % 2 ? 0x11 : 0xec);
  const mul = (a: number, b: number) => {
    let r = 0;
    while (b) { if (b & 1) r ^= a; a <<= 1; if (a & 256) a ^= 0x11d; b >>>= 1; }
    return r;
  };
  let gerador = [1], raiz = 1;
  for (let i = 0; i < 26; i++) {
    const proximo = new Array<number>(gerador.length + 1).fill(0);
    gerador.forEach((v, j) => { proximo[j] ^= v; proximo[j + 1] ^= mul(v, raiz); });
    gerador = proximo; raiz = mul(raiz, 2);
  }
  const resto = [...dados, ...new Array<number>(26).fill(0)];
  for (let i = 0; i < dados.length; i++) {
    const fator = resto[i];
    for (let j = 0; j < gerador.length; j++) resto[i + j] ^= mul(gerador[j], fator);
  }
  const fluxo = [...dados, ...resto.slice(108)].flatMap(v => Array.from({ length: 8 }, (_, i) => (v >>> (7 - i)) & 1));
  const n = 37, m = Array.from({ length: n }, () => new Array<boolean>(n).fill(false));
  const fixo = Array.from({ length: n }, () => new Array<boolean>(n).fill(false));
  const por = (x: number, y: number, preto: boolean) => { if (x >= 0 && y >= 0 && x < n && y < n) { m[y][x] = preto; fixo[y][x] = true; } };
  for (let i = 0; i < n; i++) { por(6, i, i % 2 === 0); por(i, 6, i % 2 === 0); }
  for (const [cx, cy] of [[3, 3], [n - 4, 3], [3, n - 4]]) {
    for (let y = -4; y <= 4; y++) for (let x = -4; x <= 4; x++) {
      const d = Math.max(Math.abs(x), Math.abs(y)); por(cx + x, cy + y, d !== 2 && d !== 4);
    }
  }
  for (let y = -2; y <= 2; y++) for (let x = -2; x <= 2; x++) por(30 + x, 30 + y, Math.max(Math.abs(x), Math.abs(y)) !== 1);
  // L, máscara 0; BCH(15,5), XOR 0x5412.
  const formatoDados = 8;
  let bch = formatoDados;
  for (let i = 0; i < 10; i++) bch = (bch << 1) ^ ((bch >>> 9) * 0x537);
  const formato = ((formatoDados << 10) | bch) ^ 0x5412;
  const bit = (i: number) => ((formato >>> i) & 1) !== 0;
  for (let i = 0; i <= 5; i++) por(8, i, bit(i));
  por(8, 7, bit(6)); por(8, 8, bit(7)); por(7, 8, bit(8));
  for (let i = 9; i < 15; i++) por(14 - i, 8, bit(i));
  for (let i = 0; i < 8; i++) por(n - 1 - i, 8, bit(i));
  for (let i = 8; i < 15; i++) por(8, n - 15 + i, bit(i));
  por(8, n - 8, true);
  let cursor = 0;
  for (let direita = n - 1; direita >= 1; direita -= 2) {
    if (direita === 6) direita = 5;
    for (let v = 0; v < n; v++) {
      const y = ((direita + 1) & 2) === 0 ? n - 1 - v : v;
      for (let j = 0; j < 2; j++) {
        const x = direita - j;
        if (!fixo[y][x]) { m[y][x] = ((fluxo[cursor++] || 0) !== 0) !== ((x + y) % 2 === 0); }
      }
    }
  }
  return m;
}

export function caminhoQr(texto: string): string {
  const m = matrizQr(texto);
  return m ? m.flatMap((linha, y) => linha.flatMap((preto, x) => preto ? [`M${x + 4},${y + 4}h1v1h-1z`] : [])).join('') : '';
}

/** O QR abre a página pública de autorização. Nunca contém token nem segredo do QC. */
export function enderecoPareamento(servidor: string, plex = false): string {
  if (plex) return 'https://plex.tv/link';
  try {
    const u = new URL(servidor);
    if (!['http:', 'https:'].includes(u.protocol) || u.username || u.password) return '';
    u.search = ''; u.hash = '';
    return u.href.replace(/\/$/, '') + '/web/#/quickconnect';
  } catch { return ''; }
}
