/* Detecção do aparelho do visitante (09/11). Uma fonte só para o site inteiro: a casca (barra de navegação no jeito
   de cada sistema), a página de apps e a entrada. Função pura (recebe o UA e o toque) para dar para testar.
   Família de desenho: apple (HIG: iPhone, iPad, Mac), material (Material 3: Android celular/tablet, ChromeOS),
   fluent (Fluent 2: Windows), tv (10 pés: Fire TV, Google TV, TV box, Samsung, LG), neutro (Linux e o resto). */

export type Sistema = 'ios' | 'ipados' | 'mac' | 'android' | 'chromeos' | 'windows' | 'linux'
  | 'firetv' | 'googletv' | 'androidtv' | 'tizen' | 'webos' | 'outro';
export type Familia = 'apple' | 'material' | 'fluent' | 'tv' | 'neutro';

export interface Aparelho {
  sistema: Sistema;
  familia: Familia;
  tv: boolean;
  toque: boolean;
  celular: boolean;     // tela de bolso (iPhone, Android com "Mobile")
  nome: string;         // como mostrar ao visitante: "iPhone", "TV Samsung", "Fire TV Stick 4K"...
  modelo?: string;      // código de modelo quando o UA traz (AFTMM, MIBOX4...)
}

/* Modelos de Fire TV (todos 32 bits: sempre o APK Universal). */
export const FIRE: Record<string, string> = {
  AFTB: 'Fire TV (1ª geração)', AFTS: 'Fire TV (2ª geração)', AFTN: 'Fire TV (3ª geração)',
  AFTM: 'Fire TV Stick (1ª geração)', AFTT: 'Fire TV Stick (2ª geração)', AFTSSS: 'Fire TV Stick (3ª geração)',
  AFTSS: 'Fire TV Stick Lite', AFTMM: 'Fire TV Stick 4K', AFTKA: 'Fire TV Stick 4K Max',
  AFTKM: 'Fire TV Stick 4K (2ª geração)', AFTKRT: 'Fire TV Stick 4K Max (2ª geração)',
  AFTA: 'Fire TV Cube (1ª geração)', AFTR: 'Fire TV Cube (2ª geração)', AFTGAZL: 'Fire TV Cube (3ª geração)',
};

const FAMILIA: Record<Sistema, Familia> = {
  ios: 'apple', ipados: 'apple', mac: 'apple', android: 'material', chromeos: 'material', windows: 'fluent',
  linux: 'neutro', firetv: 'tv', googletv: 'tv', androidtv: 'tv', tizen: 'tv', webos: 'tv', outro: 'neutro',
};

export function detectar(ua: string, toques = 0, larguraTela = 0): Aparelho {
  const toque = toques > 0;
  const mk = (sistema: Sistema, nome: string, extra: Partial<Aparelho> = {}): Aparelho =>
    ({ sistema, familia: FAMILIA[sistema], tv: FAMILIA[sistema] === 'tv', toque, celular: false, nome, ...extra });

  // TVs primeiro: o UA delas costuma conter "Linux", "Android" ou "Chrome" e enganaria os testes de baixo.
  if (/Tizen|SMART-TV.*Samsung|SamsungBrowser.*TV/i.test(ua)) return mk('tizen', 'TV Samsung');
  if (/Web0S|webOS|NetCast|LG Browser/i.test(ua)) return mk('webos', 'TV LG');
  const fire = ua.match(/\b(AFT[A-Z0-9]+)\b/);
  if (fire) return mk('firetv', FIRE[fire[1]] || 'Fire TV', { modelo: fire[1] });
  if (/GoogleTV|Chromecast/i.test(ua)) return mk('googletv', 'Google TV');
  const modelo = (ua.match(/Android[^;)]*;\s*(?:[a-z]{2}[-_][a-z]{2};\s*)?([^;)]+?)(?:\s+Build\/|\))/i) || [])[1]?.trim();
  if (/Android TV|AndroidTV|BRAVIA|MiTV|MIBOX|\bSMART-?TV\b|\bbox\b/i.test(ua)
    || (/Android/.test(ua) && !/Mobile/.test(ua) && !toque && larguraTela >= 960))
    return mk('androidtv', /MIBOX/i.test(ua) ? 'Mi Box' : 'TV box Android', { modelo });

  if (/iPhone|iPod/.test(ua)) return mk('ios', 'iPhone', { celular: true });
  if (/iPad/.test(ua) || (/Macintosh/.test(ua) && toque)) return mk('ipados', 'iPad');   // iPad pede site de computador: Mac + toque
  if (/Macintosh|Mac OS X/.test(ua)) return mk('mac', 'Mac');
  if (/Android/.test(ua)) return mk('android', /Mobile/.test(ua) ? 'celular Android' : 'tablet Android', { celular: /Mobile/.test(ua), modelo });
  if (/CrOS/.test(ua)) return mk('chromeos', 'Chromebook');
  if (/Windows/.test(ua)) return mk('windows', 'Windows');
  if (/Linux/.test(ua)) return mk('linux', 'Linux');
  return mk('outro', 'este aparelho');
}

let atual: Aparelho | null = null;
/* Aparelho deste navegador. `?plataforma=windows` (ou ios, android...) força, para a bancada e para comparar. */
/* Pacote da TV Samsung (build `--mode tizen`): o app abre por file:// dentro do widget. Caminho que começa com "/"
   vira a raiz do sistema da TV (ERR_ACCESS_DENIED), e páginas do site não têm a sessão do pacote (Caio, 26/11). */
export const PACOTE_TV = typeof __HS_TIZEN__ !== 'undefined' && __HS_TIZEN__ === true;

export function aparelho(): Aparelho {
  if (atual) return atual;
  const nav = typeof navigator !== 'undefined' ? navigator : ({ userAgent: '', maxTouchPoints: 0 } as Navigator);
  atual = detectar(nav.userAgent, nav.maxTouchPoints || 0, typeof screen !== 'undefined' ? screen.width : 0);
  // Navegador/app da própria TV injeta objetos: confirmam a TV mesmo com UA disfarçado.
  const w = (typeof window !== 'undefined' ? window : {}) as Record<string, unknown>;
  if (w.tizen && atual.sistema !== 'tizen') atual = detectar('Tizen', 0, 1920);
  else if ((w.webOS || w.PalmSystem) && atual.sistema !== 'webos') atual = detectar('webOS', 0, 1920);
  try {
    const forca = new URLSearchParams(location.search).get('plataforma') as Sistema | null;
    if (forca && forca in FAMILIA) atual = { ...atual, sistema: forca, familia: FAMILIA[forca], tv: FAMILIA[forca] === 'tv' };
  } catch { /* sem location (teste) */ }
  return atual;
}

/* Põe as classes no <html>: hs-os-<sistema>, hs-fam-<família>, hs-tv, hs-toque. O CSS de cada família parte daí. */
export function marcarDocumento(a = aparelho(), raiz = document.documentElement) {
  raiz.classList.add(`hs-os-${a.sistema}`, `hs-fam-${a.familia}`);
  raiz.classList.toggle('hs-tv', a.tv);
  raiz.classList.toggle('hs-toque', a.toque);
  raiz.dataset.familia = a.familia;
}
