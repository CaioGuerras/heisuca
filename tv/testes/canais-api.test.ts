import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import ts from 'typescript';
import * as nucleo from '../src/nucleo/canais.ts';
const texto = readFileSync(new URL('../src/canais-api.ts', import.meta.url), 'utf8');
const js = ts.transpileModule(texto.replace(/^import .*;\n/gm,''), {compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText;
function bancada(status=200, acesso=true) {
  const chamadas: URL[] = [], memoria=new Map<string,string>();
  let agora=Date.parse('2026-12-14T12:01:00Z');
  class Relogio extends Date { static now() { return agora; } }
  const exp: Record<string, any> = {};
  runInNewContext(js,{exports:exp,...nucleo,Date:Relogio,URLSearchParams,AbortController,setTimeout,clearTimeout,
    cabecalho:()=> 'autorizacao-falsa',localStorage:{getItem:(k:string)=>memoria.get(k),setItem:(k:string,v:string)=>memoria.set(k,v)},
    fetch:async (caminho:string) => {
      const u=new URL(caminho); chamadas.push(u);
      if(status===0) throw new TypeError('rede');
      const start=Number(u.searchParams.get('StartIndex'));
      const json = u.pathname === '/Users/Me' ? {Policy:{EnableLiveTvAccess:acesso}}
        : u.pathname === '/LiveTv/Channels' ? {Items:Array.from({length:Math.min(100,190-start)},(_,i)=>({Id:String(start+i),Name:'Canal',Type:'TvChannel'})),TotalRecordCount:190}
        : {Items:(u.searchParams.get('ChannelIds') || '').split(',').map(id=>({Id:'p'+id,ChannelId:id,Name:'Programa',StartDate:'2026-12-14T11:30:00Z',EndDate:'2026-12-14T13:00:00Z'}))};
      return {ok:status===200,status,json:async()=>json};
    }});
  const s={tipo:'jellyfin',servidor:'https://teste.invalid',usuarioId:'u',token:'falso'};
  return {api:exp,s,chamadas,avancar:()=>{agora+=nucleo.MEIA_HORA;},mudar:(n:number)=>{status=n;}};
}
test('policy é sondada uma vez por sessão; 401/403 ficam sem capacidade', async () => {
  for (const status of [200,401,403]) {
    const b=bancada(status);
    assert.equal(b.api.temTv(b.s),false);
    await Promise.all([b.api.conferirTv(b.s),b.api.conferirTv(b.s)]);
    assert.equal(b.api.temTv(b.s),status===200);
    await b.api.conferirTv(b.s);
    assert.equal(b.chamadas.length,1);
  }
});
test('falha passageira (rede ou 5xx) não esconde a TV ao vivo até fechar o app: a próxima pergunta vale', async () => {
  for (const falha of [0,500,503]) {
    const b=bancada(falha);
    assert.equal((await Promise.all([b.api.conferirTv(b.s),b.api.conferirTv(b.s)])).join(),'false,false');
    assert.equal(b.chamadas.length,1);
    assert.equal(b.api.temTv(b.s),false);
    b.mudar(200);
    assert.equal(await b.api.conferirTv(b.s),true);
    assert.equal(b.api.temTv(b.s),true);
    assert.equal(b.chamadas.length,2);
  }
});
test('infantil e Plex não consultam canais/programas; capacidade não vaza entre perfis',async()=>{
  const b=bancada(200,false);
  assert.equal(await b.api.conferirTv(b.s),false);
  await assert.rejects(()=>b.api.canais(b.s));
  assert.deepEqual(Object.keys(await b.api.programas(b.s,['a'],Date.now())),[]);
  assert.equal(await b.api.conferirTv({...b.s,tipo:'plex'}),false);
  assert.equal(b.chamadas.length,1);
  const a=bancada(); await a.api.conferirTv(a.s);
  assert.equal(a.api.temTv({...a.s}),true); // objeto desserializado pelo roteiro
  assert.equal(a.api.temTv({...a.s,token:'outro'}),false);
  assert.equal(a.api.temTv({...a.s,usuarioId:'crianca'}),false);
});
test('190 canais são paginados 100+90 e catálogo é reutilizado por meia hora',async()=>{
  const b=bancada();
  assert.equal((await b.api.canais(b.s)).length,190);
  await b.api.canais(b.s);
  assert.equal(b.chamadas.length,3);
  b.avancar(); await b.api.canais(b.s);
  assert.equal(b.chamadas.length,5);
});
test('EPG agrupa só os IDs da janela, compartilha pedidos e inclui programas cruzando a borda',async()=>{
  const b=bancada(); await b.api.conferirTv(b.s);
  const t=Date.parse('2026-12-14T12:00:00Z');
  const [a,c]=await Promise.all([b.api.programas(b.s,['a','b'],t),b.api.programas(b.s,['b','c'],t)]);
  assert.equal(a.a.length,1); assert.equal(c.c.length,1);
  const consultas=b.chamadas.filter(u=>u.pathname==='/LiveTv/Programs');
  assert.equal(consultas.length,2);
  assert.equal(consultas[0].searchParams.get('ChannelIds'),'a,b');
  assert.equal(consultas[1].searchParams.get('ChannelIds'),'c');
  assert.equal(consultas[0].searchParams.get('MinEndDate'),'2026-12-14T12:00:00.000Z');
  assert.equal(consultas[0].searchParams.get('MaxStartDate'),'2026-12-14T14:00:00.000Z');
  await b.api.programas(b.s,['a','b','c'],t+1000);
  assert.equal(b.chamadas.length,3);
  b.avancar(); await b.api.programas(b.s,['a'],t);
  assert.equal(b.chamadas.length,4);
});
test('recentes guardam dez canais sem progresso e separados por usuário',()=>{
  const b=bancada();
  for(let i=0;i<12;i++) b.api.lembrarCanal(b.s,String(i));
  b.api.lembrarCanal(b.s,'5');
  const ids=b.api.recentes(b.s);
  assert.equal(ids.length,10); assert.equal(ids[0],'5'); assert.equal(new Set(ids).size,10);
  assert.equal(b.api.recentes({...b.s,usuarioId:'outro'}).length,0);
});
test("fachada pode('tvaovivo') mantém as capacidades anteriores",()=>{
  const jf=readFileSync(new URL('../src/jf.ts',import.meta.url),'utf8');
  const declaracao=jf.split('\n').find(l=>l.startsWith('export const pode ='))!;
  const codigo=ts.transpileModule(declaracao,{compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText;
  const exp:Record<string,any>={};
  runInNewContext(codigo,{exports:exp,temTv:(s:{ok:boolean})=>s.ok,podeServidor:(_s:unknown,c:string)=>c==='favoritos'});
  assert.equal(exp.pode({ok:true},'tvaovivo'),true);
  assert.equal(exp.pode({ok:false},'tvaovivo'),false);
  assert.equal(exp.pode({},'favoritos'),true);
  assert.equal(exp.pode({},'trocarSenha'),false);
});
