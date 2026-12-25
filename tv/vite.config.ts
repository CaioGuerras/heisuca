import { fileURLToPath } from 'node:url';
import { defineConfig, type Plugin } from 'vite';
import preact from '@preact/preset-vite';
import { rebaixarJs, scriptClassico } from './comum/vite-tizen.ts';

// Heisuca TV (etapa 0): o widget abre index.html por file:// no Chromium 85 do Tizen 6.5 (QN85B do Caio). Script
// clássico único (sem módulo ES nem pedaços) e worker do JASSUB em iife. Não usa o tizen() da raiz: o htmlTizen dele
// exige o teste de aspect-ratio do index do site.
// HS_TV_ALVO=webos: pacote da LG. Só TV de 2022 em diante (Caio, 22/12): chrome87 = webOS 22.
const LG = process.env.HS_TV_ALVO === 'webos';
const ALVO = [LG ? 'chrome87' : 'chrome85'];

// JASSUB sem WebGL no worker (canvas 2D com transparência) e sem desynchronized; igual ao vite.config da raiz.
function patchJassub(): Plugin {
  return {
    name: 'patch-jassub',
    transform(code, id) {
      if (!id.includes('jassub')) return;
      const res = code
        .replace(/desynchronized:\s*(!0|true)/g, 'desynchronized: false')
        .replace(/desynchronized:\s*1\b/g, 'desynchronized: 0')
        .replace(/this\._gpurender\s*=\s*new\s+WebGL2Renderer\(\)/g, 'this._gpurender = new Canvas2DRenderer()')
        .replace(/new\s+WebGL1Renderer\(\)/g, 'new Canvas2DRenderer()')
        // A memória do wasm nasce compartilhada (shared: true) com teto de 2 GB, e memória compartilhada reserva o
        // teto inteiro de uma vez. Na TV (32 bits) a 2ª abertura do player falhava: a reserva do worker anterior
        // ainda não tinha sido devolvida. 256 MB sobram para o libass com limite de 40 MB.
        .replace(/maximum:\s*32768,\s*shared:\s*true/g, 'maximum: 4096, shared: true');
      if (id.includes('jassub-worker.js') && !res.includes('maximum: 4096, shared: true')) {
        throw new Error('patch-jassub: teto da memória do wasm não encontrado (o JASSUB mudou?)');
      }
      return { code: res, map: null };
    },
  };
}

// Mesmo pós-processamento do pacote da raiz, sem a parte de CSS (aqui o CSS já nasce para a TV).
function tvProva(): Plugin {
  return {
    name: 'heisuca-tv-prova',
    apply: 'build',
    generateBundle: {
      order: 'post',
      handler(_, pacote) {
        for (const a of Object.values(pacote)) {
          if (a.type === 'chunk') { a.code = rebaixarJs(a.code, 'principal'); continue; }
          if (a.fileName.endsWith('.js')) a.source = rebaixarJs(String(a.source), 'worker');
          if (a.fileName.endsWith('.html')) a.source = scriptClassico(String(a.source));
        }
      },
    },
  };
}

const VERSAO = process.env.HS_VERSAO_TV ?? '0.10.0';

export default defineConfig({
  base: './',
  cacheDir: '.vite-cache', // dependências compartilhadas são somente leitura nesta worktree
  // Etapa 1: dados (sessão, entrada, cabeçalho, imagens) vêm do Heisuca Web (cópia em comum/), pelo prefixo @site.
  resolve: { alias: { '@site': fileURLToPath(new URL('./comum', import.meta.url)) } },
  define: {
    __HS_TV_VERSAO__: JSON.stringify(VERSAO),
    // Os do site: com eles o Jellyfin mostra o app como "Tizen", com o nome da TV e a versão do pacote.
    __HS_TIZEN__: 'true',
    __HS_WEBOS__: JSON.stringify(LG),
    __HS_VERSAO_TV__: JSON.stringify(VERSAO),
    __HS_COMPILACAO__: JSON.stringify(new Date().toLocaleString('pt-BR', { timeZone: 'America/Sao_Paulo' })),
    __HS_TV_COMPILACAO__: JSON.stringify(new Date().toLocaleString('pt-BR', { timeZone: 'America/Sao_Paulo' })),
    __HS_TV_SERVIDOR__: JSON.stringify(process.env.HS_TV_SERVIDOR ?? ''),
    // Canal e package do Tizen (scripts/pacote-tv, HS_CANAL_TV): teste = HeisucaTV1; beta e estável = o app final.
    __HS_TV_CANAL__: JSON.stringify(process.env.HS_CANAL_TV ?? 'teste'),
    __HS_TV_PACOTE__: JSON.stringify(process.env.HS_TV_PACOTE ?? 'HeisucaTV1'),
    // Prova da grade no QN85 (scripts/pacote-tv-prova-grade): o Início roda os casos de src/prova-grade.ts sozinho.
    __HS_PROVA_GRADE__: JSON.stringify(process.env.HS_PROVA_GRADE === '1'),
  },
  plugins: [preact(), patchJassub(), tvProva()],
  worker: { format: 'iife', plugins: () => [patchJassub()] },
  build: {
    target: ALVO, cssTarget: ALVO, cssCodeSplit: false, modulePreload: false,
    rolldownOptions: { output: { format: 'iife', codeSplitting: false } },
  },
});
