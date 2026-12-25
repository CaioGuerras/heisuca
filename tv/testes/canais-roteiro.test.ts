import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { Checagem } from '../src/nucleo/roteiro.ts';
const fonte=readFileSync(new URL('../src/roteiro.ts',import.meta.url),'utf8');
const trecho=fonte.slice(fonte.indexOf("{ nome: 'Canais: guia e troca de canal'"),fonte.indexOf('\n];'));
const corpo=trecho.split('async fazer(c) {')[1].replace(/\}\s*\},\s*$/,'');
const js=ts.transpileModule(`(async function(c) {${corpo}})`,{compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText;
test('Teste completo pula Canais sem TV, marcado como pulado, sem abrir tela nem player',async()=>{
  const c=new Checagem(); let abriu=false;
  const f=runInNewContext(js,{sessaoGuardada:()=>({tipo:'plex'}),pode:()=>false,menu:()=>{abriu=true;}});
  await f(c);
  assert.equal(abriu,false); assert.equal(c.falhas.length,0);
  assert.equal(c.pulado,'sem TV ao vivo nesta conta'); assert.deepEqual(c.notas,[]);
});
test('Canais não adiciona CSS incompatível ou animação de pintura ao Chromium 85',()=>{
  const css=readFileSync(new URL('../src/estilo/canais.css',import.meta.url),'utf8');
  assert.doesNotMatch(css,/:is\(|:where\(|:has\(|@container|color-mix\(|\b(?:filter|backdrop-filter|aspect-ratio|text-wrap)\s*:/);
  assert.doesNotMatch(css,/will-change|box-shadow/);
  for(const regra of css.matchAll(/transition:\s*([^;]+);/g)) assert.match(regra[1],/^(opacity\b|none$)/);
  assert.match(css,/prefers-reduced-motion/);
});
test('passo Canais anda três canais e dois programas, preserva horário e emite canais.fps',async()=>{
  let zona='guia',canal=0,aberta=true,direitas=0;
  const eventos:string[]=[];
  const el={getAttribute:(k:string)=>k==='data-canal'?String(canal):k==='data-horario'?'12345':zona};
  const q=(s:string)=>{
    if(s==='.canais' || s==='.canais .canal-programa.foco') return aberta?el:null;
    if(s.includes('data-zona=')) return s.includes('"'+zona+'"')?el:null;
    return aberta?el:null;
  };
  const f=runInNewContext(js,{sessaoGuardada:()=>({tipo:'jellyfin'}),pode:()=>true,menu:async()=>{},q,
    esperar:async(fn:()=>boolean)=>!!fn(),acao:()=>{},dorme:async()=>{},RAPIDO:200,
    tecla:async(t:string,n=1)=>{for(let i=0;i<n;i++) {
      if(t==='cima')zona='categorias';
      if(t==='baixo') {if(zona==='categorias')zona='guia';else canal++;}
      if(t==='direita')direitas++;
      if(t==='voltar')aberta=false;
    }},
    comecar:(nome:string)=>eventos.push(nome),terminar:()=>({fpsMedio:48,fpsMin:47}),enviar:(m:string)=>eventos.push(m)});
  const c=new Checagem();await f(c);
  assert.deepEqual(c.falhas,[]); assert.equal(canal,3);assert.equal(direitas,2);
  assert.deepEqual(eventos,['canais','canais.fps']);assert.equal(aberta,false);
});
