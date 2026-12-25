import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { GEOMETRIA, logoLegivel, planoTitulo, previaTitulo } from '../src/nucleo/visual.ts';
import { criarFocoTitulo, linhaCurta, moverTitulo } from '../src/nucleo/titulo.ts';
import { lerPreferencias } from '../src/nucleo/ajustes.ts';
const ler = (n: string) => readFileSync(new URL('../' + n, import.meta.url), 'utf8');

test('posição por zona: alto, ações, janela e episódios têm coordenadas fixas', () => {
  assert.deepEqual(GEOMETRIA, {inicioAlto:56,inicioAcoes:490,inicioFilas:626,episodioY:676,episodioPasso:400,plano2Filme:912,plano2Serie:938});
  const inicio = ler('src/telas/inicio.tsx');
  assert.doesNotMatch(inicio, /subida|offsetTop/);
  assert.match(inicio, /translate3d\(0,\$\{-k \* ALT\}px,0\)/);
  assert.match(ler('src/estilo/inicio.css'), /\.inicio \.filas-janela\s*\{[^}]*top: 608px/);
  assert.match(ler('src/estilo/inicio.css'), /\.inicio \.filas\s*\{[^}]*top: 18px/);
  assert.doesNotMatch(ler('src/telas/titulo.tsx'), /offsetTop|TituloAtual|Ficha/);
});
test('andar entre episódios não muda o plano; segundo plano retorna à zona anterior', () => {
  const f = criarFocoTitulo(); f.zona = 'episodios';
  const n = {botoes:4,temporadas:2,episodios:500,elenco:4,similares:5};
  for (let i = 0; i < 499; i++) { moverTitulo(f,'direita',n); assert.equal(planoTitulo(f.zona),1); }
  assert.equal(f.episodio,499);
  moverTitulo(f,'baixo',n); assert.equal(planoTitulo(f.zona),2);
  moverTitulo(f,'direita',n); assert.equal(planoTitulo(f.zona),2);
  moverTitulo(f,'baixo',n); assert.equal(planoTitulo(f.zona),2);
  moverTitulo(f,'cima',n); moverTitulo(f,'cima',n);
  assert.equal(f.zona,'episodios'); assert.equal(f.episodio,499);
});
test('prévia muda com o foco; alvo do botão permanece e volta ao sair da fileira', () => {
  const alvo = {Id:'e3'}, eps = [alvo,{Id:'e4'}];
  assert.equal(previaTitulo('episodios',alvo,eps,1),eps[1]);
  for (const zona of ['botoes','temporadas','elenco','similares']) assert.equal(previaTitulo(zona,alvo,eps,1),alvo);
  assert.equal(alvo.Id,'e3');
  assert.equal(previaTitulo('episodios',alvo,[],99),alvo);
});
test('linha curta só mostra capacidades; nunca enumera idiomas', () => {
  const linha = linhaCurta([{Type:'Video',Width:3840,Height:2160,VideoRangeType:'HDR10'},
    {Type:'Audio',Language:'por',Channels:6},{Type:'Audio',Language:'jpn',Channels:2},{Type:'Subtitle',Language:'eng'}]);
  assert.equal(linha,'4K · HDR · 5.1 · Dublado · Legendado');
  assert.doesNotMatch(linha,/Português|Japonês|Inglês|por|jpn|eng/);
  assert.equal(linhaCurta([]),'');
});
test('logo escura vira texto; pixels transparentes não rebaixam logo clara', () => {
  assert.equal(logoLegivel([8,8,8,255,0,0,0,0]),false);
  assert.equal(logoLegivel([240,240,240,255,0,0,0,0]),true);
  assert.equal(logoLegivel([0,0,0,0]),true);
  const marca = ler('src/comp/marca-obra.tsx');
  assert.match(marca,/canvas.width = 32; canvas.height = 16/);
  assert.match(marca,/alinharLogo\(img, serie \? 460 : 500/);
});
test('chaves antigas são ignoradas sem apagar armazenamento; fps desligado por padrão', () => {
  const chamadas: string[]=[];
  const p = lerPreferencias(k => {chamadas.push(k); return k === 'heisuca.tema' ? 'sumi' : 'c';});
  assert.deepEqual(p,{envio:'nao',fps:false,tema:'oled',audio:'servidor',legenda:'servidor'});
  assert.ok(chamadas.every(k => !/\.(base|efeitos|ficha)$/.test(k)));
  assert.doesNotMatch(ler('src/preferencias.ts'),/removeItem|clear\(/);
});
test('arquivos de variantes fora do app; sem campos de prova na telemetria', () => {
  for (const nome of ['src/telas/ficha.tsx','src/estilo/bases.css','src/estilo/ficha.css','src/estilo/fontes/source-serif-4-600.woff2','src/estilo/fontes/plex-condensed-600.woff2']) assert.equal(existsSync(new URL('../'+nome,import.meta.url)),false);
  assert.doesNotMatch(ler('src/medidas.ts'), /&(?:base|fx|ficha)=/);
  assert.doesNotMatch(ler('src/telas/ajustes.tsx'), /Source Serif|Plex Sans Condensed|FICHAS|BASES|EFEITOS/);
});
test('foco só na base visual e sem recursos posteriores ao Chromium 85', () => {
  for (const n of readdirSync(new URL('../src/estilo/',import.meta.url)).filter(n=>n.endsWith('.css'))) {
    const css = ler('src/estilo/'+n).replace(/\/\*[\s\S]*?\*\//g,'');
    assert.doesNotMatch(css,/\boutline(?:-offset)?\s*:|:(?:is|where|has|focus-visible)\(|aspect-ratio\s*:|@container|color-mix\(|text-wrap\s*:|\binset\s*:/,n);
    if (n !== 'visual.css') {
      for (const regra of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) if (/\.(foco|focado)\b/.test(regra[1])) assert.doesNotMatch(regra[2],/box-shadow|border:|background:|scale\(/,n);
    }
  }
  for (const n of ['src/telas/inicio.tsx','src/telas/titulo.tsx','src/comp/fundo.tsx']) assert.doesNotMatch(ler(n),/\.at\(|structuredClone/);
});
test('fundo aguarda decode sem timeout que aprove falha, duas imagens, cancelamento e descarte', () => {
  const s=ler('src/comp/fundo.tsx');
  assert.equal((s.match(/<img /g)||[]).length,2);
  assert.match(s,/nova.decode\(\).then/); assert.match(s,/if \(!vivo\) return/);
  assert.doesNotMatch(s,/Promise.race|new Image|setInterval/);
  assert.match(s,/\}, 300\)/); assert.match(s,/if \(suspenso \|\| !fonte\)/);
});
test('menu tem só os destinos novos; Diagnóstico e atalho amarelo só com as ferramentas de teste ligadas', async () => {
  const {runInNewContext} = await import('node:vm');
  const ts = await import('typescript');
  const inicio = ler('src/telas/inicio.tsx');
  const menu = inicio.slice(inicio.indexOf('const MENU:'),inicio.indexOf('// medidas na base 1920'));
  const ids = runInNewContext(ts.default.transpileModule(menu+'; MENU.map(x => x.id)',{compilerOptions:{target:ts.default.ScriptTarget.ES2020}}).outputText);
  assert.deepEqual(Array.from(ids),['perfis','busca','inicio','bibliotecas','canais','servidores','ajustes']);
  const lista=ler('src/telas/ajustes.tsx').match(/const DIAGNOSTICO: Linha\[\] = (.*);/)![1];
  const { BASICAS, EXTRAS } = await import('../src/nucleo/ferramentas.ts');
  for (const ligadas of [true, false]) {
    const linhas = runInNewContext(ts.default.transpileModule(lista,{compilerOptions:{target:ts.default.ScriptTarget.ES2020}}).outputText,{BASICAS,EXTRAS,ferramentas:{ligadas}}) as string[];
    for (const nome of ['roteiro','autoteste','player','fps']) assert.equal(linhas.includes(nome),ligadas);
  }
  assert.match(ler('src/ferramentas.ts'),/FERRAMENTAS_ESCONDIDAS = __HS_TV_CANAL__ !== 'teste'/);
  assert.match(inicio,/t === 'amarela' && ferramentas\.ligadas/);
  assert.doesNotMatch(inicio,/Amarela: Teste completo/);
  assert.equal((ler('src/roteiro.ts').match(/\{ nome: '/g)||[]).length,12);
});

// Medido no QN85 em 16/12: 0.9.1 = 54 a 57 fps na grade; a 0.10.0 perdeu as camadas, pôs transição em cada cartão e caiu para 46,6.
test('grade: o que anda tem camada própria na GPU', () => {
  const regra = (css: string, sel: string) => (css.match(new RegExp('^' + sel.replace(/[.*:]/g, '\\$&') + '\\s*\\{[^}]*\\}', 'm')) || [''])[0];
  const inicio = ler('src/estilo/inicio.css');
  for (const sel of ['.inicio .filas', '.inicio .trilho', '.inicio .menu']) assert.match(regra(inicio, sel), /will-change: transform/, sel);
  assert.match(regra(inicio, '.inicio::after'), /will-change: opacity/);
  assert.match(regra(ler('src/estilo/titulo.css'), '.trilho-eps'), /will-change: transform/);
  assert.match(regra(ler('src/estilo/app.css'), '.busca-trilho'), /will-change: transform/);
});
test('grade: anel e escala do foco são instantâneos, sem transição em cada cartão', () => {
  const css = ler('src/estilo/visual.css');
  for (const m of css.matchAll(/([^{}]+)\{([^}]*)\}/g))
    if (/\.inicio \.img|\.ep-img|\.busca \.cartao/.test(m[1])) assert.doesNotMatch(m[2], /transition:(?! none)/, m[1].trim());
});

test('fundo sempre pelo tema: nenhuma tela escreve a cor do Glicínia à mão; OLED é preto total', () => {
  for (const n of ['app','inicio','titulo','canais','servidores','abertura','visual']) {
    const css = ler(`src/estilo/${n}.css`).replace(/:root \{[^}]*\}/, '');
    assert.doesNotMatch(css, /#0f0d13|#13111a|#1a171f|rgba\(15, ?13, ?19/i, n);
  }
  const oled = ler('src/estilo/tema-oled.css'), principal = ler('src/main.tsx');
  assert.match(oled, /--hs-fundo-rgb: 0, 0, 0;/); assert.match(oled, /--hs-tema-cor-fundo: #000000;/);
  assert.ok(principal.indexOf('tema-oled.css') > principal.indexOf('titulo.css') && principal.indexOf('tema-oled.css') > principal.indexOf('visual.css'));
});
