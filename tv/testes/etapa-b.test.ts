import { test } from 'node:test';
import assert from 'node:assert/strict';
import { caixaOpaca } from '../src/nucleo/visual.ts';
import { classificacao, contextoContinuar, metaDestaque } from '../src/nucleo/destaque.ts';
import { linhaCurta } from '../src/nucleo/titulo.ts';
import { apresentarFaixas } from '../src/nucleo/player.ts';
const MIN = 600_000_000;

test('metadados: selo sem país, ordem comum e retomada em horas e minutos', () => {
  for (const [de, para] of [['BR-16','16'],['BR-L','L'],['US-R','R'],['GB-15','15']]) assert.equal(classificacao(de),para);
  assert.equal(metaDestaque({ProductionYear:2022,RunTimeTicks:117*MIN,OfficialRating:'BR-16',Genres:['Drama','Suspense','Crime']}).texto,'2022 · 1 h 57 min · 16 · Drama, Suspense');
  assert.equal(contextoContinuar({RunTimeTicks:117*MIN,UserData:{PlaybackPositionTicks:11*MIN}}),'Restam 1 h 46 min');
});
test('linha curta não vaza resolução comum, estéreo ou codec e reconhece Vision e Atmos', () => {
  assert.equal(linhaCurta([{Type:'Video',Width:1920,Height:1080,Codec:'h264'},{Type:'Audio',Channels:2,Language:'por'}]),'Dublado');
  assert.equal(linhaCurta([{Type:'Video',Width:3840,VideoRangeType:'DOVIWithHDR10'},{Type:'Audio',Channels:8,Profile:'Dolby Atmos'}]),'4K · Dolby Vision · Atmos');
});
test('caixa opaca ignora margem transparente, incluindo os limites inferior e direito', () => {
  const p=new Uint8Array(8*4*4);
  for(let y=1;y<3;y++) for(let x=2;x<7;x++) p[(y*8+x)*4+3]=255;
  assert.deepEqual(caixaOpaca(p,8,4),{x:2,y:1,largura:5,altura:2});
  assert.equal(caixaOpaca(new Uint8Array(8*4*4),8,4),null);
});
test('ordem visual das faixas preserva todos os IDs, índice do AVPlay e a opção Desligada', () => {
  const entrada=[{jf:42,av:0,nome:'Inglês',detalhe:'AAC'},{jf:99,av:1,nome:'Português (Brasil)',detalhe:'Dublagem original'},{jf:5,av:2,nome:'Português (Brasil)',detalhe:'Dublagem nova'}];
  const antes=JSON.stringify(entrada), r=apresentarFaixas(entrada);
  assert.deepEqual(r.map(x=>[x.jf,x.av]),[[99,1],[5,2],[42,0]]);
  assert.equal(r[2].detalhe,''); assert.equal(r[0].detalhe,'Dublagem original'); assert.equal(JSON.stringify(entrada),antes);
  assert.equal(apresentarFaixas([{jf:42,nome:'Português',detalhe:''},{jf:-1,nome:'Desligada',detalhe:''}])[0].jf,-1);
});

test('faixas de mesmo idioma e mesmo nome continuam distinguíveis sem mostrar IDs', () => {
  const r=apresentarFaixas([{jf:51,nome:'Português',detalhe:'Completa'},{jf:77,nome:'Português',detalhe:'Completa'}]);
  assert.deepEqual(r.map(x=>x.detalhe),['Completa · Versão 1','Completa · Versão 2']);
});
