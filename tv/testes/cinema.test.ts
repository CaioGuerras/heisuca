import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { nomeEpisodio, criarFocoTitulo, moverTitulo, janelaTitulo } from '../src/nucleo/titulo.ts';
import { legendaCartao, progresso } from '../src/nucleo/destaque.ts';
import { caminhoQr, enderecoPareamento, matrizQr } from '../src/nucleo/qr.ts';

test('Cinema: legenda inclui número, especial zero e título ausente', () => {
  assert.equal(nomeEpisodio({IndexNumber:3,Name:'Smooth Criminal'}), '3. Smooth Criminal');
  assert.equal(nomeEpisodio({IndexNumber:0,Name:' Especial '}), '0. Especial');
  assert.equal(nomeEpisodio({}), 'Episódio sem título');
  assert.equal(nomeEpisodio({Name:'Soul'}), 'Soul');
  assert.equal(legendaCartao({Name:'Soul'}), 'Soul');
  assert.equal(legendaCartao({Type:'Episode',SeriesName:'Série',ParentIndexNumber:0,IndexNumber:3}), 'Série · T0E3');
});
test('Cinema: progresso inválido não gera transform NaN; valores fora dos limites ficam contidos', () => {
  for (const valor of [NaN,Infinity,-Infinity,-1,0]) assert.equal(progresso({UserData:{PlayedPercentage:valor}}),0);
  assert.equal(progresso({UserData:{PlayedPercentage:101}}),1);
});
test('Cinema: episódios sempre horizontais, independentemente do nome', () => {
  const f = criarFocoTitulo(); f.zona = 'episodios';
  const n = {botoes: 3, temporadas: 2, episodios: 30, elenco: 1};
  moverTitulo(f, 'direita', n); assert.equal(f.episodio, 1);
  moverTitulo(f, 'baixo', n); assert.equal(f.zona, 'elenco');
  moverTitulo(f, 'cima', n); assert.equal(f.zona, 'episodios'); assert.equal(f.episodio, 1);
});
test('Cinema: fim da lista chega ao elenco e a janela permanece limitada em temporadas enormes', () => {
  const f=criarFocoTitulo(0,999); f.zona='episodios';
  moverTitulo(f,'baixo',{botoes:2,temporadas:1,episodios:1000,elenco:3});
  assert.equal(f.zona,'elenco');
  for (const pos of [0,100,500,999]) {
    const [a,b]=janelaTitulo(pos*132,132,1000,396);
    assert.ok(b-a+1<=7); assert.ok(a>=0); assert.ok(b<1000); assert.ok(a<=pos && b>=pos);
  }
});
test('QR: endereço público sem query, credenciais ou segredo; mantém basePath', () => {
  assert.equal(enderecoPareamento('https://example.org/jellyfin/?api_key=privado#abc'),'https://example.org/jellyfin/web/#/quickconnect');
  assert.equal(enderecoPareamento('',true),'https://plex.tv/link');
  assert.equal(enderecoPareamento('https://u:p@example.org'),'');
  assert.equal(enderecoPareamento('javascript:alert(1)'),'');
  assert.equal(enderecoPareamento('inválido'),'');
});
test('QR: versão 5-L, quiet zone e limites sem truncar o endereço', () => {
  for(const texto of ['https://plex.tv/link','https://example.org/jellyfin/web/#/quickconnect','a'.repeat(106)]) {
    const m=matrizQr(texto)!; assert.equal(m.length,37); assert.ok(m.every(l=>l.length===37));
    assert.ok(caminhoQr(texto).startsWith('M4,4'));
  }
  for(const texto of ['', 'a'.repeat(107), 'Olá']) { assert.equal(matrizQr(texto),null); assert.equal(caminhoQr(texto),''); }
});
// Vetor também decodificado por OpenCV QRCodeDetector fora do app (https://plex.tv/link).
test('QR: vetor de referência decodificado independentemente', () => {
  assert.equal(createHash('sha256').update(JSON.stringify(matrizQr('https://plex.tv/link'))).digest('hex'), 'ad43047116227001da6bc4104c1527e3725f97ecd54317922114c14f72169036');
});

test('Cinema: CSS da TV não depende de recursos posteriores ao Chromium 85 nem anima cores', async () => {
  const { readFileSync, readdirSync } = await import('node:fs');
  const dir = new URL('../src/estilo/',import.meta.url);
  for (const arq of readdirSync(dir).filter(n=>n.endsWith('.css'))) {
    const css = readFileSync(new URL(arq,dir),'utf8').replace(/\/\*[\s\S]*?\*\//g,'');
    assert.doesNotMatch(css, /(?<![-\w])(?:filter|aspect-ratio|text-wrap|inset)\s*:|:(?:is|where|has)\(|@container\b|color-mix\(/, arq);
    for (const match of css.matchAll(/transition\s*:\s*([^;{}]+)/g)) {
      for (const propriedade of match[1].split(/,(?![^()]*\))/)) assert.match(propriedade.trim(), /^(transform|opacity|none)\b/, `${arq}: ${propriedade}`);
    }
  }
});
