// Build do pacote da TV Samsung (`vite build --mode tizen`). O widget roda no navegador da própria TV, que não atualiza:
// Tizen 5.5 (2020) tem Chromium 69, Tizen 6.5 (2022) tem Chromium 85. O site normal exige Chrome 88; aqui o mesmo
// código sai rebaixado, sem tela "use o app".
import type { Plugin } from 'vite';

// Proporção (aspect-ratio, Chrome 88) que o CSS da TV troca por medida fixa: a largura destes cartões vem de variável,
// e o filho (.img) é absoluto, então a reserva por padding-top não empurra nada.
const RESERVA: [seletor: string, proporcao: string][] = [
  ['.cartao-poster .cartao-arte', '150%'],
  ['.cartao-paisagem .cartao-arte, .cartao-biblioteca .cartao-arte', '56.25%'],
  // o episódio é um <button> em coluna: no Chromium 83 o span filho não estica e ficava com largura zero
  ['.titulo-ep-arte', '56.25%;width:100%'],
];

// Regra com aspect-ratio e largura absoluta (px, var, calc sem %) ganha a altura equivalente. Largura em % ou sem
// largura fica como está (a lista RESERVA cobre os cartões; o resto é do celular).
function alturaPelaProporcao(corpo: string): string {
  const ar = /(?:^|;)\s*aspect-ratio\s*:\s*([\d.]+)\s*(?:\/\s*([\d.]+))?/.exec(corpo);
  if (!ar || /(?:^|;)\s*height\s*:/.test(corpo)) return corpo;
  const lg = /(?:^|;)\s*width\s*:\s*([^;]+)/.exec(corpo);
  if (!lg || lg[1].includes('%')) return corpo;
  const razao = Number(ar[1]) / Number(ar[2] ?? 1);
  if (!(razao > 0)) return corpo;
  return `${corpo.replace(/;\s*$/, '')};height:calc((${lg[1].trim()}) / ${+razao.toFixed(6)})`;
}

export function rebaixarCss(css: string): string {
  const reserva = RESERVA.map(([s, p]) => `${s}{height:0;padding-top:${p}}`).join('');
  return css
    // na TV o foco é sempre do controle remoto: :focus-visible (Chrome 86) vira :focus
    .replace(/:focus-visible/g, ':focus')
    // a TV não tem barra de navegador que some: dvh/svh/lvh (Chrome 108) viram vh
    .replace(/(\d)[dsl]v([hw])\b/g, '$1v$2')
    .replace(/([^{}]*)\{([^{}]*)\}/g, (regra, seletor: string, corpo: string) =>
      seletor.trim().startsWith('@') ? regra : `${seletor}{${alturaPelaProporcao(corpo)}}`)
    + `@supports not (aspect-ratio:1/1){${reserva}}`;
}

// index.html do site barra navegador sem aspect-ratio; no pacote da TV o CSS já tem a reserva.
export function htmlTizen(html: string): string {
  const sem = html.replace(/\s*CSS\.supports\('aspect-ratio', '1 \/ 1'\) &&/, '');
  if (sem === html) throw new Error('index.html: teste de aspect-ratio não encontrado');
  return sem;
}

export function scriptClassico(html: string): string {
  return html.replace(/<script type="module" crossorigin src=/g, '<script defer src=')
    .replace(/(<link rel="stylesheet") crossorigin/g, '$1');
}

// Endereço de asset no iife: o Vite resolve pelo script em execução, mas o JASSUB só monta o worker quando o player
// abre, e aí document.currentScript já é null (cairia na pasta do index.html, sem assets/). import.meta.url vira
// `{}.url` (undefined) e derruba o new URL com "Invalid base URL". A base do script é guardada quando ele carrega.
const SCRIPT_ATUAL = 'document.currentScript&&document.currentScript.tagName.toUpperCase()===`SCRIPT`&&document.currentScript.src||document.baseURI';
const BASE = '__HS_BASE__';

// No worker, o JASSUB baixa o wasm e as fontes com fetch, que não lê file:// no Chromium. Endereço file: passa a ir
// por XMLHttpRequest (o status volta 0 em arquivo local); o tipo do wasm é dado para o instantiateStreaming aceitar.
const FETCH_LOCAL = `(function(){var f=self.fetch;self.fetch=function(u,o){var s=String(u&&u.url||u);\
if(s.indexOf('file:')!==0)return f.apply(this,arguments);return new Promise(function(ok,no){var x=new XMLHttpRequest();\
x.open('GET',s);x.responseType='arraybuffer';x.onload=function(){if(x.status!==0&&x.status!==200){no(new TypeError('Failed to fetch '+s));return}\
ok(new Response(x.response,{status:200,headers:{'Content-Type':/\\.wasm$/.test(s)?'application/wasm':'application/octet-stream'}}))};\
x.onerror=function(){no(new TypeError('Failed to fetch '+s))};x.send()})}})();`;

export function rebaixarJs(codigo: string, papel: 'principal' | 'worker'): string {
  let js = codigo;
  if (papel === 'worker') js = FETCH_LOCAL + js;
  else {
    js = js.split(SCRIPT_ATUAL).join(BASE).split('``+{}.url').join('``+' + BASE);
    if (js !== codigo) js = `var ${BASE}=${SCRIPT_ATUAL};` + js;
  }
  // os workers saem em iife: worker de módulo por file:// é barrado no Tizen
  return js.replace(/type:`module`/g, 'type:`classic`');
}

export function tizen(): Plugin {
  return {
    name: 'heisuca-tizen',
    apply: 'build',
    transformIndexHtml: { order: 'pre', handler: htmlTizen },
    // o CSS só existe como asset depois do plugin de CSS do Vite: rodar por último
    generateBundle: {
      order: 'post',
      handler(_, pacote) {
        for (const a of Object.values(pacote)) {
          if (a.type === 'chunk') {
            a.code = rebaixarJs(a.code, 'principal');
            continue;
          }
          if (a.fileName.endsWith('.js')) a.source = rebaixarJs(String(a.source), 'worker');
          if (a.fileName.endsWith('.css')) a.source = rebaixarCss(String(a.source));
          // o widget abre index.html por file://, onde script de módulo é barrado: o pacote é um iife clássico
          if (a.fileName.endsWith('.html')) a.source = scriptClassico(String(a.source));
        }
      },
    },
  };
}
