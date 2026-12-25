import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import { REGISTRAR, teclaDe } from '../src/nucleo/teclas.ts';
const fonte=readFileSync(new URL('../src/reproducao-ao-vivo.ts',import.meta.url),'utf8');
const js=ts.transpileModule(fonte.replace(/^import .*;\n/gm,''),{compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText;
function bancada(op: { abrir?:boolean; falhar?:boolean; acesso?:boolean; jaAberto?:boolean }={}) {
  const chamadas:{caminho:string;corpo:any}[]=[];
  let playback:Record<string,unknown>={};
  const exp:Record<string,any>={};
  runInNewContext(js,{exports:exp,temTv:()=>op.acesso!==false,perfilTv:()=>({Name:'Tizen'}),extensao:()=> 'ts',idAparelho:()=> 'tv',
    infoReproducao:async(_s:unknown,_id:string,p:Record<string,unknown>)=>{ playback=p; return {PlaySessionId:'sessao',MediaSources:[{Id:'fonte',RequiresOpening:!!op.abrir||!!op.jaAberto,OpenToken:op.jaAberto?undefined:'abrir',LiveStreamId:op.abrir?undefined:'handle',TranscodingUrl:op.falhar?undefined:'/Videos/canal/live.m3u8',MediaStreams:[]}]}; },
    pedir:async(_s:unknown,_met:string,caminho:string,corpo:unknown)=>{ chamadas.push({caminho,corpo}); return {json:async()=>({MediaSource:{Id:'aberta',LiveStreamId:'handle',TranscodingUrl:op.falhar?undefined:'/Videos/canal/live.m3u8'}})}; },
    urlServidor:(_s:unknown,c:string)=>'https://teste.invalid'+c });
  const s={tipo:'jellyfin',servidor:'https://teste.invalid',usuarioId:'u',token:'falso'};
  const c={Id:'canal',Name:'Canal',Type:'TvChannel'};
  return {api:exp,s,c,chamadas,playback:()=>playback};
}
test('stream ao vivo usa PlaybackInfo AutoOpen e preserva LiveStreamId para fechar',async()=>{
  const b=bancada(); const p=await b.api.planejarAoVivo(b.s,b.c,{});
  assert.equal(b.playback().AutoOpenLiveStream,true);
  assert.equal(p.duracao,0); assert.equal(p.aoVivo.liveStreamId,'handle');
  assert.equal(p.url,'https://teste.invalid/Videos/canal/live.m3u8');
  await b.api.fecharStream(b.s,p.aoVivo.liveStreamId);
  assert.equal(b.chamadas[0].caminho,'/LiveStreams/Close?liveStreamId=handle');
  assert.equal(b.chamadas[0].corpo,undefined);
});
test('RequiresOpening usa OpenToken e o handle da fonte aberta',async()=>{
  const b=bancada({abrir:true}); const p=await b.api.planejarAoVivo(b.s,b.c,{audio:2});
  assert.equal(b.chamadas[0].caminho,'/LiveStreams/Open');
  assert.equal(b.chamadas[0].corpo.OpenToken,'abrir');
  assert.equal(b.chamadas[0].corpo.AudioStreamIndex,2);
  assert.equal(p.fonteId,'aberta'); assert.equal(p.aoVivo.liveStreamId,'handle');
});
test('AutoOpen já aberto (RequiresOpening sem OpenToken, com LiveStreamId) toca sem /LiveStreams/Open',async()=>{
  // Formato real do Jellyfin em 14/12 (sonda na VPS): antes dava "O servidor não enviou o OpenToken".
  const b=bancada({jaAberto:true}); const p=await b.api.planejarAoVivo(b.s,b.c,{});
  assert.equal(b.chamadas.length,0); assert.equal(p.aoVivo.liveStreamId,'handle');
  assert.equal(p.url,'https://teste.invalid/Videos/canal/live.m3u8');
});
test('falha após abrir tuner fecha o handle; acesso negado não inicia stream',async()=>{
  for(const abrir of [true,false]) {
    const b=bancada({abrir,falhar:true});
    await assert.rejects(()=>b.api.planejarAoVivo(b.s,b.c,{}));
    assert.equal(b.chamadas.at(-1)?.caminho,'/LiveStreams/Close?liveStreamId=handle');
  }
  const b=bancada({acesso:false});
  await assert.rejects(()=>b.api.planejarAoVivo(b.s,b.c,{}));
  assert.deepEqual(b.playback(),{});
});
test('relatar canal não chama API de progresso, fora e dentro do Teste completo',async()=>{
  const s=readFileSync(new URL('../src/reproducao.ts',import.meta.url),'utf8');
  const trecho=s.slice(s.indexOf('export function relatar('),s.indexOf('/** Sessão encerrada:'));
  const js=ts.transpileModule(trecho,{compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText;
  for(const ativo of [false,true]) {
    let pedidos=0; const exp:Record<string,any>={};
    runInNewContext(js,{exports:exp,modoTeste:{ativo},pedir:()=>{pedidos++;},ticks:()=>0});
    for(const fase of ['inicio','progresso','fim']) await exp.relatar({tipo:'jellyfin'},{aoVivo:{}},fase,{segundos:100});
    assert.equal(pedidos,0);
  }
});
test('CH+/CH− são registrados e não substituem áudio e informações',()=>{
  assert.equal(teclaDe({keyCode:427}),'canalMais'); assert.equal(teclaDe({keyCode:428}),'canalMenos');
  assert.equal(teclaDe({key:'ChannelUp'}),'canalMais'); assert.equal(teclaDe({key:'ChannelDown'}),'canalMenos');
  assert.ok(REGISTRAR.includes('ChannelUp')); assert.ok(REGISTRAR.includes('ChannelDown'));
  assert.equal(teclaDe({keyCode:38}),'cima'); assert.equal(teclaDe({keyCode:406}),'azul');
});
