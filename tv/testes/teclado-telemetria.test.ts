import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { teclaDe } from '../src/nucleo/teclas.ts';
import { Repetidor } from '../src/nucleo/repeticao.ts';
import { PilhaVoltar } from '../src/nucleo/voltar.ts';

test('telemetria registra keyCode/key de mídia e desconhecidas uma vez por código na sessão', () => {
  const fonte = readFileSync(new URL('../src/teclado.ts',import.meta.url),'utf8').replace(/^import .*;\n/gm,'').replace(/^export /gm,'');
  const js = ts.transpileModule(fonte+'\niniciarTeclado();',{compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText;
  const handlers: Record<string,(e:unknown) => void> = {};
  const marcas: {m:string; dados:{keyCode:number;key:string}}[] = [];
  const doc = {activeElement:null as {tagName:string} | null,addEventListener:(nome:string,fn:(e:unknown) => void) => {handlers[nome]=fn;}};
  runInNewContext(js,{teclaDe,Repetidor,PilhaVoltar,registrarTeclas:() => {},anotar:(m:string,dados:{keyCode:number;key:string}) => marcas.push({m,dados}),marcarTecla:() => {},
    aberturaCobre:() => false,document:doc,window:{addEventListener:() => {}},performance:{now:() => 1000}});
  const tecla = (keyCode:number,key:string) => handlers.keydown({keyCode,key,timeStamp:1000,repeat:false,preventDefault:() => {}});
  for (const [codigo,key] of [[38,'ArrowUp'],[40,'ArrowDown'],[37,'ArrowLeft'],[39,'ArrowRight'],[13,'Enter'],[10009,'Back']] as const) tecla(codigo,key);
  assert.equal(marcas.length,0);
  tecla(10252,'MediaPlayPause'); tecla(10252,'MediaPlayPause');
  tecla(179,'MediaPlayPause'); tecla(9999,'Unidentified'); tecla(9999,'Unidentified');
  assert.deepEqual(JSON.parse(JSON.stringify(marcas)),[
    {m:'tecla.midia',dados:{keyCode:10252,key:'MediaPlayPause'}},
    {m:'tecla.midia',dados:{keyCode:179,key:'MediaPlayPause'}},
    {m:'tecla.midia',dados:{keyCode:9999,key:'Unidentified'}},
  ]);
  doc.activeElement={tagName:'INPUT'};
  tecla(65,'a');
  assert.equal(marcas.length,3,'texto digitado no login não vai à telemetria');
});
